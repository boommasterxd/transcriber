#pragma once

#include <atspi/atspi.h>

namespace field {
enum class FieldStatus { kBlocked, kReady, kMultiple };
enum class FocusState { kActive, kInactive, kUnavailable };

struct Position {
  int start = -1;
  int end = -1;
  int length = -1;
  bool proxy = false;

  bool Selected() const { return start != end; }
  bool operator==(const Position& other) const {
    return start == other.start && end == other.end &&
           length == other.length && proxy == other.proxy;
  }
};

// Only known address-bar/page and editor/viewport pairs are unambiguous.
AtspiAccessible* ResolveDualFocus(AtspiAccessible* frame, AtspiAccessible* first,
                                  AtspiAccessible* second);
FocusState CheckFocus(AtspiAccessible* object);
bool CanReturn(AtspiAccessible* object, AtspiAccessible* frame,
               const Position& position);
FieldStatus Inspect(AtspiAccessible* object, Position* position);
bool ReadPosition(AtspiAccessible* object, Position* position);
}  // namespace field
