#pragma once

#include <flutter_linux/flutter_linux.h>

#include <functional>
#include <memory>
#include <optional>

#include "field_point.h"

class Overlay {
 public:
  using Action = std::function<void(const char*)>;
  explicit Overlay(Action action);
  ~Overlay();
  void Configure(FlValue* values);
  void Present(FlValue* values);
  bool ReplaceClipboard(int seconds, bool can_extend);
  void Follow(std::optional<FieldPoint> point);
  bool Available();
  void Reset();

 private:
  struct Window;
  Action action_;
  std::unique_ptr<Window> window_;
  FlValue* style_ = nullptr;
};
