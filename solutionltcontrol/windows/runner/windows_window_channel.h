#ifndef RUNNER_WINDOWS_WINDOW_CHANNEL_H_
#define RUNNER_WINDOWS_WINDOW_CHANNEL_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

void RegisterWindowsWindowChannel(flutter::BinaryMessenger* messenger,
                                  HWND window);

#endif  // RUNNER_WINDOWS_WINDOW_CHANNEL_H_
