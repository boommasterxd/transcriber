#pragma once

#include <gdk/gdkx.h>
#include <gtk/gtk.h>

#include <cstring>

#include "clipboard.h"
#include "clipboard_formats.h"

namespace test_clipboard {
// Read the synthetic offer from a distinct X client. GTK serves it on the
// main context just as it would serve a real editor or clipboard manager.
struct Reader {
  Display* display = XOpenDisplay(nullptr);
  Window window = XCreateSimpleWindow(display, DefaultRootWindow(display),
                                      0, 0, 1, 1, 0, 0, 0);

  ~Reader() { XCloseDisplay(display); }

  void Expect(const char* expected) const {
    auto board = XInternAtom(display, "CLIPBOARD", False);
    auto text = XInternAtom(display, "UTF8_STRING", False);
    XConvertSelection(display, board, text, text, window, CurrentTime);
    XFlush(display);
    XEvent event{};
    const auto deadline = g_get_monotonic_time() + G_TIME_SPAN_SECOND;
    while (!XCheckTypedWindowEvent(display, window, SelectionNotify, &event)) {
      g_assert_true(g_get_monotonic_time() < deadline);
      g_main_context_iteration(nullptr, FALSE);
    }
    g_assert_true(event.xselection.property == text);
    Atom type;
    int format;
    unsigned long count, remaining;
    unsigned char* bytes = nullptr;
    g_assert_cmpint(XGetWindowProperty(display, window, text, 0, 32, True, text,
                                      &type, &format, &count, &remaining,
                                      &bytes), ==, Success);
    g_assert_true(type == text);
    g_assert_cmpint(format, ==, 8);
    g_assert_true(remaining == 0);
    g_assert_cmpmem(bytes, count, expected, strlen(expected));
    XFree(bytes);
  }
};

// GNOME and Qt can announce several encodings for one copied picture.
// Preserve the picture and any distinct rich/text parts. Only protected
// plain text may be discarded without requesting any of its bytes.
inline void TestSelection() {
  const char* picture[] = {"image/webp", "image/avif", "image/png",
                           "application/x-qt-image", "text/html",
                           "UTF8_STRING", "text/plain;charset=utf-8"};
  const auto plan = paste::Plan(picture, G_N_ELEMENTS(picture));
  g_assert_true(plan.has_value());
  const paste::Targets expected = {"image/png", paste::kText, "text/html"};
  g_assert_true(*plan == expected);
  const auto x11 = paste::Plan(picture, G_N_ELEMENTS(picture), "UTF8_STRING");
  const paste::Targets original = {"image/png", "UTF8_STRING", "text/html"};
  g_assert_true(x11.has_value() && *x11 == original);
  const std::string binary(paste::kLimit + 1, '\0');
  g_assert_true(paste::Valid("image/png", binary));
  g_assert_false(paste::Valid(paste::kText, binary));

  const char* password[] = {"UTF8_STRING", paste::kSecret, "TARGETS",
                            paste::kText, "text/plain;charset=UTF-8"};
  const auto discard = paste::Plan(password, G_N_ELEMENTS(password));
  g_assert_true(discard && discard->empty());
  const char* marker[] = {paste::kSecret};
  g_assert_false(paste::Plan(marker, 1).has_value());
  for (const char* extra : {"image/png", "text/html", "text/rtf",
                            "text/uri-list", "private/item"}) {
    const char* mixed[] = {paste::kSecret, paste::kPlain, extra};
    g_assert_false(paste::Plan(mixed, G_N_ELEMENTS(mixed)).has_value());
  }
  const char* file[] = {"text/plain", "text/uri-list"};
  g_assert_false(paste::Plan(file, G_N_ELEMENTS(file)).has_value());
}

inline void TestConsecutivePastes() {
  Reader target, manager;
  auto* board = gtk_clipboard_get(GDK_SELECTION_CLIPBOARD);
  gtk_clipboard_set_text(board, "before", -1);
  while (g_main_context_iteration(nullptr, FALSE)) {}
  const auto valid = [] { return true; };
  const auto sent = [] { return InsertResult::kInserted; };
  const auto paste = [&](const char* text) {
    return WithClipboard(target.window, text, valid, sent);
  };
  g_assert_true(paste("first") == InsertResult::kInserted);
  // Neither key dispatch nor a clipboard manager's read confirms delivery.
  g_assert_true(paste("second") == InsertResult::kNotSent);
  manager.Expect("first");
  g_assert_true(X11PastePending());
  g_assert_true(paste("second") == InsertResult::kNotSent);
  target.Expect("first");
  g_assert_false(X11PastePending());
  g_assert_true(paste("second") == InsertResult::kInserted);
  target.Expect("second");
  const auto refused = [] { return InsertResult::kNotSent; };
  g_assert_true(WithClipboard(target.window, "third", valid, refused) ==
                InsertResult::kNotSent);
  target.Expect("before");
  gtk_clipboard_clear(board);
}
}  // namespace test_clipboard
