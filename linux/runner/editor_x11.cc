#include "editor.h"

#include <X11/XKBlib.h>
#include <X11/keysym.h>
#include <dlfcn.h>
#include <gdk/gdkx.h>

#include "clipboard.h"
#include "editor_window.h"

G_DEFINE_AUTOPTR_CLEANUP_FUNC(AtspiAccessible, g_object_unref)

namespace {
// GTK 4 consumes XI2 input only. Core XSendEvent succeeds at the X server
// but never reaches the widget. Keep this optional path off XWayland.
using FakeKey = int (*)(Display*, unsigned int, Bool, unsigned long);

FakeKey NativeKeyboard(Display* display) {
  const auto* wayland = g_getenv("WAYLAND_DISPLAY");
  if ((wayland && *wayland) ||
      g_strcmp0(g_getenv("XDG_SESSION_TYPE"), "wayland") == 0)
    return nullptr;
  int opcode, event, error, major, minor;
  if (XQueryExtension(display, "XWAYLAND", &opcode, &event, &error))
    return nullptr;
  using Query = Bool (*)(Display*, int*, int*, int*, int*);
  static auto* library = dlopen("libXtst.so.6", RTLD_LAZY | RTLD_LOCAL);
  if (!library) return nullptr;
  static auto query = reinterpret_cast<Query>(dlsym(library, "XTestQueryExtension"));
  if (!query || !query(display, &event, &error, &major, &minor)) return nullptr;
  static auto send = reinterpret_cast<FakeKey>(dlsym(library, "XTestFakeKeyEvent"));
  return send;
}

struct Keys {
  KeyCode control;
  KeyCode letter;
};

Keys PasteKeys(Display* display) {
  XkbStateRec state{};
  if (XkbGetState(display, XkbUseCoreKbd, &state) != Success ||
      state.base_mods || state.latched_mods)
    return {};
  const auto locks = XkbKeysymToModifiers(display, XK_Num_Lock) |
                     XkbKeysymToModifiers(display, XK_Scroll_Lock) | LockMask;
  if (state.mods & ~locks) return {};
  const auto control = XKeysymToKeycode(display, XK_Control_L);
  const auto letter = XKeysymToKeycode(display, XK_v);
  if (!control || !letter ||
      XkbKeysymToModifiers(display, XK_Control_L) != ControlMask)
    return {};
  KeySym symbol = NoSymbol;
  unsigned int used = 0;
  const auto group = XkbBuildCoreState(0, state.group);
  if (!XkbLookupKeySym(display, control, group, &used, &symbol) ||
      symbol != XK_Control_L ||
      !XkbLookupKeySym(display, letter, group, &used, &symbol) || symbol != XK_v)
    return {};
  return {control, letter};
}

InsertResult SendToGtk(Display* display, FakeKey send, Window window, guint pid) {
  if (!field::ActiveX11Client(window, pid) || !StillOwnsClipboard())
    return InsertResult::kNotSent;
  const auto keys = PasteKeys(display);
  if (!keys.letter || X11Focus() != window) return InsertResult::kNotSent;
  auto* gdk = gdk_display_get_default();
  gdk_x11_display_error_trap_push(gdk);
  const bool down = send(display, keys.control, True, CurrentTime);
  const bool pressed = down && send(display, keys.letter, True, CurrentTime);
  const bool released = pressed && send(display, keys.letter, False, CurrentTime);
  const bool up = down && send(display, keys.control, False, CurrentTime);
  return !gdk_x11_display_error_trap_pop(gdk) && up && released
             ? InsertResult::kInserted
             : InsertResult::kUncertain;
}
}  // namespace

bool Editor::ModifiersHeld() const {
  if (!x11_focus_ || !UsesX11Clipboard()) return false;
  auto* display = GDK_DISPLAY_XDISPLAY(gdk_display_get_default());
  XkbStateRec state{};
  return XkbGetState(display, XkbUseCoreKbd, &state) == Success &&
         (state.base_mods || state.latched_mods);
}

bool Editor::NeedsKeyRelease(const std::string& id) const {
  if (!target_ || id != session_ || !ModifiersHeld()) return false;
  g_autoptr(AtspiAccessible) object = nullptr;
  g_set_object(&object, target_);
  return field::Toolkit(object) == "GTK";
}

InsertResult Editor::PasteX11(const std::string& id, const char* text) {
  if (!target_ || id != session_ || !UsesX11Clipboard())
    return InsertResult::kNotSent;
  const auto window = x11_focus_;
  g_autoptr(AtspiAccessible) object = nullptr;
  g_set_object(&object, target_);
  const auto toolkit = field::Toolkit(object);
  if (toolkit.empty()) return InsertResult::kNotSent;
  auto* display = GDK_DISPLAY_XDISPLAY(gdk_display_get_default());
  const bool gtk4 = toolkit == "GTK";
  auto send = gtk4 ? NativeKeyboard(display) : nullptr;
  const auto pid = gtk4 ? atspi_accessible_get_process_id(object, nullptr) : 0;
  if (gtk4 && (!send || !field::ActiveX11Client(window, pid) ||
               !PasteKeys(display).letter))
    return InsertResult::kNotSent;
  // Validate again after reading the previous owner. Consume the binding
  // before dispatch, including when its acknowledgement might be lost.
  return WithClipboard(window, text, [&] { return Validate(id); }, [&] {
    if (!Validate(id)) return InsertResult::kNotSent;
    End(id);
    return gtk4 ? SendToGtk(display, send, window, pid)
                : PasteToX11Window(window);
  });
}
