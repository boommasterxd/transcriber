#include "clipboard.h"

#include <X11/keysym.h>
#include <gdk/gdkx.h>

#include <algorithm>
#include <utility>

#include "clipboard_formats.h"
#include "editor.h"
#include "x11_client.h"
#include "x11_snapshot.h"

namespace {
constexpr guint kWaitForReadMs = 2500;

struct Clip {
  paste::Selection current;
  paste::Selection previous;
  Window receiver = None;
  X11Client client{};
  guint timer = 0;
  gint64 offered = 0;
  bool supplied = false;

  void SuppliedText() {
    if (!timer) return;
    // History managers may fetch the offer before a slow editor processes
    // Ctrl+V. Only the bound window or its own helper can shorten the wait.
    g_autoptr(GdkEvent) event = gtk_get_current_event();
    if (!event || event->type != GDK_SELECTION_REQUEST) return;
    auto* reader = event->selection.requestor;
    if (!reader || !GDK_IS_X11_WINDOW(reader)) return;
    const auto window = GDK_WINDOW_XID(reader);
    if (window != receiver && !client.Owns(window)) return;
    supplied = true;
    // Keep the usual 700 ms for immediate readers. A slow application may
    // ask for text well after the key event, then need another encoding.
    const auto deadline = offered + kWaitForReadMs * 1000;
    const auto grace = g_get_monotonic_time() + 150000;
    auto* source = g_main_context_find_source_by_id(nullptr, timer);
    if (source)
      g_source_set_ready_time(source, std::clamp(grace, offered + 700000, deadline));
  }
};

// GTK owns each offer until Clear. Only the default clipboard on GTK's
// main thread participates in a temporary paste.
Clip* pending = nullptr;

void Provide(GtkClipboard*, GtkSelectionData* data, guint raw, gpointer user) {
  auto* clip = static_cast<Clip*>(user);
  const auto& selection = clip->current;
  const auto atom = gtk_selection_data_get_target(data);
  g_autofree char* name = gdk_atom_name(atom);
  const auto found = selection.find(raw ? name : paste::kText);
  if (found == selection.end()) return;
  const auto& bytes = *found->second;
  if (raw) {
    gtk_selection_data_set(data, atom, 8,
                           reinterpret_cast<const guchar*>(bytes.data()),
                           static_cast<int>(bytes.size()));
  } else if (gtk_selection_data_set_text(data, bytes.c_str(),
                                         static_cast<int>(bytes.size()))) {
    clip->SuppliedText();
  }
}

void Clear(GtkClipboard*, gpointer user) {
  auto* clip = static_cast<Clip*>(user);
  if (pending == clip) pending = nullptr;
  if (clip->timer) g_source_remove(clip->timer);
  delete clip;
}

bool Own(GtkClipboard* clipboard, Clip* clip) {
  GtkTargetList* list = gtk_target_list_new(nullptr, 0);
  if (clip->current.count(paste::kText)) gtk_target_list_add_text_targets(list, 0);
  for (const auto& entry : clip->current) {
    if (!paste::Plain(entry.first))
      gtk_target_list_add(list, gdk_atom_intern(entry.first.c_str(), FALSE), 0, 1);
  }
  int count = 0;
  auto* targets = gtk_target_table_new_from_list(list, &count);
  gtk_target_list_unref(list);
  const bool ok = gtk_clipboard_set_with_data(clipboard, targets, count,
                                              Provide, Clear, clip);
  gtk_target_table_free(targets, count);
  if (!ok) delete clip;
  return ok;
}

bool Snapshot(GtkClipboard* board, Clip* clip, const std::function<bool()>& valid) {
  auto* gdk = gtk_clipboard_get_display(board);
  if (!GDK_IS_X11_DISPLAY(gdk)) return false;
  if (pending) {
    // Do not change the text underneath a queued paste. After it has been
    // served, retain the original snapshot across consecutive dictations.
    if (!pending->supplied || !StillOwnsClipboard()) return false;
    clip->previous = pending->previous;
    return true;
  }
  gdk_x11_display_error_trap_push(gdk);
  bool ok;
  {
    paste::X11Snapshot request(GDK_DISPLAY_XDISPLAY(gdk));
    ok = request.Read(clip->previous, valid);
  }
  return !gdk_x11_display_error_trap_pop(gdk) && ok;
}

gboolean Restore(gpointer user) {
  auto* clip = static_cast<Clip*>(user);
  clip->timer = 0;
  if (pending == clip) pending = nullptr;
  if (!StillOwnsClipboard()) return G_SOURCE_REMOVE;
  auto* clipboard = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
  if (clip->previous.empty()) {
    gtk_clipboard_clear(clipboard);
  } else {
    // Replacing our own selection calls Clear synchronously.
    auto* restored = new Clip();
    restored->current = std::move(clip->previous);
    Own(clipboard, restored);
  }
  return G_SOURCE_REMOVE;
}

Clip* PrivateText(const char* text) {
  auto* clip = new Clip();
  clip->current[paste::kText] = std::make_shared<std::string>(text);
  clip->current[paste::kSecret] = std::make_shared<std::string>("secret");
  return clip;
}
}  // namespace

