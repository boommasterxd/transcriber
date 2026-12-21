#pragma once

#include <atspi/atspi.h>

namespace field {
enum class Status { kBlocked, kReady, kSelected, kAddress };
enum class FocusState { kActive, kInactive, kUnavailable };

// The only supported dual focus is a native address bar over its own page.
AtspiAccessible* BrowserFocus(AtspiAccessible* frame, AtspiAccessible* first,
                              AtspiAccessible* second);
FocusState CheckFocus(AtspiAccessible* object);
bool CanReturn(AtspiAccessible* object, AtspiAccessible* frame, int caret,
               int length);
Status Inspect(AtspiAccessible* object, int* caret, int* length);
bool ReadPosition(AtspiAccessible* object, int* caret, int* length);
bool CollapseAddress(AtspiAccessible* object, int length);
}  // namespace field
