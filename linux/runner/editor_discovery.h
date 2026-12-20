#pragma once

#include <gio/gio.h>

namespace field {
// Keep application discovery active for the lifetime of the field listener.
void WatchDiscovery(GObject* listener);
}  // namespace field

namespace login_start {
// Only for a verified login launch. Field observation belongs to Editor.
void PrepareDiscovery(GApplication* app);
void FinishDiscovery();
}  // namespace login_start
