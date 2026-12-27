#pragma once

#include <X11/Xlib.h>
#include <dlfcn.h>

// XRes identifies resources from a single X connection without relying
// on window titles or client-supplied PID properties.
struct X11Client {
  XID base;
  XID mask;

  bool Owns(Window window) const {
    return base && window && (window & ~mask) == base;
  }
};

inline X11Client ClientOf(Display* display, Window window) {
  using Query = Status (*)(Display*, int*, X11Client**);
  static auto* library = dlopen("libXRes.so.1", RTLD_LAZY | RTLD_LOCAL);
  static auto query = library ? reinterpret_cast<Query>(
                                    dlsym(library, "XResQueryClients"))
                              : nullptr;
  if (!query || !window) return {};
  int count = 0;
  X11Client* clients = nullptr;
  if (!query(display, &count, &clients)) return {};
  X11Client result{};
  for (int i = 0; i < count; ++i) {
    if (clients[i].Owns(window)) {
      result = clients[i];
      break;
    }
  }
  XFree(clients);
  return result;
}

inline bool SameX11Client(Display* display, Window first, Window second) {
  return first != second && ClientOf(display, first).Owns(second);
}
