#pragma once

#include <flutter_linux/flutter_linux.h>

namespace login_start {
// A stale session-manager command must not launch a disabled or moved app.
bool Enabled();
void Handle(FlMethodCall* call, FlValue* value);
}  // namespace login_start
