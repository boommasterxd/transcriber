#include "instance.h"

#include <algorithm>
#include <cstring>

namespace {
constexpr ULONG_PTR kOpen = 0x544e4155;
constexpr DWORD kMaximumPath = 32768 * 4;

bool SameApplication(HWND other) {
  DWORD pid = 0;
  if (!GetWindowThreadProcessId(other, &pid) || pid == GetCurrentProcessId()) {
    return false;
  }
  HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  if (!process) return false;
  std::wstring remote(32768, L'\0');
  auto length = static_cast<DWORD>(remote.size());
  const BOOL success =
      QueryFullProcessImageNameW(process, 0, remote.data(), &length);
  CloseHandle(process);
  if (!success || !length) return false;
  std::wstring local(32768, L'\0');
  const DWORD size = GetModuleFileNameW(nullptr, local.data(),
                                        static_cast<DWORD>(local.size()));
  return length == size &&
         CompareStringOrdinal(local.data(), static_cast<int>(size),
                              remote.data(), static_cast<int>(length),
                              TRUE) == CSTR_EQUAL;
}
}  // namespace

Instance::Instance() {
  lock_ = CreateMutexW(nullptr, FALSE, L"Local\\com.transcriber.app.single");
  primary_ = lock_ && GetLastError() != ERROR_ALREADY_EXISTS;
  ready_ =
      CreateEventW(nullptr, TRUE, FALSE, L"Local\\com.transcriber.app.ready");
  if (primary_ && ready_) ResetEvent(ready_);
}

Instance::~Instance() {
  if (ready_) CloseHandle(ready_);
  if (lock_) CloseHandle(lock_);
}

void Instance::Ready() {
  if (ready_) SetEvent(ready_);
}

bool Instance::Forward(const std::vector<std::string>& paths) {
  if (!ready_ || WaitForSingleObject(ready_, 6000) != WAIT_OBJECT_0)
    return false;
  HWND target = FindWindowW(kWindowClassName, nullptr);
  if (!target || !SameApplication(target)) return false;
  HWND sender = CreateWindowExW(0, L"STATIC", nullptr, 0, 0, 0, 0, 0,
                                HWND_MESSAGE, nullptr, nullptr, nullptr);
  if (!sender) return false;
  DWORD pid = 0;
  GetWindowThreadProcessId(target, &pid);
  AllowSetForegroundWindow(pid);
  bool ok = true;
  const auto count = std::clamp<size_t>(paths.size(), 1, 8);
  for (size_t i = 0; i < count; ++i) {
    std::string path = paths.empty() ? "" : paths[i];
    if (path.size() > kMaximumPath) continue;
    COPYDATASTRUCT data{kOpen, static_cast<DWORD>(path.size() + 1),
                        path.data()};
    DWORD_PTR accepted = 0;
    if (!SendMessageTimeoutW(target, WM_COPYDATA,
                             reinterpret_cast<WPARAM>(sender),
                             reinterpret_cast<LPARAM>(&data),
                             SMTO_ABORTIFHUNG | SMTO_BLOCK, 2000, &accepted) ||
        !accepted) {
      ok = false;
      break;
    }
  }
  DestroyWindow(sender);
  return ok;
}

bool Instance::Receive(WPARAM sender, LPARAM data, std::string* path) {
  const auto* request = reinterpret_cast<const COPYDATASTRUCT*>(data);
  if (!request || request->dwData != kOpen || !request->lpData ||
      !request->cbData || request->cbData > kMaximumPath + 1 ||
      !SameApplication(reinterpret_cast<HWND>(sender)))
    return false;
  const auto* value = static_cast<const char*>(request->lpData);
  const auto length = request->cbData - 1;
  if (value[length] || std::memchr(value, 0, length)) return false;
  if (length && !MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, value,
                                     static_cast<int>(length), nullptr, 0))
    return false;
  path->assign(value, length);
  return true;
}
