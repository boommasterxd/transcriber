// Xvfb has no window manager. Send the negotiated close request so the
// smoke test exercises Flutter's normal exit path instead of destroying X11.
#include <X11/Xlib.h>

#include <cstdlib>

int main(int argc, char** argv) {
  if (argc != 2) return EXIT_FAILURE;
  char* end = nullptr;
  const auto window = std::strtoul(argv[1], &end, 10);
  if (!window || *end) return EXIT_FAILURE;
  auto* display = XOpenDisplay(nullptr);
  if (!display) return EXIT_FAILURE;

  XEvent event{};
  event.xclient.type = ClientMessage;
  event.xclient.display = display;
  event.xclient.window = window;
  event.xclient.message_type = XInternAtom(display, "WM_PROTOCOLS", False);
  event.xclient.format = 32;
  event.xclient.data.l[0] =
      static_cast<long>(XInternAtom(display, "WM_DELETE_WINDOW", False));
  event.xclient.data.l[1] = CurrentTime;
  const auto sent = XSendEvent(display, window, False, NoEventMask, &event);
  XCloseDisplay(display);
  return sent ? EXIT_SUCCESS : EXIT_FAILURE;
}
