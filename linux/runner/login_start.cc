#include "login_start.h"

#include <unistd.h>

#include <cerrno>
#include <string>

#include "channel_values.h"
#include "desktop_entry.h"

namespace login_start {
namespace {
constexpr char kGroup[] = "Desktop Entry";
constexpr char kOwner[] = "X-Transcriber-Autostart";
constexpr char kFile[] = APPLICATION_ID ".desktop";
enum class Request { kRead, kEnable, kDisable };
enum class Status { kOff, kOn, kOtherVersion, kUnmanaged, kFailed };

// An AppImage mount disappears at exit. Only accept its external path if
// the current executable is actually inside that mount.
std::string Executable() {
  g_autofree char* exe = g_file_read_link("/proc/self/exe", nullptr);
  if (!exe) return {};
  const char* dir = g_getenv("APPDIR");
  if (dir && g_path_is_absolute(dir)) {
    g_autofree char* mounted =
        g_build_filename(dir, "usr/lib/transcriber/transcriber", nullptr);
    if (g_str_equal(exe, mounted)) {
      const char* image = g_getenv("APPIMAGE");
      return image && g_path_is_absolute(image) ? image : "";
    }
  }
  return exe;
}

std::string Command(const std::string& path) {
  if (path.empty() || !g_utf8_validate(path.c_str(), -1, nullptr)) return {};
  // Quote the argument for the Desktop Entry Exec grammar. GKeyFile handles
  // the separate key-file escaping. Never invoke a shell or expand field codes.
  std::string command = "\"";
  for (const unsigned char ch : path) {
    if (ch < 32 || ch == 127 || ch == '%' || ch == '=') return {};
    if (ch == '"' || ch == '\\' || ch == '$' || ch == '`') command += '\\';
    command += ch;
  }
  return command + "\" --autostart";
}

Status Inspect(GKeyFile* entry, const std::string& exe) {
  if (!g_key_file_get_boolean(entry, kGroup, kOwner, nullptr))
    return Status::kUnmanaged;
  constexpr char kGnome[] = "X-GNOME-Autostart-enabled";
  if (g_key_file_get_boolean(entry, kGroup, "Hidden", nullptr) ||
      (g_key_file_has_key(entry, kGroup, kGnome, nullptr) &&
       !g_key_file_get_boolean(entry, kGroup, kGnome, nullptr)))
    return Status::kOff;
  g_autofree char* target =
      g_key_file_get_string(entry, kGroup, "TryExec", nullptr);
  g_autofree char* command = g_key_file_get_string(entry, kGroup, "Exec", nullptr);
  if (!command || !*command || !target) return Status::kUnmanaged;
  return exe == target && Command(exe) == command ? Status::kOn
                                                   : Status::kOtherVersion;
}

Status Read(const char* path, const std::string& exe, bool* exists) {
  g_autoptr(GKeyFile) entry = g_key_file_new();
  const auto result = desktop_entry::Read(path, entry);
  using desktop_entry::ReadResult;
  if (result == ReadResult::kMissing) return Status::kOff;
  if (result == ReadResult::kInvalid) return Status::kUnmanaged;
  if (result == ReadResult::kFailed) return Status::kFailed;
  *exists = true;
  return Inspect(entry, exe);
}

bool Write(const char* path, const std::string& exe) {
  const auto command = Command(exe);
  if (command.empty() || !g_file_test(exe.c_str(), G_FILE_TEST_IS_EXECUTABLE))
    return false;
  g_autoptr(GKeyFile) entry = g_key_file_new();
  g_key_file_set_string(entry, kGroup, "Type", "Application");
  g_key_file_set_string(entry, kGroup, "Name", "Transcriber");
  g_key_file_set_string(entry, kGroup, "Icon", APPLICATION_ID);
  g_key_file_set_string(entry, kGroup, "TryExec", exe.c_str());
  g_key_file_set_string(entry, kGroup, "Exec", command.c_str());
  g_key_file_set_boolean(entry, kGroup, "StartupNotify", FALSE);
  g_key_file_set_boolean(entry, kGroup, kOwner, TRUE);
  gsize size = 0;
  g_autofree char* data = g_key_file_to_data(entry, &size, nullptr);
  g_autofree char* parent = g_path_get_dirname(path);
  if (!data || size > desktop_entry::kMaxSize ||
      g_mkdir_with_parents(parent, 0700))
    return false;
  return g_file_set_contents_full(path, data, size, G_FILE_SET_CONTENTS_CONSISTENT,
                                  0600, nullptr);
}

// The user's XDG entry is the setting. Merely opening the app or preferences
// never creates, repairs or enables it, including after an external disable.
Status Apply(Request request) {
  const auto* config = g_get_user_config_dir();
  if (!g_path_is_absolute(config)) return Status::kFailed;
  g_autofree char* path = g_build_filename(config, "autostart", kFile, nullptr);
  const auto exe = Executable();
  bool exists = false;
  const auto status = Read(path, exe, &exists);
  if (request == Request::kRead || status == Status::kUnmanaged ||
      status == Status::kFailed)
    return status;
  if (request == Request::kDisable) {
    if (exists && unlink(path) && errno != ENOENT) return Status::kFailed;
    return Status::kOff;
  }
  if (status != Status::kOn && !Write(path, exe)) return Status::kFailed;
  return Read(path, exe, &exists);
}

void Respond(GObject* source, GAsyncResult* result, gpointer) {
  auto* call = FL_METHOD_CALL(source);
  const auto status =
      static_cast<Status>(g_task_propagate_int(G_TASK(result), nullptr));
  if (status == Status::kFailed) return Failure(call, "autostart");
  const char* label = "off";
  if (status == Status::kOn) label = "on";
  if (status == Status::kOtherVersion) label = "moved";
  if (status == Status::kUnmanaged) label = "external";
  g_autoptr(FlValue) value = fl_value_new_string(label);
  Success(call, value);
}
}  // namespace

bool Enabled() { return Apply(Request::kRead) == Status::kOn; }

void Handle(FlMethodCall* call, FlValue* value) {
  auto request = Request::kRead;
  if (value && fl_value_get_type(value) == FL_VALUE_TYPE_BOOL) {
    request = fl_value_get_bool(value) ? Request::kEnable : Request::kDisable;
  }
  g_autoptr(GTask) task = g_task_new(call, nullptr, Respond, nullptr);
  g_task_set_task_data(task, GINT_TO_POINTER(static_cast<int>(request)), nullptr);
  g_task_run_in_thread(task, [](GTask* task, gpointer, gpointer data,
                                GCancellable*) {
    auto action = static_cast<Request>(GPOINTER_TO_INT(data));
    g_task_return_int(task, static_cast<int>(Apply(action)));
  });
}
}  // namespace login_start
