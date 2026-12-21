#pragma once

#include <gio/gio.h>

#include <functional>
#include <string>

#include "clipboard_formats.h"

namespace paste {
inline constexpr char kBus[] = "org.freedesktop.portal.Desktop";
inline constexpr char kPath[] = "/org/freedesktop/portal/desktop";
inline constexpr char kClipboard[] = "org.freedesktop.portal.Clipboard";
inline constexpr char kRemote[] = "org.freedesktop.portal.RemoteDesktop";
using Received = std::function<void(Content)>;
void Receive(GDBusConnection* bus, const std::string& session,
             const std::string& format, Received received);
void Complete(GDBusConnection* bus, const std::string& session, guint serial,
              bool success);
void Provide(GDBusConnection* bus, const std::string& session, guint serial,
             Content content, std::function<void(bool)> done);
// Takes ownership of a Wayland reader's pipe. Same bounded, asynchronous
// write as a portal transfer, without a portal SelectionWriteDone request.
void WriteCopy(int fd, Content content, std::function<void(bool)> done);
}  // namespace paste
