#include "portal_pipe.h"

#include <fcntl.h>
#include <poll.h>
#include <unistd.h>

#include <array>
#include <cerrno>
#include <utility>

namespace paste {
namespace {
// The previous owner may never supply bytes, or a reader may disappear.
// Leave both D-Bus I/O and pipe backpressure off the GTK event loop.
struct Transfer {
  std::string session;
  std::string format;
  guint serial = 0;
  Content bytes;
  Received received;
  std::function<void(bool)> done;
  int output = -1;

  bool Reading() const { return !format.empty(); }

  static bool Ready(pollfd* fd, gint64 deadline) {
    const auto left = deadline - g_get_monotonic_time();
    return left > 0 && poll(fd, 1, static_cast<int>(left / 1000)) > 0 &&
           !(fd->revents & (POLLERR | POLLNVAL));
  }

  static bool Nonblocking(int fd) {
    const auto flags = fcntl(fd, F_GETFL);
    return flags != -1 && fcntl(fd, F_SETFL, flags | O_NONBLOCK) != -1;
  }

  bool Copy(int fd) {
    if (!Reading() && bytes->empty()) return true;
    if (!Nonblocking(fd)) return false;
    const auto deadline =
        g_get_monotonic_time() + 1500 * G_TIME_SPAN_MILLISECOND;
    const auto limit = Limit(format);
    pollfd ready{fd, static_cast<short>(Reading() ? POLLIN : POLLOUT), 0};
    std::array<char, 8192> block;
    size_t sent = 0;
    while (Ready(&ready, deadline)) {
      const ssize_t count =
          Reading() ? read(fd, block.data(), block.size())
                    : write(fd, bytes->data() + sent, bytes->size() - sent);
      if (count < 0) {
        if (errno == EAGAIN || errno == EINTR) continue;
        return false;
      }
      if (!count) return Reading() && Valid(format, *bytes);
      if (Reading()) {
        if (bytes->size() + count > limit) return false;
        bytes->append(block.data(), count);
      } else {
        sent += count;
        if (sent == bytes->size()) return true;
      }
    }
    return false;
  }

  bool Exchange(GDBusConnection* bus) {
    if (!bytes) return false;
    GVariant* args =
        Reading() ? g_variant_new("(os)", session.c_str(), format.c_str())
                  : g_variant_new("(ou)", session.c_str(), serial);
    g_autoptr(GUnixFDList) files = nullptr;
    g_autoptr(GVariant) result = g_dbus_connection_call_with_unix_fd_list_sync(
        bus, kBus, kPath, kClipboard,
        Reading() ? "SelectionRead" : "SelectionWrite", args,
        G_VARIANT_TYPE("(h)"), G_DBUS_CALL_FLAGS_NONE, 1500, nullptr, &files,
        nullptr, nullptr);
    if (!result || !files) return false;
    gint handle;
    g_variant_get(result, "(h)", &handle);
    if (handle < 0 || handle >= g_unix_fd_list_get_length(files)) return false;
    const auto fd = g_unix_fd_list_get(files, handle, nullptr);
    if (fd < 0) return false;
    const bool success = Copy(fd);
    close(fd);
    return success;
  }

  static void Run(GTask* task, gpointer source, gpointer data, GCancellable*) {
    auto* transfer = static_cast<Transfer*>(data);
    if (transfer->output >= 0) {
      const auto ok = transfer->Copy(transfer->output);
      close(transfer->output);
      return g_task_return_boolean(task, ok);
    }
    auto* bus = G_DBUS_CONNECTION(source);
    const bool ok = transfer->Exchange(bus);
    if (!transfer->Reading()) {
      Complete(bus, transfer->session, transfer->serial, ok);
    }
    g_task_return_boolean(task, ok);
  }

  static void Completed(GObject*, GAsyncResult* result, gpointer) {
    auto* task = G_TASK(result);
    auto* transfer = static_cast<Transfer*>(g_task_get_task_data(task));
    const bool ok = g_task_propagate_boolean(task, nullptr);
    if (transfer->received)
      transfer->received(ok ? std::move(transfer->bytes) : nullptr);
    if (transfer->done) transfer->done(ok);
  }

  void Start(GDBusConnection* bus) {
    g_autoptr(GTask) task = g_task_new(bus, nullptr, Completed, nullptr);
    g_task_set_task_data(task, this, [](gpointer transfer) {
      delete static_cast<Transfer*>(transfer);
    });
    g_task_run_in_thread(task, Run);
  }
};
}  // namespace

void Receive(GDBusConnection* bus, const std::string& session,
             const std::string& format, Received received) {
  auto* work = new Transfer{session, format, 0, std::make_shared<std::string>(),
                            std::move(received), {}};
  work->Start(bus);
}

void Complete(GDBusConnection* bus, const std::string& session, guint serial,
              bool success) {
  g_dbus_connection_call(
      bus, kBus, kPath, kClipboard, "SelectionWriteDone",
      g_variant_new("(oub)", session.c_str(), serial, success), nullptr,
      G_DBUS_CALL_FLAGS_NONE, 1500, nullptr, nullptr, nullptr);
}

void Provide(GDBusConnection* bus, const std::string& session, guint serial,
             Content content, std::function<void(bool)> done) {
  auto* work = new Transfer{session,        {}, serial, std::move(content), {},
                            std::move(done)};
  work->Start(bus);
}

void WriteCopy(int fd, Content content, std::function<void(bool)> done) {
  auto* work = new Transfer{{}, {}, 0, std::move(content), {}, std::move(done), fd};
  work->Start(nullptr);
}
}  // namespace paste
