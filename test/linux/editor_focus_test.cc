#include <glib-unix.h>
#include <gtk/gtk.h>

#include <cstdio>

#include "clipboard_test.h"
#include "editor.h"
#include "editor_test_fields.h"
#include "editor_window.h"
#include "field_identifier.h"
#include "pill_click.h"

namespace {
using test_fields::Fields;
namespace browser = test_fields::browser;
namespace search = test_fields::search;

void Reply(char result) {
  std::putchar(result);
  std::fflush(stdout);
}

// A late deactivation from another window of this application must not
// revoke a prepared destination in the still-active window.
void DeactivateOtherWindow(GtkWidget* entry) {
  auto* old = gtk_window_new(GTK_WINDOW_TOPLEVEL);
  gtk_window_set_accept_focus(GTK_WINDOW(old), FALSE);
  gtk_widget_realize(old);
  g_signal_emit_by_name(gtk_widget_get_accessible(old), "deactivate");
  gtk_widget_destroy(old);
  g_assert_true(gtk_widget_has_focus(entry));
}

gboolean Command(gint, GIOCondition, gpointer data) {
  auto* fields = static_cast<Fields*>(data);
  switch (std::getchar()) {
    case 'c': {
      auto* window = gtk_widget_get_toplevel(fields->entry);
      auto* frame = gtk_widget_get_accessible(window);
      g_signal_emit_by_name(frame, "deactivate");
      g_signal_emit_by_name(frame, "activate");
      Reply('c');
      break;
    }
    case 'd':
      DeactivateOtherWindow(fields->entry);
      Reply('d');
      break;
    case 'v':
      // Only the synthetic target checks its own contents.
      g_assert_cmpstr(gtk_entry_get_text(GTK_ENTRY(fields->entry)), ==,
                      "abXcd");
      Reply('v');
      break;
    case 't':
      g_assert_cmpstr(gtk_entry_get_text(GTK_ENTRY(fields->entry)), ==, "abcd");
      g_assert_cmpstr(gtk_entry_get_text(GTK_ENTRY(fields->other)), ==, "X");
      Reply('t');
      break;
    case 'p':
      gtk_widget_grab_focus(fields->other);
      g_assert_true(gtk_widget_has_focus(fields->other));
      Reply('p');
      break;
    case 'b':
      gtk_widget_grab_focus(fields->button);
      g_assert_true(gtk_widget_has_focus(fields->button));
      Reply('b');
      break;
    case 'e':
      gtk_widget_grab_focus(fields->entry);
      gtk_editable_set_position(GTK_EDITABLE(fields->entry), 2);
      Reply('e');
      break;
    case 'm':
      gtk_editable_set_position(GTK_EDITABLE(fields->entry), 1);
      Reply('m');
      break;
    case 'x':
      // The exact position changed inside a paragraph. Its index did not.
      g_signal_emit_by_name(gtk_widget_get_accessible(fields->entry),
                            "text-caret-moved", 2);
      Reply('x');
      break;
    case 'z':
      // Changing only the anchor can leave the caret in place.
      g_signal_emit_by_name(gtk_widget_get_accessible(fields->entry),
                            "text-selection-changed");
      Reply('z');
      break;
    case 'a':
      browser::in_toolbar = true;
      gtk_editable_select_region(GTK_EDITABLE(fields->other), 0, -1);
      Reply('a');
      break;
    case 's': {
      int start = -1;
      int end = -1;
      g_assert_true(gtk_editable_get_selection_bounds(
          GTK_EDITABLE(fields->other), &start, &end));
      g_assert_cmpint(start, ==, 0);
      g_assert_cmpint(end, ==, 3);
      Reply('s');
      break;
    }
    case 'l':
      gtk_editable_select_region(GTK_EDITABLE(fields->entry), 3, 1);
      Reply('l');
      break;
    case 'h':
      gtk_editable_select_region(GTK_EDITABLE(fields->entry), 1, 4);
      Reply('h');
      break;
    case 'q':
      g_assert_cmpstr(gtk_entry_get_text(GTK_ENTRY(fields->entry)), ==, "aXd");
      Reply('q');
      break;
    default:
      gtk_main_quit();
      return G_SOURCE_REMOVE;
  }
  return G_SOURCE_CONTINUE;
}

// Keep GTK in a separate process, just like the real target application.
void RunTarget(const char* mode) {
  gtk_init(nullptr, nullptr);
  Fields fields;
  auto* window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
  auto* box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
  gtk_container_add(GTK_CONTAINER(window), box);
  const bool gecko = g_str_equal(mode, "--gecko");
  if (gecko || g_str_equal(mode, "--browser")) {
    browser::Install(box, fields, gecko);
  } else {
    gtk_container_add(GTK_CONTAINER(box), fields.entry);
    gtk_container_add(GTK_CONTAINER(box), fields.other);
    gtk_container_add(GTK_CONTAINER(box), fields.button);
    const bool peer = g_str_equal(mode, "--peer");
    gtk_entry_set_visibility(GTK_ENTRY(fields.other), peer);
    if (g_str_equal(mode, "--search")) search::Install(fields);
    if (g_str_has_prefix(mode, "--qt"))
      test_fields::qt::Install(fields, g_str_equal(mode, "--qt-child"));
    if (g_str_equal(mode, "--number")) {
      auto* entry = gtk_widget_get_accessible(fields.entry);
      atk_object_set_role(entry, ATK_ROLE_SPIN_BUTTON);
      gtk_entry_set_input_purpose(GTK_ENTRY(fields.entry), GTK_INPUT_PURPOSE_NUMBER);
    }
    g_object_set(gtk_settings_get_default(), "gtk-entry-select-on-focus",
                 peer, nullptr);
  }
  gtk_entry_set_text(GTK_ENTRY(fields.entry), "abcd");
  gtk_widget_show_all(window);
  gtk_widget_grab_focus(fields.entry);
  gdk_window_focus(gtk_widget_get_window(window), GDK_CURRENT_TIME);
  while (!gtk_widget_has_focus(fields.entry))
    g_main_context_iteration(nullptr, TRUE);
  gtk_editable_set_position(GTK_EDITABLE(fields.entry), 2);
  g_unix_fd_add(STDIN_FILENO, G_IO_IN, Command, &fields);
  Reply('r');
  gtk_main();
}

void Expect(GSubprocess* child, char command) {
  auto* output = g_subprocess_get_stdin_pipe(child);
  auto* input = g_subprocess_get_stdout_pipe(child);
  if (command != 'r')
    g_assert_cmpint(
        g_output_stream_write(output, &command, 1, nullptr, nullptr), ==, 1);
  char reply = 0;
  g_assert_cmpint(g_input_stream_read(input, &reply, 1, nullptr, nullptr), ==,
                  1);
  g_assert_cmpint(reply, ==, command);
}

void TestLateFocus(GSubprocess* child) {
  std::string lost;
  Editor editor([&](const std::string& id) { lost = id; });
  editor.Listen(true);
  const auto first = editor.Begin();
  g_assert_false(first.empty());
  g_assert_true(editor.Commit(first, "X", false) == InsertResult::kInserted);
  g_assert_true(editor.Commit(first, "X", false) == InsertResult::kNotSent);
  Expect(child, 'v');

  const auto second = editor.Begin();
  g_assert_true(editor.Validate(second));
  Expect(child, 'p');
  while (lost.empty()) g_main_context_iteration(nullptr, TRUE);
  g_assert_cmpstr(lost.c_str(), ==, second.c_str());
  g_assert_true(editor.Prepare(second).empty());
  g_assert_true(editor.Commit(second, "X", false) == InsertResult::kNotSent);
  editor.Listen(false);
  editor.Listen(true);
  g_assert_true(editor.Begin().empty());
  editor.Listen(false);
}

void TestDestination(GSubprocess* child) {
  std::string lost;
  Editor editor([&](const std::string& id) { lost = id; });
  editor.Listen(true);
  const auto original = editor.Begin();
  g_assert_true(editor.Validate(original));
  Expect(child, 'b');
  while (lost.empty()) g_main_context_iteration(nullptr, TRUE);
  const auto stop = editor.Prepare(original);
  g_assert_false(stop.empty());
  g_assert_true(editor.Validate(stop));
  g_assert_false(editor.Validate(original));
  Expect(child, 'm');
  g_assert_true(editor.Commit(stop, "X", false) == InsertResult::kNotSent);
  editor.End(original);
  editor.End(stop);
  Expect(child, 'e');
  const auto confirmed = editor.Prepare("");
  g_assert_true(editor.Validate(confirmed));
  g_assert_true(editor.Commit(confirmed, "X", false) == InsertResult::kInserted);
  Expect(child, 'v');
}

void TestSwitch(GSubprocess* child, bool return_to_original) {
  std::string lost;
  Editor editor([&](const std::string& id) { lost = id; });
  editor.Listen(true);
  if (return_to_original) Expect(child, 'm');
  const auto original = editor.Begin();
  g_assert_true(editor.Validate(original));
  Expect(child, 'p');
  while (lost.empty()) g_main_context_iteration(nullptr, TRUE);
  if (return_to_original) Expect(child, 'e');
  const auto stop = editor.Prepare(original);
  g_assert_true(editor.Validate(stop));
  g_assert_true(editor.Commit(stop, "X", false) == InsertResult::kInserted);
  Expect(child, return_to_original ? 'v' : 't');
}

void TestRefocus(GSubprocess* child) { TestSwitch(child, true); }

void TestPeerField(GSubprocess* child) { TestSwitch(child, false); }

void WaitForEvent(GSubprocess* child, char command, const char* event) {
  bool received = false;
  auto* listener = atspi_event_listener_new(
      [](AtspiEvent* event, gpointer data) {
        *static_cast<bool*>(data) = true;
        g_boxed_free(ATSPI_TYPE_EVENT, event);
      },
      &received, nullptr);
  g_assert_true(atspi_event_listener_register(listener, event, nullptr));
  Expect(child, command);
  while (!received) g_main_context_iteration(nullptr, TRUE);
  atspi_event_listener_deregister(listener, event, nullptr);
  g_object_unref(listener);
}

void TestAddressBar(GSubprocess* child) {
  Editor editor([](const std::string&) { g_assert_not_reached(); });
  editor.Listen(true);
  const auto page = editor.Begin();
  g_assert_true(editor.Validate(page) && editor.Prepare(page) == page);
  WaitForEvent(child, 'd', "window:deactivate");
  auto check = editor.PasteCheck(page, true);
  g_assert_true(check());
  // Reattaching a virtual keyboard can cycle the active frame. Only the
  // original field is still eligible. The address bar must invalidate it.
  WaitForEvent(child, 'c', "window:activate");
  g_assert_true(check());
  Expect(child, 'a');
  g_assert_false(check());
  g_assert_true(editor.Commit(page, "X", false) == InsertResult::kNotSent);
  const auto stop = editor.Prepare(page);
  g_assert_true(editor.Validate(stop) && editor.NeedsPaste());
  editor.End(stop);
  editor.End(page);
  const auto confirmed = editor.Prepare("");
  g_assert_true(editor.Validate(confirmed));
  editor.End(confirmed);
  g_assert_true(editor.CanStart());
  Expect(child, 's');
  const auto bar = editor.Begin();
  g_assert_true(editor.Validate(bar));
  g_assert_true(editor.Commit(bar, "X", false) == InsertResult::kNotSent);
  editor.End(bar);
  Expect(child, 's');
}

void TestNestedEditor(GSubprocess* child) {
  Editor editor({});
  editor.Listen(true);
  const auto original = editor.Begin();
  g_assert_true(editor.Validate(original) && editor.NeedsPaste());
  g_assert_false(editor.PasteCheck(original, false)());
  g_assert_true(editor.Commit(original, "X", true) == InsertResult::kNotSent);
  const auto manual = editor.Prepare(original);
  g_assert_true(manual != original && editor.PasteCheck(manual, false)());
  WaitForEvent(child, 'x', "object:text-caret-moved");
  g_assert_false(editor.PasteCheck(manual, false)());
  g_assert_true(editor.Commit(manual, "X", true) == InsertResult::kNotSent);
  editor.End(manual);
  editor.End(original);
  const auto confirmed = editor.Prepare("");
  g_assert_true(editor.PasteCheck(confirmed, false)());
  WaitForEvent(child, 'z', "object:text-selection-changed");
  g_assert_false(editor.PasteCheck(confirmed, false)());
  editor.End(confirmed);
}

void TestCompetingChild(GSubprocess* child) {
  Editor editor({});
  editor.Listen(true);
  Expect(child, 'l');
  const auto id = editor.Begin();
  g_assert_false(editor.Validate(id));
  g_assert_true(editor.Commit(id, "X", true) == InsertResult::kNotSent);
  editor.End(id);
}

void TestUnverifiedWindow(GSubprocess* child) {
  Editor editor({});
  editor.Listen(true);
  Expect(child, 'l');
  const auto id = editor.Begin();
  g_assert_true(editor.Validate(id) && editor.NeedsPaste());
  // Xvfb has no window manager to confirm the active GTK 4 client.
  g_assert_true(editor.Commit(id, "X", true) == InsertResult::kNotSent);
  editor.End(id);
}

void TestReplacement(GSubprocess* child) {
  Editor editor([](const std::string&) { g_assert_not_reached(); });
  editor.Listen(true);
  Expect(child, 'l');
  const auto first = editor.Begin();
  g_assert_true(editor.Validate(first) && editor.NeedsPaste());
  Expect(child, 'h');
  g_assert_true(editor.Commit(first, "X", true) == InsertResult::kNotSent);
  editor.End(first);
  Expect(child, 'l');
  const auto id = editor.Begin();
  g_assert_true(editor.Commit(id, "", true) == InsertResult::kNotSent);
  g_assert_true(editor.Commit(id, "X", true) == InsertResult::kInserted);
  g_assert_true(editor.Commit(id, "X", true) == InsertResult::kNotSent);
  // Serve the asynchronous X11 selection request before checking the value.
  const auto deadline = g_get_monotonic_time() + 2 * G_TIME_SPAN_SECOND;
  for (;;) {
    g_assert_true(g_get_monotonic_time() < deadline);
    g_main_context_iteration(nullptr, TRUE);
    const auto next = editor.Begin();
    const bool ready = editor.Validate(next) && !editor.NeedsPaste();
    editor.End(next);
    if (ready) break;
  }
  Expect(child, 'q');
}

// GTK focus can precede publication on the private accessibility bus. Wait
// for the fixture window before starting the late listener, never retry Begin.
void WaitForPublishedWindow(GSubprocess* child) {
  if (!atspi_is_initialized()) g_assert_cmpint(atspi_init(), ==, 0);
  const auto pid =
      g_ascii_strtoull(g_subprocess_get_identifier(child), nullptr, 10);
  const auto deadline = g_get_monotonic_time() + 2 * G_TIME_SPAN_SECOND;
  while (g_get_monotonic_time() < deadline) {
    auto* window = field::FindWindow(deadline);
    if (window) {
      const auto owner = atspi_accessible_get_process_id(window, nullptr);
      g_object_unref(window);
      if (owner == pid) return;
    }
    // Let registration events run without spinning if the bus is still idle.
    const auto wake = g_timeout_add(
        10, [](gpointer) -> gboolean { return G_SOURCE_CONTINUE; }, nullptr);
    g_main_context_iteration(nullptr, TRUE);
    g_source_remove(wake);
  }
  g_error("Test editor did not publish its active window");
}

void TestPillClick() {
  using namespace std::chrono_literals;
  PillClick click;
  const auto now = std::chrono::steady_clock::now();
  g_assert_true(click.Accept(true, 400ms, now));
  g_assert_true(click.Accept(false, 400ms, now + 50ms));
  g_assert_false(click.Accept(true, 400ms, now + 100ms));
  g_assert_false(click.Accept(true, 400ms, now + 449ms));
  g_assert_true(click.Accept(true, 400ms, now + 450ms));
}

void RunCase(const char* executable, const char* mode,
             void (*check)(GSubprocess*)) {
  const auto flags = static_cast<GSubprocessFlags>(
      G_SUBPROCESS_FLAGS_STDIN_PIPE | G_SUBPROCESS_FLAGS_STDOUT_PIPE);
  g_autoptr(GSubprocess) child =
      g_subprocess_new(flags, nullptr, executable, mode, nullptr);
  g_assert_nonnull(child);
  Expect(child, 'r');
  WaitForPublishedWindow(child);
  check(child);
  g_assert_true(g_output_stream_close(g_subprocess_get_stdin_pipe(child),
                                      nullptr, nullptr));
  g_assert_true(g_subprocess_wait_check(child, nullptr, nullptr));
}
}  // namespace

