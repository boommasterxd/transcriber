#pragma once

#include <flutter_linux/flutter_linux.h>

#include <string>

namespace desktop_entry {
constexpr size_t kMaxSize = 16384;
enum class ReadResult { kMissing, kInvalid, kFailed, kLoaded };

// Only parse a bounded, ordinary file owned by the current user.
ReadResult Read(const char* path, GKeyFile* entry);
bool SetIcon(GtkWindow* window, const std::string& accent);
void CheckAppImageMenu(FlMethodCall* call);
}  // namespace desktop_entry
