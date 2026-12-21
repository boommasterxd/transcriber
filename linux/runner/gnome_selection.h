#pragma once

#include <gdk/gdk.h>

#include <functional>

namespace paste {
// Only after portal approval and an inconclusive format query.
void CheckGnomeEmpty(GdkDisplay* display, std::function<void(bool)> reply);
}  // namespace paste
