#pragma once

#include <atspi/atspi.h>

#include <optional>
#include <string>

#include "field_point.h"

namespace field {
std::string Toolkit(AtspiAccessible* object);
bool HasState(AtspiAccessible* object, AtspiStateType state);
bool HasNativeFocus(AtspiAccessible* current);
bool ActiveWindow(AtspiAccessible* window);
// Require the same active native X11 window and process as the AT-SPI field.
bool ActiveX11Client(unsigned long window, guint pid);
// True only for a verified window-manager frame around the focused X11 client.
bool DecorationOf(AtspiAccessible* frame, AtspiAccessible* client);
// Owned outermost web document, only for a focused descendant of frame.
AtspiAccessible* PageOf(AtspiAccessible* frame, AtspiAccessible* field,
                        gint64 deadline);
std::optional<FieldPoint> Center(AtspiAccessible* object, AtspiAccessible* frame);
// Returns an owned reference only if a single active window was found.
AtspiAccessible* FindWindow(gint64 deadline);
}  // namespace field
