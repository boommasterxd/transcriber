#pragma once

// AT-SPI screen coordinates can be window-relative on native Wayland.
struct FieldPoint {
  enum class Space { kScreenPixels, kLogicalScreen, kWindow };
  int x;
  int y;
  Space space;
};
