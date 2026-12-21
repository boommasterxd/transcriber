#include <glib-unix.h>
#include <gtk/gtk.h>

#include <cstdio>

#include "clipboard_formats.h"
#include "editor.h"
#include "editor_window.h"
#include "field_identifier.h"
#include "pill_click.h"

namespace {
struct Fields {
  GtkWidget* entry = gtk_entry_new();
  GtkWidget* other = gtk_entry_new();
  GtkWidget* button = gtk_button_new();
};

// Only the isolated browser fixture modifies GTK's accessibility provider.
// Simulate Chromium keeping the page focused while the native toolbar takes
// input, without sending a focus change to the listener.
namespace browser {
AtkObject* address = nullptr;
bool in_toolbar = false;
decltype(AtkObjectClass::get_attributes) attributes;
decltype(AtkObjectClass::ref_state_set) states;

AtkAttributeSet* Attributes(AtkObject* object) {
  auto* all = attributes ? attributes(object) : nullptr;
  if (object != address) return all;
  auto* name = g_new0(AtkAttribute, 1);
  name->name = g_strdup("class");
  name->value = g_strdup("OmniboxViewViews");
  return g_slist_prepend(all, name);
}

AtkStateSet* States(AtkObject* object) {
  auto* result = states(object);
  if (in_toolbar && object == address)
    atk_state_set_add_state(result, ATK_STATE_FOCUSED);
  return result;
}

void Add(GtkWidget* root, GtkWidget* field, AtkRole role) {
  auto* group = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
  gtk_container_add(GTK_CONTAINER(root), group);
  atk_object_set_role(gtk_widget_get_accessible(group), role);
  gtk_container_add(GTK_CONTAINER(group), field);
}

void Install(GtkWidget* box, const Fields& fields) {
  Add(box, fields.other, ATK_ROLE_TOOL_BAR);
  // A web comment dialog has no ACTIVE state of its own. Its field must
  // remain usable, but must lose to the real address bar on dual focus.
  auto* dialog = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
  Add(box, dialog, ATK_ROLE_DOCUMENT_WEB);
  atk_object_set_role(gtk_widget_get_accessible(dialog), ATK_ROLE_DIALOG);
  gtk_container_add(GTK_CONTAINER(dialog), fields.entry);
  gtk_entry_set_text(GTK_ENTRY(fields.other), "url");
  auto* util = ATK_UTIL_CLASS(g_type_class_ref(ATK_TYPE_UTIL));
  util->get_toolkit_name = [] { return "Chromium"; };
  g_type_class_unref(util);
  address = gtk_widget_get_accessible(fields.other);
  atk_object_set_role(address, ATK_ROLE_ENTRY);
  auto* klass = ATK_OBJECT_GET_CLASS(address);
  attributes = klass->get_attributes;
  states = klass->ref_state_set;
  klass->get_attributes = Attributes;
  klass->ref_state_set = States;
}
}  // namespace browser

// GTK 4 search boxes have ENTRY and SENSITIVE without ENABLED. Simulate
// the bridge on our existing GTK 3 fixture so CI needs no second toolkit.
namespace search {
decltype(AtkObjectClass::ref_state_set) states;
AtkStateSet* States(AtkObject* object) {
  auto* result = states(object);
  atk_state_set_remove_state(result, ATK_STATE_ENABLED);
  return result;
}

void Install(const Fields& fields) {
  auto* util = ATK_UTIL_CLASS(g_type_class_ref(ATK_TYPE_UTIL));
  util->get_toolkit_name = [] { return "GTK"; };
  g_type_class_unref(util);
  auto* entry = gtk_widget_get_accessible(fields.entry);
  atk_object_set_role(entry, ATK_ROLE_ENTRY);
  atk_object_set_role(gtk_widget_get_accessible(fields.other), ATK_ROLE_TEXT);
  auto* klass = ATK_OBJECT_GET_CLASS(entry);
  states = klass->ref_state_set;
  klass->ref_state_set = States;
}
}  // namespace search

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
    case 'u':
      g_assert_cmpstr(gtk_entry_get_text(GTK_ENTRY(fields->other)), ==, "urlX");
      g_assert_cmpstr(gtk_entry_get_text(GTK_ENTRY(fields->entry)), ==, "abcd");
      Reply('u');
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
  if (g_str_equal(mode, "--browser")) {
    browser::Install(box, fields);
  } else {
    gtk_container_add(GTK_CONTAINER(box), fields.entry);
    gtk_container_add(GTK_CONTAINER(box), fields.other);
    gtk_container_add(GTK_CONTAINER(box), fields.button);
    const bool peer = g_str_equal(mode, "--peer");
    gtk_entry_set_visibility(GTK_ENTRY(fields.other), peer);
    if (g_str_equal(mode, "--search")) search::Install(fields);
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

void TestRefocus(GSubprocess* child) {
  std::string lost;
  Editor editor([&](const std::string& id) { lost = id; });
  editor.Listen(true);
  Expect(child, 'm');
  const auto original = editor.Begin();
  g_assert_true(editor.Validate(original));
  Expect(child, 'p');
  while (lost.empty()) g_main_context_iteration(nullptr, TRUE);
  Expect(child, 'e');
  const auto stop = editor.Prepare(original);
  g_assert_true(editor.Validate(stop));
  g_assert_true(editor.Commit(stop, "X", false) == InsertResult::kInserted);
  Expect(child, 'v');
}

void TestPeerField(GSubprocess* child) {
  std::string lost;
  Editor editor([&](const std::string& id) { lost = id; });
  editor.Listen(true);
  const auto original = editor.Begin();
  g_assert_true(editor.Validate(original));
  Expect(child, 'p');
  while (lost.empty()) g_main_context_iteration(nullptr, TRUE);
  const auto stop = editor.Prepare(original);
  g_assert_true(editor.Validate(stop));
  g_assert_true(editor.Commit(stop, "X", false) == InsertResult::kInserted);
  Expect(child, 't');
}

void WaitForWindow(GSubprocess* child, char command, const char* event) {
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
  g_assert_true(editor.Validate(page));
  g_assert_true(editor.Prepare(page) == page);
  WaitForWindow(child, 'd', "window:deactivate");
  auto check = editor.PasteCheck(page, true);
  g_assert_true(check());
  // Reattaching a virtual keyboard can cycle the active frame. Only the
  // original field is still eligible. The address bar must invalidate it.
  WaitForWindow(child, 'c', "window:activate");
  g_assert_true(check());
  Expect(child, 'a');
  g_assert_false(check());
  g_assert_true(editor.Commit(page, "X", false) == InsertResult::kNotSent);
  g_assert_true(editor.Prepare(page).empty());
  editor.End(page);
  g_assert_true(editor.Prepare("").empty());
  g_assert_true(editor.CanStart());
  Expect(child, 's');
  const auto bar = editor.Begin();
  g_assert_true(editor.Commit(bar, "X", false) == InsertResult::kInserted);
  Expect(child, 'u');
}

// GNOME and Qt can announce several encodings for one copied picture.
// Preserve the picture and any distinct rich/text parts. Never replace
// protected or file selections just because they also offer a preview.
void TestClipboardSelection() {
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

  for (const char* marker : {paste::kSecret, "text/uri-list", "private/item"}) {
    const char* protected_offer[] = {"image/png", "text/plain", marker};
    g_assert_false(paste::Plan(protected_offer, G_N_ELEMENTS(protected_offer))
                       .has_value());
  }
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
    TestPillClick();
    for (const auto* id : {"loginOtp", "auth-2fa", "one_time_code",
                           "verificationCode", "mfa", "password",
                           "login2OTP", "user3pin", "loginOtP", "auth_code",
                           "pass_wOrd", "passwort", "sicherheitscode"}) {
      g_assert_true(ProtectedFieldId(std::string_view(id)));
      g_assert_true(ProtectedFieldId(std::wstring_view(
          std::wstring(id, id + strlen(id)))));
    }
    g_assert_false(ProtectedFieldId(std::string_view("shippingAddress")));
    TestClipboardSelection();
    RunCase(argv[0], "--search", TestLateFocus);
    RunCase(argv[0], "--number", TestLateFocus);
    RunCase(argv[0], "--native", TestLateFocus);
    RunCase(argv[0], "--native", TestDestination);
    RunCase(argv[0], "--native", TestRefocus);
    RunCase(argv[0], "--browser", TestRefocus);
    RunCase(argv[0], "--peer", TestPeerField);
    RunCase(argv[0], "--browser", TestAddressBar);
  }
}
