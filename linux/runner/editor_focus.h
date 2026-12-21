#pragma once

#include <atspi/atspi.h>

namespace field {
void SetTimeouts();
// Refreshes an owned window reference and returns an owned control for Inspect.
// Loading means Chromium is exposing its controls.
AtspiAccessible* FindFocus(AtspiAccessible** window, AtspiAccessible* current,
                           bool* loading);
// Validation cannot activate a browser or search outside the original window.
bool ConfirmsFocus(AtspiAccessible* window, AtspiAccessible* target);
}  // namespace field
