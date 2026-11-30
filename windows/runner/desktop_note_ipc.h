#ifndef RUNNER_DESKTOP_NOTE_IPC_H_
#define RUNNER_DESKTOP_NOTE_IPC_H_

#include <windows.h>

#include <cstdint>
#include <string>

// Fixed POD structs and WM_COPYDATA message IDs exchanged between the main
// `plantree.exe` process and its isolated `--desktop-note` child process.
// Running each FlutterEngine in its own OS process completely isolates
// libANGLE / D3D11 contexts and eliminates cross-engine raster thread races.

inline constexpr ULONG_PTR kCopyDataOpenNote = 0x50540001;
inline constexpr ULONG_PTR kCopyDataHideNote = 0x50540002;
inline constexpr ULONG_PTR kCopyDataUpdateStyle = 0x50540003;
inline constexpr ULONG_PTR kCopyDataPushSnapshot = 0x50540004;
inline constexpr ULONG_PTR kCopyDataQuitNote = 0x50540005;
inline constexpr ULONG_PTR kCopyDataResizeNote = 0x50540006;

inline constexpr ULONG_PTR kCopyDataNoteReady = 0x50540101;
inline constexpr ULONG_PTR kCopyDataNoteAction = 0x50540102;
inline constexpr ULONG_PTR kCopyDataNoteBounds = 0x50540103;

#pragma pack(push, 4)
struct DesktopNoteConfig {
  int32_t x = 0;
  int32_t y = 0;
  int32_t width_dp = 320;
  int32_t height_dp = 440;
  int32_t opacity_percent = 100;
  uint8_t has_position = 0;
  uint8_t always_on_top = 0;
  uint8_t locked = 0;
  uint8_t activate_on_open = 1;
};

struct DesktopNoteStyle {
  int32_t opacity_percent = 100;
  uint8_t always_on_top = 0;
  uint8_t locked = 0;
  uint16_t reserved = 0;
};

struct DesktopNoteBoundsMsg {
  int32_t x = 0;
  int32_t y = 0;
  int32_t width_dp = 320;
  int32_t height_dp = 440;
};

struct DesktopNoteResizeMsg {
  int32_t width_dp = 320;
  uint8_t anchor_nearest_edge = 1;
  uint8_t reserved[3] = {};
};
#pragma pack(pop)

inline bool SendCopyDataTimeout(HWND target,
                                HWND sender,
                                ULONG_PTR code,
                                const void* data,
                                DWORD size_bytes,
                                UINT timeout_ms = 500) {
  if (target == nullptr || !::IsWindow(target)) {
    return false;
  }
  COPYDATASTRUCT cds = {};
  cds.dwData = code;
  cds.cbData = size_bytes;
  cds.lpData = const_cast<void*>(data);
  DWORD_PTR result = 0;
  return ::SendMessageTimeoutW(target, WM_COPYDATA,
                               reinterpret_cast<WPARAM>(sender),
                               reinterpret_cast<LPARAM>(&cds),
                               SMTO_ABORTIFHUNG | SMTO_NORMAL, timeout_ms,
                               &result) != 0;
}

inline bool SendCopyDataString(HWND target,
                               HWND sender,
                               ULONG_PTR code,
                               const std::string& utf8,
                               UINT timeout_ms = 500) {
  return SendCopyDataTimeout(target, sender, code, utf8.data(),
                             static_cast<DWORD>(utf8.size()), timeout_ms);
}

#endif  // RUNNER_DESKTOP_NOTE_IPC_H_
