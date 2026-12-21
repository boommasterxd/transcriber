#pragma once

#include <gtk/gtk.h>

#include <algorithm>
#include <cmath>

// Shape only the corner rows. The middle of a tall window is one rectangle.
inline cairo_region_t* RoundedBounds(int width, int height, int requested) {
  const int radius = std::min({width / 2, height / 2, requested});
  cairo_rectangle_int_t strip{0, radius, width, height - 2 * radius};
  auto* region = cairo_region_create_rectangle(&strip);
  for (int row = 0; row < radius; ++row) {
    const double y = radius - row - .5;
    const int x = radius - std::lround(std::sqrt(radius * radius - y * y));
    strip = {x, row, width - x * 2, 1};
    cairo_region_union_rectangle(region, &strip);
    strip.y = height - 1 - row;
    cairo_region_union_rectangle(region, &strip);
  }
  return region;
}
