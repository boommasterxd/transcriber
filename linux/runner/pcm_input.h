#pragma once

#include <flutter_linux/flutter_linux.h>

#include <memory>

// One bounded pull at a time. The platform thread never waits for a device.
class PcmInput {
 public:
  PcmInput();
  ~PcmInput();
  static void PrepareFactories();
  void Call(FlMethodCall* call);

 private:
  struct Stream;
  struct Operation;
  std::shared_ptr<Stream> stream_;
};
