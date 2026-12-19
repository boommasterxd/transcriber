#include "shell_preferences.h"

#include <shlobj.h>
#include <shellapi.h>
#include <wrl/client.h>

#include "resource.h"

namespace {
constexpr wchar_t kRun[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr wchar_t kName[] = L"Transcriber";

std::wstring Executable() {
  wchar_t path[MAX_PATH]{};
  const DWORD size = GetModuleFileNameW(nullptr, path, MAX_PATH);
  return size && size < MAX_PATH ? std::wstring(path, size) : std::wstring();
}
}  // namespace

std::string LoginStart(const bool* enabled) {
  const auto exe = Executable();
  if (exe.empty()) return {};
  const auto command = L"\"" + exe + L"\" --autostart";
  if (command.size() >= 260) return {};
  wchar_t value[260]{};
  DWORD size = sizeof(value);
  auto status = RegGetValueW(HKEY_CURRENT_USER, kRun, kName,
                             RRF_RT_REG_SZ, nullptr, value, &size);
  const bool present = status == ERROR_SUCCESS;
  if (!present && status != ERROR_FILE_NOT_FOUND) return {};
  if (present && (command != value || size != (command.size() + 1) * sizeof(wchar_t)))
    return "external";
  if (!enabled || *enabled == present) return present ? "on" : "off";
  if (*enabled) {
    status = RegSetKeyValueW(HKEY_CURRENT_USER, kRun, kName, REG_SZ,
                             command.c_str(), static_cast<DWORD>(
                                 (command.size() + 1) * sizeof(wchar_t)));
  } else {
    status = RegDeleteKeyValueW(HKEY_CURRENT_USER, kRun, kName);
  }
  if (status != ERROR_SUCCESS) return {};
  return *enabled ? "on" : "off";
}

bool LaunchInstaller(HWND owner, const std::wstring& path) {
  if (path.size() < 5 || path.size() >= MAX_PATH ||
      path.substr(path.size() - 4) != L".exe") return false;
  const auto zone = path + L":Zone.Identifier";
  HANDLE stream = CreateFileW(zone.c_str(), GENERIC_WRITE, 0, nullptr,
                              CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (stream == INVALID_HANDLE_VALUE) return false;
  constexpr char mark[] = "[ZoneTransfer]\r\nZoneId=3\r\n";
  DWORD written = 0;
  const bool marked = WriteFile(stream, mark, sizeof(mark) - 1, &written, nullptr)
                      && written == sizeof(mark) - 1;
  CloseHandle(stream);
  if (!marked) return false;
  SHELLEXECUTEINFOW launch{};
  launch.cbSize = sizeof(launch);
  launch.hwnd = owner;
  launch.fMask = SEE_MASK_NOASYNC;
  launch.lpVerb = L"open";
  launch.lpFile = path.c_str();
  launch.lpParameters = L"/UPDATE";
  launch.nShow = SW_SHOWNORMAL;
  return ShellExecuteExW(&launch) != FALSE;
}

int AccentIcon(const std::string& accent) {
  if (accent == "amber") return IDI_AMBER;
  if (accent == "emerald") return IDI_EMERALD;
  if (accent == "violet") return IDI_VIOLET;
  if (accent == "wine") return IDI_WINE;
  if (accent == "magenta") return IDI_MAGENTA;
  return IDI_APP_ICON;
}

// Only update the existing per-user shortcut for this exact installation.
void UpdateStartIcon(int icon) {
  using Microsoft::WRL::ComPtr;
  PWSTR programs = nullptr;
  if (FAILED(SHGetKnownFolderPath(FOLDERID_Programs, KF_FLAG_DEFAULT,
                                  nullptr, &programs))) return;
  const auto path = std::wstring(programs) + L"\\Transcriber.lnk";
  CoTaskMemFree(programs);
  const auto exe = Executable();
  const auto flags = GetFileAttributesW(path.c_str());
  if (exe.empty() || flags == INVALID_FILE_ATTRIBUTES ||
      (flags & FILE_ATTRIBUTE_REPARSE_POINT)) return;

  ComPtr<IShellLinkW> link;
  ComPtr<IPersistFile> file;
  wchar_t target[MAX_PATH]{};
  if (FAILED(CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER,
                              IID_PPV_ARGS(&link))) ||
      FAILED(link.As(&file)) || FAILED(file->Load(path.c_str(), STGM_READ)) ||
      link->GetPath(target, MAX_PATH, nullptr, SLGP_RAWPATH) != S_OK ||
      _wcsicmp(target, exe.c_str()) != 0) return;
  wchar_t previous[MAX_PATH]{};
  int index = 0;
  if (SUCCEEDED(link->GetIconLocation(previous, MAX_PATH, &index)) &&
      index == -icon && !_wcsicmp(previous, exe.c_str())) return;
  if (SUCCEEDED(link->SetIconLocation(exe.c_str(), -icon)) &&
      SUCCEEDED(file->Save(path.c_str(), TRUE))) {
    SHChangeNotify(SHCNE_UPDATEITEM, SHCNF_PATHW, path.c_str(), nullptr);
  }
}
