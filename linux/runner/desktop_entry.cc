#include "desktop_entry.h"

#include <fcntl.h>
#include <gio/gdesktopappinfo.h>
#include <sys/stat.h>
#include <unistd.h>

#include <cerrno>
#include <cstring>
#include <string>

#include "channel_values.h"

namespace desktop_entry {
ReadResult Read(const char* path, GKeyFile* entry) {
  const int fd = open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
  if (fd < 0) {
    if (errno == ENOENT) return ReadResult::kMissing;
    return errno == ELOOP ? ReadResult::kInvalid : ReadResult::kFailed;
  }
  struct stat info {};
  if (fstat(fd, &info) || !S_ISREG(info.st_mode) || info.st_uid != geteuid() ||
      info.st_size <= 0 || info.st_size > static_cast<off_t>(kMaxSize)) {
    close(fd);
    return ReadResult::kInvalid;
  }
  char data[kMaxSize];
  const auto size = read(fd, data, sizeof(data));
  close(fd);
  if (size != info.st_size) return ReadResult::kFailed;
  if (!g_key_file_load_from_data(entry, data, size, G_KEY_FILE_NONE, nullptr))
    return ReadResult::kInvalid;
  return ReadResult::kLoaded;
}

namespace {
// Gear Lever writes TryExec and may prefix Exec with 'env KEY=value ...'.
// Parse quoting without starting a process or exporting any environment data.
bool Launches(const char* command, const char* target) {
  g_auto(GStrv) args = nullptr;
  if (!command || !g_shell_parse_argv(command, nullptr, &args, nullptr))
    return false;
  int i = 0;
  if (g_str_equal(args[0], "env") || g_str_equal(args[0], "/usr/bin/env")) {
    ++i;
    while (args[i] && !g_path_is_absolute(args[i]) && std::strchr(args[i], '='))
      ++i;
    if (g_strcmp0(args[i], "--") == 0) ++i;
  }
  return g_strcmp0(args[i], target) == 0;
}

bool Matches(const std::string& name, const struct stat& image) {
  g_autofree char* path = g_build_filename(
      g_get_user_data_dir(), "applications", name.c_str(), nullptr);
  g_autoptr(GKeyFile) entry = g_key_file_new();
  if (Read(path, entry) != ReadResult::kLoaded) return false;
  constexpr auto group = G_KEY_FILE_DESKTOP_GROUP;
  g_autofree char* target =
      g_key_file_get_string(entry, group, "TryExec", nullptr);
  struct stat info {};
  if (!target || !g_path_is_absolute(target) || stat(target, &info) ||
      info.st_dev != image.st_dev || info.st_ino != image.st_ino)
    return false;
  g_autofree char* command = g_key_file_get_string(entry, group, "Exec", nullptr);
  if (!Launches(command, target)) return false;
  g_autoptr(GDesktopAppInfo) app = g_desktop_app_info_new_from_keyfile(entry);
  return app && !g_desktop_app_info_get_is_hidden(app) &&
         g_app_info_should_show(G_APP_INFO(app));
}

std::string MenuEntry() {
  const char* path = g_getenv("APPIMAGE");
  struct stat image {};
  if (!path || !g_path_is_absolute(path) || stat(path, &image) ||
      !S_ISREG(image.st_mode))
    return {};
  for (const auto* name : {"transcriber.desktop", "gearlever_transcriber.desktop",
                           APPLICATION_ID ".desktop"}) {
    if (Matches(name, image)) return name;
  }
  g_autofree char* base = g_path_get_basename(path);
  if (!g_str_has_prefix(base, "transcriber_")) return {};
  const std::string stem(base);
  const auto name = stem.substr(0, stem.rfind('.')) + ".desktop";
  return Matches(name, image) ? name : std::string{};
}
}  // namespace

bool SetIcon(GtkWindow* window, const std::string& accent) {
  if (accent.empty() || accent.size() > 16 ||
      accent.find_first_not_of("abcdefghijklmnopqrstuvwxyz") != std::string::npos)
    return false;
  g_autofree char* exe = g_file_read_link("/proc/self/exe", nullptr);
  if (!exe) return false;
  g_autofree char* root = g_path_get_dirname(exe);
  g_autofree char* icon =
      g_build_filename(root, "data", "flutter_assets", "assets", "images",
                       "launcher", (accent + ".png").c_str(), nullptr);
  return gtk_window_set_icon_from_file(window, icon, nullptr);
}

void CheckAppImageMenu(FlMethodCall* call) {
  auto done = [](GObject* source, GAsyncResult* result, gpointer) {
    g_autofree char* name = static_cast<char*>(
        g_task_propagate_pointer(G_TASK(result), nullptr));
    g_autoptr(FlValue) value = fl_value_new_string(name);
    Success(FL_METHOD_CALL(source), value);
  };
  g_autoptr(GTask) task = g_task_new(call, nullptr, done, nullptr);
  g_task_run_in_thread(task, [](GTask* task, gpointer, gpointer, GCancellable*) {
    g_task_return_pointer(task, g_strdup(MenuEntry().c_str()), g_free);
  });
}
}  // namespace desktop_entry
