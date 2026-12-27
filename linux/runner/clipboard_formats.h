#pragma once

#include <glib.h>

#include <map>
#include <memory>
#include <optional>
#include <string>
#include <utility>
#include <vector>

namespace paste {
inline constexpr char kText[] = "text/plain;charset=utf-8";
inline constexpr char kPlain[] = "text/plain";
inline constexpr char kSecret[] = "x-kde-passwordManagerHint";
inline constexpr size_t kLimit = 1024 * 1024;
inline constexpr int kMaxTypes = 128;
using Content = std::shared_ptr<std::string>;
using Selection = std::map<std::string, Content>;
using Targets = std::vector<std::string>;

inline bool Plain(const std::string& type) {
  return type == kPlain || type == "UTF8_STRING" ||
         g_ascii_strcasecmp(type.c_str(), kText) == 0;
}

inline bool Raster(const std::string& type) {
  for (const char* format :
       {"image/png", "image/jpeg", "image/jpg", "image/webp", "image/gif",
        "image/avif", "image/heic", "image/heif", "image/jxl",
        "image/bmp", "image/x-bmp", "image/x-MS-bmp", "image/tiff",
        "image/x-icon", "image/x-ico", "image/x-win-bitmap",
        "image/vnd.microsoft.icon", "application/ico", "image/ico",
        "image/icon", "text/ico"}) {
    if (type == format) return true;
  }
  return false;
}

inline size_t Limit(const std::string& type) {
  return Plain(type) ? kLimit : (Raster(type) ? 32 : 4) * kLimit;
}

inline bool Valid(const std::string& type, const std::string& data) {
  if (data.size() > Limit(type)) return false;
  if (!Plain(type)) return !data.empty();
  return g_utf8_validate(data.data(), data.size(), nullptr);
}

inline bool Metadata(const std::string& type) {
  for (const char* item :
       {"STRING", "TEXT", "COMPOUND_TEXT", "TIMESTAMP", "TARGETS",
        "MULTIPLE", "SAVE_TARGETS", "chromium/x-source-url",
        "chromium/x-internal-source-rfh-token"}) {
    if (type == item) return true;
  }
  return false;
}

// Inspect the whole offer before requesting bytes. A password manager can
// advertise several encodings of the same protected text in any order.
struct Representations {
  std::string image, plain, html, rtf;
  bool qt_image = false;
  bool secret = false;

  bool Include(const std::string& type, const char* preferred_text) {
    if (g_ascii_strcasecmp(type.c_str(), kSecret) == 0) {
      secret = true;
    } else if (Plain(type)) {
      if (plain.empty() || type == preferred_text || plain == kPlain) plain = type;
    } else if (Raster(type)) {
      if (image.empty() || type == "image/png") image = type;
    } else if (type == "text/html" ||
               g_ascii_strcasecmp(type.c_str(), "text/html;charset=utf-8") == 0) {
      html = type;
    } else if (type == "text/rtf" || type == "application/rtf") {
      rtf = type;
    } else if (type == "application/x-qt-image") {
      qt_image = true;
    } else {
      return Metadata(type);
    }
    return true;
  }
};

inline std::optional<Targets> Plan(const char* const* types, size_t count,
                                   const char* preferred_text = kText) {
  if (count > kMaxTypes) return std::nullopt;
  Representations data;
  for (size_t i = 0; i < count; ++i) {
    if (!types[i] || std::char_traits<char>::length(types[i]) > 128 ||
        !data.Include(types[i], preferred_text))
      return std::nullopt;
  }
  if (data.qt_image && data.image.empty()) return std::nullopt;
  Targets targets;
  for (const auto& type : {data.image, data.plain, data.html, data.rtf}) {
    if (!type.empty()) targets.push_back(type);
  }
  if (count && targets.empty()) return std::nullopt;
  if (data.secret) {
    // No snapshot or restoration for protected plain text. Mixed offers
    // still require the same safeguards as other unsupported formats.
    if (data.plain.empty() || targets.size() != 1) return std::nullopt;
    return Targets{};
  }
  return targets;
}

inline void Save(Selection& selection, const std::string& type, Content bytes) {
  if (Plain(type)) {
    selection[kPlain] = bytes;
    selection[kText] = bytes;
    selection["UTF8_STRING"] = std::move(bytes);
  } else {
    selection[type] = std::move(bytes);
  }
}
}  // namespace paste