bool Editor::Copy(const char* text) {
  return *text && Own(gtk_clipboard_get(GDK_SELECTION_CLIPBOARD), PrivateText(text));
}

bool UsesX11Clipboard() {
  return GDK_IS_X11_DISPLAY(gdk_display_get_default());
}

bool X11PastePending() {
  return pending && !pending->supplied;
}

bool StillOwnsClipboard() {
  auto* gdk = gdk_display_get_default();
  if (!GDK_IS_X11_DISPLAY(gdk)) return true;
  auto* display = GDK_DISPLAY_XDISPLAY(gdk);
  const auto selection = XInternAtom(display, "CLIPBOARD", False);
  const auto owner = XGetSelectionOwner(display, selection);
  auto* window = owner ? gdk_x11_window_lookup_for_display(gdk, owner) : nullptr;
  return window && gdk_window_get_window_type(window) != GDK_WINDOW_FOREIGN;
}

unsigned long X11Focus() {
  auto* gdk = gdk_display_get_default();
  if (!GDK_IS_X11_DISPLAY(gdk)) return 0;
  Window focus = None;
  int revert = 0;
  XGetInputFocus(GDK_DISPLAY_XDISPLAY(gdk), &focus, &revert);
  return focus == PointerRoot ? 0 : focus;
}

// Send directly to the focused window's owner. GTK with XInput2 may not
// select core key event masks, even when it accepts synthetic key events.
InsertResult PasteToX11Window(unsigned long window) {
  // An X11 clipboard bridge may claim the selection while the editor is
  // being revalidated, before GTK has delivered its owner-change event.
  if (!window || window != X11Focus() || !StillOwnsClipboard())
    return InsertResult::kNotSent;
  auto* gdk = gdk_display_get_default();
  auto* display = GDK_DISPLAY_XDISPLAY(gdk);
  XEvent event{};
  event.xkey.display = display;
  event.xkey.window = window;
  event.xkey.root = DefaultRootWindow(display);
  event.xkey.same_screen = True;
  event.xkey.state = ControlMask;
  event.xkey.keycode = XKeysymToKeycode(display, XK_v);
  if (!event.xkey.keycode) return InsertResult::kNotSent;
  gdk_x11_display_error_trap_push(gdk);
  event.xkey.type = KeyPress;
  const auto sent = XSendEvent(display, window, False, NoEventMask, &event);
  event.xkey.type = KeyRelease;
  XSendEvent(display, window, False, NoEventMask, &event);
  return gdk_x11_display_error_trap_pop(gdk) == 0 && sent
             ? InsertResult::kInserted
             : InsertResult::kUncertain;
}

InsertResult WithClipboard(unsigned long receiver, const char* text,
                           const std::function<bool()>& valid,
                           const std::function<InsertResult()>& paste) {
  if (!receiver || !valid()) return InsertResult::kNotSent;
  auto* clipboard = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
  auto* clip = PrivateText(text);
  // GTK may process another copy or a focus change while reading the owner.
  bool changed = false;
  const auto watch = g_signal_connect(
      clipboard, "owner-change",
      G_CALLBACK(+[](GtkClipboard*, GdkEventOwnerChange*, gpointer data) {
        *static_cast<bool*>(data) = true;
      }),
      &changed);
  const bool saved = Snapshot(clipboard, clip, [&] { return !changed && valid(); })
                     && valid();
  g_signal_handler_disconnect(clipboard, watch);
  if (!saved || changed) {
    delete clip;
    return InsertResult::kNotSent;
  }
  clip->receiver = receiver;
  clip->client = ClientOf(GDK_DISPLAY_XDISPLAY(gdk_display_get_default()), receiver);
  if (!Own(clipboard, clip)) return InsertResult::kNotSent;
  pending = clip;
  clip->offered = g_get_monotonic_time();
  clip->timer = g_timeout_add(kWaitForReadMs, Restore, clip);
  const auto result = paste();
  if (result == InsertResult::kNotSent && pending == clip) {
    g_source_remove(clip->timer);
    Restore(clip);
  }
  return result;
}
