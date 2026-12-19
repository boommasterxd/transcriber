#include "shortcuts.h"

#include <charconv>
#include <map>
#include <utility>

namespace {
constexpr int kDictate = 0x4151;
constexpr int kShow = kDictate + 1;
constexpr std::array<const char*, 3> kActions{
    "show", "shortcutPause", "shortcutDiscard"};
constexpr UINT_PTR kRelease = 0x4153;

UINT MainKey(const std::string& token) {
  if (token.size() == 1) {
    const char key = token[0];
    if (key >= 'a' && key <= 'z') return static_cast<UINT>(key - 'a' + 'A');
    if (key >= '0' && key <= '9') return static_cast<UINT>(key);
  }
  if (token.size() > 1 && token[0] == 'F') {
    unsigned number = 0;
    const auto* end = token.data() + token.size();
    const auto result = std::from_chars(token.data() + 1, end, number);
    if (result.ec == std::errc{} && result.ptr == end && number > 0 &&
        number <= 24)
      return VK_F1 + number - 1;
  }
  static const std::map<std::string, UINT> keys{
      {"space", VK_SPACE},   {"Insert", VK_INSERT},  {"Return", VK_RETURN},
      {"Pause", VK_PAUSE},   {"Home", VK_HOME},      {"End", VK_END},
      {"Page_Up", VK_PRIOR}, {"Page_Down", VK_NEXT}, {"Up", VK_UP},
      {"Down", VK_DOWN},     {"Left", VK_LEFT},      {"Right", VK_RIGHT},
      {"Delete", VK_DELETE}, {"BackSpace", VK_BACK}};
  auto match = keys.find(token);
  return match == keys.end() ? 0 : match->second;
}
}  // namespace

Shortcuts::Shortcuts(HWND window, Action action)
    : window_(window), action_(std::move(action)) {}

Shortcuts::~Shortcuts() {
  KillTimer(window_, kRelease);
  Remove();
}

bool Shortcuts::Parse(const std::string& accelerator, Chord* chord) {
  if (accelerator.empty()) return true;
  if (accelerator.size() > 40) return false;
  size_t start = 0;
  for (;;) {
    const auto end = accelerator.find('+', start);
    const auto part = accelerator.substr(start, end - start);
    if (end == std::string::npos) {
      chord->key = MainKey(part);
      break;
    }
    if (part == "CTRL")
      chord->mods |= MOD_CONTROL;
    else if (part == "ALT")
      chord->mods |= MOD_ALT;
    else if (part == "SHIFT")
      chord->mods |= MOD_SHIFT;
    else if (part == "LOGO")
      chord->mods |= MOD_WIN;
    else
      return false;
    start = end + 1;
  }
  // The Copilot chord is Shift + Win + F23 when made available by Windows.
  // Never intercept system-reserved keys with a global keyboard hook.
  return chord->key != 0 && chord->key != VK_F12 &&
         ((chord->mods & (MOD_CONTROL | MOD_ALT | MOD_WIN)) ||
          (chord->key >= VK_F1 && chord->key <= VK_F24));
}

void Shortcuts::Remove() {
  for (size_t i = 0; i < bindings_.size(); ++i) {
    if (bindings_[i].key)
      UnregisterHotKey(window_, kDictate + static_cast<int>(i));
  }
  bindings_ = {};
}

bool Shortcuts::Install(const Bindings& bindings) {
  for (size_t i = 0; i < bindings.size(); ++i) {
    const auto& key = bindings[i];
    if (key.key && !RegisterHotKey(window_, kDictate + static_cast<int>(i),
                                   key.mods | MOD_NOREPEAT, key.key)) {
      Remove();
      return false;
    }
    bindings_[i] = key;
  }
  return true;
}

bool Shortcuts::Bind(const std::array<std::string, 4>& triggers) {
  Bindings next{};
  for (size_t i = 0; i < next.size(); ++i) {
    if (!Parse(triggers[i], &next[i])) return false;
  }
  const auto old = bindings_;
  Remove();
  if (Install(next)) return true;
  Install(old);
  return false;
}

void Shortcuts::Release() {
  const auto elapsed = GetTickCount64() - pressed_;
  KillTimer(window_, kRelease);
  down_ = 0;
  action_("release", static_cast<int>(elapsed > 600000 ? 600000 : elapsed));
}

bool Shortcuts::Message(UINT message, WPARAM wparam) {
  if (message == WM_HOTKEY && wparam >= kShow &&
      wparam < kShow + kActions.size()) {
    if (bindings_[wparam - kDictate].key) action_(kActions[wparam - kShow], 0);
    return true;
  }
  if (message == WM_HOTKEY && wparam == kDictate && bindings_[0].key) {
    if (down_) return true;
    down_ = bindings_[0].key;
    pressed_ = GetTickCount64();
    action_("press", 0);
    if (!SetTimer(window_, kRelease, 16, nullptr)) Release();
    return true;
  }
  if (message == WM_TIMER && wparam == kRelease) {
    // WM_HOTKEY has no key-up message. Query the one assigned key only.
    if (down_ && !(GetAsyncKeyState(static_cast<int>(down_)) & 0x8000))
      Release();
    return true;
  }
  return false;
}
