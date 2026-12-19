#pragma once

#include <atspi/atspi.h>

#include <string>

namespace field {
std::string Toolkit(AtspiAccessible* object);
bool HasState(AtspiAccessible* object, AtspiStateType state);
bool HasNativeFocus(AtspiAccessible* current);
bool ActiveWindow(AtspiAccessible* window);
// Returns an owned reference only if a single active window was found.
AtspiAccessible* FindWindow(gint64 deadline);
}  // namespace field
