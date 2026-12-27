#pragma once

#include <gtk/gtk.h>

#include <functional>

#include "insert_result.h"

// Snapshot supported clipboard formats before pasting. Restore only while GTK
// still owns the same selection, never over a subsequent user copy.
InsertResult WithClipboard(unsigned long receiver, const char* text,
                           const std::function<bool()>& valid,
                           const std::function<InsertResult()>& paste);
bool UsesX11Clipboard();
bool X11PastePending();
bool StillOwnsClipboard();
unsigned long X11Focus();
InsertResult PasteToX11Window(unsigned long window);
