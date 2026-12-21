#pragma once

// Only kNotSent is safe to offer for another attempt. A timeout after an
// editor call or synthetic key event is not evidence that nothing happened.
enum class InsertResult { kNotSent, kInserted, kUncertain };

inline const char* InsertName(InsertResult result) {
  if (result == InsertResult::kNotSent) return "notSent";
  if (result == InsertResult::kInserted) return "inserted";
  return "uncertain";
}
