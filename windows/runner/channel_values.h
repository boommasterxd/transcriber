#pragma once

#include <flutter/encodable_value.h>
#include <windows.h>

#include <string>

using Value = flutter::EncodableValue;
using Map = flutter::EncodableMap;

inline std::wstring Wide(const std::string& value) {
  if (value.empty() || value.size() > 8 * 1024 * 1024 ||
      value.find('\0') != std::string::npos)
    return {};
  const int bytes = static_cast<int>(value.size());
  const int count = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                        value.data(), bytes, nullptr, 0);
  if (count < 1) return {};
  std::wstring text(static_cast<size_t>(count), L'\0');
  if (MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, value.data(), bytes,
                          text.data(), count) != count)
    return {};
  return text;
}

template <typename T>
T Read(const Value* value, T fallback = T{}) {
  const auto* item = value ? std::get_if<T>(value) : nullptr;
  return item ? *item : fallback;
}

inline const Value* Field(const Map& map, const char* key) {
  auto position = map.find(Value(key));
  return position == map.end() ? nullptr : &position->second;
}

inline std::string Text(const Map& map, const char* key) {
  return Read<std::string>(Field(map, key));
}

inline bool Flag(const Map& map, const char* key) {
  return Read<bool>(Field(map, key));
}

inline int64_t Number(const Map& map, const char* key) {
  const auto* value = Field(map, key);
  return Read<int64_t>(value, Read<int32_t>(value));
}

inline COLORREF ColorValue(const Map& map, const char* key) {
  const auto argb = static_cast<DWORD>(Number(map, key));
  return RGB((argb >> 16) & 255, (argb >> 8) & 255, argb & 255);
}
