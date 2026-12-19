#pragma once

#include <windows.h>

#include <functional>
#include <string>

#include "insert_result.h"

bool CopyText(HWND owner, const std::wstring& text);

// Used once on the final draft, only after positive editor verification.
InsertResult PasteText(HWND owner, const std::wstring& text,
                       const std::function<bool()>& still_focused,
                       std::function<void()>& deferred_restore);
