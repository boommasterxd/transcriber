#pragma once

#include <gio/gio.h>

#include <functional>

namespace field {
// Keep application discovery active for the lifetime of the field listener.
void WatchDiscovery(GObject* listener);
// Setup may check the desktop service before any editor listener exists.
void DiscoveryHelp(std::function<void(const char*)> done);
// Only an explicit system-wide activation may request a settings change.
void EnableDiscovery(std::function<void(bool)> done);
}  // namespace field

namespace login_start {
// Only for a verified login launch. Field observation belongs to Editor.
void PrepareDiscovery(GApplication* app);
void FinishDiscovery();
}  // namespace login_start