int main(int argc, char** argv) {
  if (argc == 2) {
    RunTarget(argv[1]);
  } else {
    gtk_init(nullptr, nullptr);
    TestPillClick();
    for (const auto* id : {"loginOtp", "auth-2fa", "one_time_code", "mfa",
                           "verificationCode", "password", "pass_wOrd",
                           "login2OTP", "user3pin", "loginOtP", "auth_code",
                           "passwort", "sicherheitscode"}) {
      g_assert_true(ProtectedFieldId(std::string_view(id)));
      g_assert_true(ProtectedFieldId(std::wstring_view(
          std::wstring(id, id + strlen(id)))));
    }
    g_assert_false(ProtectedFieldId(std::string_view("shippingAddress")));
    g_assert_true(IsMonacoInput(std::string_view("native-edit-context")));
    g_assert_true(IsMonacoInput(
        std::wstring_view(L"inputarea monaco-mouse-cursor-text ime-input")));
    g_assert_false(IsMonacoInput(std::string_view("native-edit-context-help")));
    g_assert_false(IsMonacoInput(std::wstring_view(L"inputarea")));
    test_clipboard::TestSelection();
    test_clipboard::TestConsecutivePastes();
    RunCase(argv[0], "--search", TestUnverifiedWindow);
    RunCase(argv[0], "--search", TestLateFocus);
    RunCase(argv[0], "--number", TestLateFocus);
    RunCase(argv[0], "--native", TestLateFocus);
    RunCase(argv[0], "--native", TestReplacement);
    RunCase(argv[0], "--qt", TestReplacement);
    RunCase(argv[0], "--qt-child", TestCompetingChild);
    RunCase(argv[0], "--gecko", TestNestedEditor);
    RunCase(argv[0], "--native", TestDestination);
    RunCase(argv[0], "--native", TestRefocus);
    RunCase(argv[0], "--browser", TestRefocus);
    RunCase(argv[0], "--peer", TestPeerField);
    RunCase(argv[0], "--browser", TestAddressBar);
  }
}
