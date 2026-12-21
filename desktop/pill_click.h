#pragma once

#include <chrono>

// The same button stops, inserts and starts recording. A rapid second
// click on Stop or Insert must not open the microphone as the pill shrinks.
class PillClick {
  using Clock = std::chrono::steady_clock;

 public:
  bool Accept(bool start, std::chrono::milliseconds interval,
              Clock::time_point now = Clock::now()) {
    if (start) return now >= allow_start_;
    allow_start_ = now + interval;
    return true;
  }

 private:
  Clock::time_point allow_start_ = Clock::time_point::min();
};
