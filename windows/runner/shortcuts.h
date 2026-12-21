#pragma once

#include <windows.h>

#include <array>
#include <functional>
#include <string>

class Shortcuts {
 public:
  using Action = std::function<void(const std::string&, int)>;
  Shortcuts(HWND window, Action action);
  ~Shortcuts();
  bool Bind(const std::array<std::string, 4>& triggers);
  bool Message(UINT message, WPARAM wparam);

 private:
  struct Chord {
    UINT mods = 0;
    UINT key = 0;
  };
  using Bindings = std::array<Chord, 4>;
  static bool Parse(const std::string& accelerator, Chord* chord);
  bool Install(const Bindings& bindings);
  void Remove();
  void Release();

  HWND window_;
  Action action_;
  Bindings bindings_{};
  UINT down_ = 0;
  ULONGLONG pressed_ = 0;
};
