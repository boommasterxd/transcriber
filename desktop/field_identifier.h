#pragma once

#include <algorithm>
#include <string>
#include <string_view>

namespace field_identifier {
template <typename Char>
bool HasClass(std::basic_string_view<Char> classes, std::string_view name) {
  while (!classes.empty()) {
    const auto end = classes.find(' ');
    const auto token = classes.substr(0, end);
    if (std::equal(token.begin(), token.end(), name.begin(), name.end()))
      return true;
    if (end == classes.npos) break;
    classes.remove_prefix(end + 1);
  }
  return false;
}

template <typename Char>
bool Uppercase(Char c) {
  return c >= 'A' && c <= 'Z';
}

template <typename Char>
bool Lowercase(Char c) {
  return c >= 'a' && c <= 'z';
}

template <typename Char>
bool HasProtectedToken(std::basic_string_view<Char> id,
                       std::string_view normalized) {
  // Avoid matching short tokens inside unrelated words such as "shipping".
  for (size_t i = 0; i + 3 <= id.size(); ++i) {
    const bool boundary = !i || normalized[i - 1] == ' ' ||
        (Lowercase(id[i - 1]) && Uppercase(id[i]));
    if (!boundary) continue;
    const auto token = normalized.substr(i, 3);
    if (token == "otp" || token == "pin" || token == "mfa") return true;
  }
  return false;
}
}  // namespace field_identifier

// Monaco can expose a separate input element with a permanently collapsed
// caret even while its actual editor has an active selection.
template <typename Char>
bool IsMonacoInput(std::basic_string_view<Char> classes) {
  using field_identifier::HasClass;
  return HasClass(classes, "native-edit-context") ||
         (HasClass(classes, "inputarea") &&
          HasClass(classes, "monaco-mouse-cursor-text"));
}

// Compare control identifiers only, never accessible names, values or labels.
// Normalize separators and camel case in e.g. login_otp and verificationCode.
template <typename Char>
bool ProtectedFieldId(std::basic_string_view<Char> id) {
  if (id.size() > 1024) return true;
  std::string key;
  key.reserve(id.size());
  std::string normalized;
  normalized.reserve(id.size());
  for (const auto c : id) {
    const bool upper = field_identifier::Uppercase(c);
    const bool letter = upper || field_identifier::Lowercase(c);
    const char lower = letter ? static_cast<char>(upper ? c + ('a' - 'A') : c) : ' ';
    normalized += lower;
    if (letter) key += lower;
    if (c >= '0' && c <= '9') key += static_cast<char>(c);
  }
  for (const auto* marker :
       {"password", "passwort", "passwd", "passcode", "onetimecode", "onetimepass",
        "2fa", "twofactor", "totp", "hotp", "verificationcode",
        "securitycode", "authcode", "smscode", "logincode", "ccnumber",
        "cccsc", "sicherheitscode", "bestaetigungscode"}) {
    if (key.find(marker) != std::string::npos) return true;
  }
  return field_identifier::HasProtectedToken(id, normalized);
}
