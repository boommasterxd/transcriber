#include "clipboard.h"

#include <X11/keysym.h>
#include <gdk/gdkx.h>

#include <utility>

#include "clipboard_formats.h"
#include "editor.h"

namespace {
struct Clip {
  paste::Selection current;
  paste::Selection previous;
  guint timer = 0;
};

void Provide(GtkClipboard*, GtkSelectionData* data, guint raw, gpointer user) {
  const auto& selection = static_cast<Clip*>(user)->current;
  const auto atom = gtk_selection_data_get_target(data);
  g_autofree char* name = gdk_atom_name(atom);
  const auto found = selection.find(raw ? name : paste::kText);
  if (found == selection.end()) return;
  const auto& bytes = *found->second;
  if (raw) {
    gtk_selection_data_set(data, atom, 8,
                           reinterpret_cast<const guchar*>(bytes.data()),
                           static_cast<int>(bytes.size()));
  } else {
    gtk_selection_data_set_text(data, bytes.c_str(), static_cast<int>(bytes.size()));
  }
}

void Clear(GtkClipboard*, gpointer user) {
  auto* clip = static_cast<Clip*>(user);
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

bool Read(GtkClipboard* board, const std::string& type, paste::Selection& saved) {
  auto target = gdk_atom_intern(type.c_str(), FALSE);
  g_autoptr(GtkSelectionData) value = gtk_clipboard_wait_for_contents(board, target);
  if (!value || gtk_selection_data_get_format(value) != 8) return false;
  const int length = gtk_selection_data_get_length(value);
  if (length < 0 || static_cast<size_t>(length) > paste::Limit(type))
    return false;
  const auto* data = gtk_selection_data_get_data(value);
  if (!data) return false;
  auto bytes = std::make_shared<std::string>(
      reinterpret_cast<const char*>(data), static_cast<size_t>(length));
  if (!paste::Valid(type, *bytes)) return false;
  paste::Save(saved, type, std::move(bytes));
  return true;
}

bool Snapshot(GtkClipboard* board, Clip* clip, const std::function<bool()>& valid) {
  g_autofree GdkAtom* targets = nullptr;
  int count = 0;
  if (!gtk_clipboard_wait_for_targets(board, &targets, &count) || !count) {
    // A background Wayland window cannot distinguish an inaccessible offer
    // from an empty clipboard.
    auto* display = gtk_clipboard_get_display(board);
    if (!GDK_IS_X11_DISPLAY(display)) return false;
    auto* x11 = GDK_DISPLAY_XDISPLAY(display);
    return XGetSelectionOwner(x11, XInternAtom(x11, "CLIPBOARD", False)) ==
           None;
  }
  if (count < 0 || count > paste::kMaxTypes) return false;
  g_auto(GStrv) names = g_new0(char*, count + 1);
  for (int i = 0; i < count; ++i) names[i] = gdk_atom_name(targets[i]);
  // GTK converts line endings to CRLF for the MIME text targets. On X11,
  // UTF8_STRING preserves the original bytes across repeated paste cycles.
  const bool x11 = GDK_IS_X11_DISPLAY(gtk_clipboard_get_display(board));
  const auto formats = paste::Plan(names, count, x11 ? "UTF8_STRING" : paste::kText);
  if (!formats) return false;
  for (const auto& type : *formats) {
    if (!valid() || !Read(board, type, clip->previous)) return false;
  }
  return true;
}

gboolean Restore(gpointer user) {
  auto* clip = static_cast<Clip*>(user);
  clip->timer = 0;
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

// Chromium exposes a caret and selection over AT-SPI but lacks EditableText.
// Send the paste command to this exact X11 window, never to the root window.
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
  const auto sent = XSendEvent(display, window, False, KeyPressMask, &event);
  event.xkey.type = KeyRelease;
  XSendEvent(display, window, False, KeyReleaseMask, &event);
  return gdk_x11_display_error_trap_pop(gdk) == 0 && sent
             ? InsertResult::kInserted
             : InsertResult::kUncertain;
}

InsertResult WithClipboard(const char* text, const std::function<bool()>& valid,
                           const std::function<InsertResult()>& paste) {
  if (!valid()) return InsertResult::kNotSent;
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
  if (!Own(clipboard, clip)) return InsertResult::kNotSent;
  clip->timer = g_timeout_add(700, Restore, clip);
  return paste();
}
