#include <signal.h>
#include <sys/stat.h>
#include <unistd.h>

#include "my_application.h"

int main(int argc, char** argv) {
  // Keep the database, cached audio and local preferences private by default.
  umask(0077);
  // A clipboard client can close its transfer pipe at any time.
  signal(SIGPIPE, SIG_IGN);
  g_set_application_name("Transcriber");
  g_autoptr(MyApplication) app = my_application_new();
  const int result = g_application_run(G_APPLICATION(app), argc, argv);
  if (result || !g_object_get_data(G_OBJECT(app), "restart")) return result;
  // Release the single-instance name and GTK before replacing this process.
  // Keeping the PID also keeps the AppImage mount alive. Never replay a
  // shared audio path, an activation token or --autostart.
  const bool updated = GPOINTER_TO_INT(g_object_get_data(G_OBJECT(app), "restart")) == 2;
  g_clear_object(&app);
  g_unsetenv("DESKTOP_STARTUP_ID");
  g_unsetenv("XDG_ACTIVATION_TOKEN");
  if (updated) {
    // Reopen the new package, not the previous mounted or deleted binary.
    g_autofree char* running = g_file_read_link("/proc/self/exe", nullptr);
    const auto* mount = g_getenv("APPDIR");
    const auto* image = g_getenv("APPIMAGE");
    g_autofree char* bundled = mount ? g_build_filename(mount, "usr", "lib",
        "transcriber", "transcriber", nullptr) : nullptr;
    if (running && bundled && g_str_equal(running, bundled) && image && g_path_is_absolute(image)) {
      execl(image, image, static_cast<char*>(nullptr));
    } else {
      execl("/usr/lib/transcriber/transcriber", "transcriber", static_cast<char*>(nullptr));
    }
    return 1;
  }
  execl("/proc/self/exe", argv[0], static_cast<char*>(nullptr));
  return 1;
}
