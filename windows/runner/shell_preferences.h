#pragma once

#include <windows.h>
#include <string>

std::string LoginStart(const bool* enabled);
int AccentIcon(const std::string& accent);
bool LaunchInstaller(HWND owner, const std::wstring& path);
void UpdateStartIcon(int icon);
