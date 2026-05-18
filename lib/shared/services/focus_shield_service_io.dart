import 'dart:async';
import 'dart:ffi';
import 'dart:io' show Platform, Process;

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/user_stats.dart';

class FocusShieldService {
  FocusShieldService._();

  static final FocusShieldService instance = FocusShieldService._();

  static const MethodChannel _channel = MethodChannel('disciplo/focus_shield');

  bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get _isWindows => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  // ----------------------------
  // Windows: soft focus guard
  // ----------------------------

  DistractionControlSettings _lastSettings = DistractionControlSettings.defaults;
  bool _focusActive = false;
  Timer? _windowsPollTimer;
  int _lastNudgeAtMs = 0;
  String? _lastNudgedExe;
  int? _cachedSelfHwnd;

  void _refreshWindowsWatcher() {
    if (!_isWindows || !Platform.isWindows) return;

    final s = _lastSettings;
    final shouldRun = s.enabled && _focusActive && s.blockAppsDuringFocus;
    // Safety: if no allow-list is configured, do not start redirecting.
    final hasAllowList = s.allowedAppPackages.any((e) => e.trim().isNotEmpty);

    if (!shouldRun || !hasAllowList) {
      _windowsPollTimer?.cancel();
      _windowsPollTimer = null;
      return;
    }

    _windowsPollTimer ??= Timer.periodic(const Duration(milliseconds: 700), (_) {
      try {
        _windowsTick();
      } catch (_) {
        // Best-effort; never crash the app.
      }
    });
  }

  void _windowsTick() {
    if (!_isWindows || !Platform.isWindows) return;
    final s = _lastSettings;
    if (!s.enabled || !_focusActive || !s.blockAppsDuringFocus) return;

    final hwnd = _winGetForegroundWindow();
    if (hwnd == 0) return;

    final fgPid = _winGetWindowProcessId(hwnd);
    if (fgPid == 0) return;

    final selfPid = _winGetCurrentProcessId();
    if (fgPid == selfPid) return;

    final fgPath = _winQueryFullProcessImagePath(fgPid);
    if (fgPath == null || fgPath.isEmpty) return;

    final fgExe = _basename(fgPath).toLowerCase();
    if (_windowsAlwaysAllowedExeNames.contains(fgExe)) return;

    final allowed = _normalizeAllowList(s.allowedAppPackages);
    if (allowed.contains(fgExe) || allowed.contains(_stripExe(fgExe))) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    if (_lastNudgedExe == fgExe && (now - _lastNudgeAtMs) < 1500) return;
    _lastNudgedExe = fgExe;
    _lastNudgeAtMs = now;

    _bringSelfToFront();
  }

  static String _basename(String p) {
    final i = p.lastIndexOf('\\');
    if (i < 0) return p;
    return p.substring(i + 1);
  }

  static String _stripExe(String exe) {
    return exe.toLowerCase().endsWith('.exe') ? exe.substring(0, exe.length - 4) : exe;
  }

  static Set<String> _normalizeAllowList(List<String> ids) {
    return ids
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toSet();
  }

  static const Set<String> _windowsAlwaysAllowedExeNames = {
    'explorer.exe',
    'searchhost.exe',
    'startmenuexperiencehost.exe',
    'shellexperiencehost.exe',
    'applicationframehost.exe',
    'systemsettings.exe',
    'taskmgr.exe',
  };

  void _bringSelfToFront() {
    if (!_isWindows || !Platform.isWindows) return;

    _cachedSelfHwnd ??= _winFindFirstTopLevelWindowForPid(_winGetCurrentProcessId());
    final hwnd = _cachedSelfHwnd ?? 0;
    if (hwnd == 0) return;

    _winShowWindow(hwnd, 9 /* SW_RESTORE */);
    _winSetForegroundWindow(hwnd);
  }

  // ----------------------------
  // Public API
  // ----------------------------

  Future<void> applyConfig(DistractionControlSettings settings) async {
    _lastSettings = settings;
    if (_isAndroid) {
      try {
        await _channel.invokeMethod<void>('applyConfig', {
          'enabled': settings.enabled,
          'blockNotificationsDuringFocus': settings.blockNotificationsDuringFocus,
          'blockedNotificationPackages': settings.blockedNotificationPackages,
          'blockAppsDuringFocus': settings.blockAppsDuringFocus,
          'allowedAppPackages': settings.allowedAppPackages,
        });
      } catch (_) {
        // Best-effort; missing plugin in tests/unsupported platforms should not crash.
      }
    }

    if (_isWindows) {
      _refreshWindowsWatcher();
    }
  }

  Future<void> setFocusActive(bool active) async {
    _focusActive = active;

    if (_isAndroid) {
      try {
        await _channel.invokeMethod<void>('setFocusActive', {
          'active': active,
        });
      } catch (_) {
        // Best-effort.
      }
    }

    if (_isWindows) {
      _refreshWindowsWatcher();
    }
  }

  Future<void> openNotificationListenerSettings() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openNotificationListenerSettings');
    } catch (_) {
      // Best-effort.
    }
  }

  Future<void> openAccessibilitySettings() async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openAccessibilitySettings');
    } catch (_) {
      // Best-effort.
    }
  }

  Future<void> openWindowsNotificationsSettings() async {
    if (!_isWindows || !Platform.isWindows) return;
    await _openWindowsUri('ms-settings:notifications');
  }

  Future<void> openWindowsDoNotDisturbSettings() async {
    if (!_isWindows || !Platform.isWindows) return;
    // Quiet moments / Do Not Disturb / Focus Assist settings.
    await _openWindowsUri('ms-settings:quietmoments');
  }

  static Future<void> _openWindowsUri(String uri) async {
    try {
      // `start` is a cmd built-in; the empty title argument avoids treating the URI as a window title.
      await Process.start('cmd', ['/c', 'start', '', uri], runInShell: false);
    } catch (_) {
      // Best-effort.
    }
  }
}

// ---------------------------------------------------------------------------
// Minimal Windows API bindings (lazy-open; safe to import on non-Windows).
// ---------------------------------------------------------------------------

class _Win32Bindings {
  _Win32Bindings()
      : user32 = DynamicLibrary.open('user32.dll'),
        kernel32 = DynamicLibrary.open('kernel32.dll') {
    getForegroundWindow = user32.lookupFunction<_GetForegroundWindowNative, _GetForegroundWindowDart>('GetForegroundWindow');
    getWindowThreadProcessId = user32.lookupFunction<_GetWindowThreadProcessIdNative, _GetWindowThreadProcessIdDart>(
      'GetWindowThreadProcessId',
    );
    showWindow = user32.lookupFunction<_ShowWindowNative, _ShowWindowDart>('ShowWindow');
    setForegroundWindow = user32.lookupFunction<_SetForegroundWindowNative, _SetForegroundWindowDart>('SetForegroundWindow');
    isWindowVisible = user32.lookupFunction<_IsWindowVisibleNative, _IsWindowVisibleDart>('IsWindowVisible');
    enumWindows = user32.lookupFunction<_EnumWindowsNative, _EnumWindowsDart>('EnumWindows');

    getCurrentProcessId = kernel32.lookupFunction<_GetCurrentProcessIdNative, _GetCurrentProcessIdDart>('GetCurrentProcessId');
    openProcess = kernel32.lookupFunction<_OpenProcessNative, _OpenProcessDart>('OpenProcess');
    closeHandle = kernel32.lookupFunction<_CloseHandleNative, _CloseHandleDart>('CloseHandle');
    queryFullProcessImageNameW = kernel32.lookupFunction<_QueryFullProcessImageNameWNative, _QueryFullProcessImageNameWDart>(
      'QueryFullProcessImageNameW',
    );
  }

  final DynamicLibrary user32;
  final DynamicLibrary kernel32;

  late final _GetForegroundWindowDart getForegroundWindow;
  late final _GetWindowThreadProcessIdDart getWindowThreadProcessId;
  late final _ShowWindowDart showWindow;
  late final _SetForegroundWindowDart setForegroundWindow;
  late final _IsWindowVisibleDart isWindowVisible;
  late final _EnumWindowsDart enumWindows;

  late final _GetCurrentProcessIdDart getCurrentProcessId;
  late final _OpenProcessDart openProcess;
  late final _CloseHandleDart closeHandle;
  late final _QueryFullProcessImageNameWDart queryFullProcessImageNameW;
}

_Win32Bindings? _win32;

_Win32Bindings? _getWin32() {
  if (!Platform.isWindows) return null;
  try {
    return _win32 ??= _Win32Bindings();
  } catch (_) {
    return null;
  }
}

typedef _GetForegroundWindowNative = IntPtr Function();
typedef _GetForegroundWindowDart = int Function();

typedef _GetWindowThreadProcessIdNative = Uint32 Function(IntPtr hWnd, Pointer<Uint32> lpdwProcessId);
typedef _GetWindowThreadProcessIdDart = int Function(int hWnd, Pointer<Uint32> lpdwProcessId);

typedef _GetCurrentProcessIdNative = Uint32 Function();
typedef _GetCurrentProcessIdDart = int Function();

typedef _OpenProcessNative = IntPtr Function(Uint32 dwDesiredAccess, Int32 bInheritHandle, Uint32 dwProcessId);
typedef _OpenProcessDart = int Function(int dwDesiredAccess, int bInheritHandle, int dwProcessId);

typedef _CloseHandleNative = Int32 Function(IntPtr hObject);
typedef _CloseHandleDart = int Function(int hObject);

typedef _QueryFullProcessImageNameWNative = Int32 Function(
  IntPtr hProcess,
  Uint32 dwFlags,
  Pointer<Utf16> lpExeName,
  Pointer<Uint32> lpdwSize,
);
typedef _QueryFullProcessImageNameWDart = int Function(
  int hProcess,
  int dwFlags,
  Pointer<Utf16> lpExeName,
  Pointer<Uint32> lpdwSize,
);

typedef _ShowWindowNative = Int32 Function(IntPtr hWnd, Int32 nCmdShow);
typedef _ShowWindowDart = int Function(int hWnd, int nCmdShow);

typedef _SetForegroundWindowNative = Int32 Function(IntPtr hWnd);
typedef _SetForegroundWindowDart = int Function(int hWnd);

typedef _IsWindowVisibleNative = Int32 Function(IntPtr hWnd);
typedef _IsWindowVisibleDart = int Function(int hWnd);

typedef _EnumWindowsProcNative = Int32 Function(IntPtr hWnd, IntPtr lParam);
typedef _EnumWindowsNative = Int32 Function(Pointer<NativeFunction<_EnumWindowsProcNative>> lpEnumFunc, IntPtr lParam);
typedef _EnumWindowsDart = int Function(Pointer<NativeFunction<_EnumWindowsProcNative>> lpEnumFunc, int lParam);

int _winGetForegroundWindow() {
  if (!Platform.isWindows) return 0;
  final w = _getWin32();
  if (w == null) return 0;
  return w.getForegroundWindow();
}

int _winGetWindowProcessId(int hWnd) {
  if (!Platform.isWindows) return 0;
  final w = _getWin32();
  if (w == null) return 0;
  final pid = calloc<Uint32>();
  try {
    w.getWindowThreadProcessId(hWnd, pid);
    return pid.value;
  } catch (_) {
    return 0;
  } finally {
    calloc.free(pid);
  }
}

int _winGetCurrentProcessId() {
  if (!Platform.isWindows) return 0;
  final w = _getWin32();
  if (w == null) return 0;
  return w.getCurrentProcessId();
}

String? _winQueryFullProcessImagePath(int pid) {
  if (!Platform.isWindows) return null;
  final w = _getWin32();
  if (w == null) return null;

  const processQueryLimitedInformation = 0x1000;
  final hProcess = w.openProcess(processQueryLimitedInformation, 0, pid);
  if (hProcess == 0) return null;

  final size = calloc<Uint32>();
  final buffer = calloc<Uint16>(1024).cast<Utf16>();

  try {
    size.value = 1024;
    final ok = w.queryFullProcessImageNameW(hProcess, 0, buffer, size);
    if (ok == 0) return null;
    return buffer.toDartString(length: size.value);
  } catch (_) {
    return null;
  } finally {
    calloc.free(buffer);
    calloc.free(size);
    w.closeHandle(hProcess);
  }
}

void _winShowWindow(int hWnd, int cmd) {
  if (!Platform.isWindows) return;
  final w = _getWin32();
  if (w == null) return;
  try {
    w.showWindow(hWnd, cmd);
  } catch (_) {}
}

void _winSetForegroundWindow(int hWnd) {
  if (!Platform.isWindows) return;
  final w = _getWin32();
  if (w == null) return;
  try {
    w.setForegroundWindow(hWnd);
  } catch (_) {}
}

final class _EnumWindowData extends Struct {
  @Uint32()
  external int targetPid;

  @IntPtr()
  external int hwnd;
}

int _enumWindowsCallback(int hWnd, int lParam) {
  final data = Pointer<_EnumWindowData>.fromAddress(lParam);
  try {
    final w = _getWin32();
    if (w == null) return 0;
    if (w.isWindowVisible(hWnd) == 0) return 1;
    final pid = _winGetWindowProcessId(hWnd);
    if (pid == data.ref.targetPid) {
      data.ref.hwnd = hWnd;
      return 0;
    }
  } catch (_) {
    // ignore
  }
  return 1;
}

int _winFindFirstTopLevelWindowForPid(int pid) {
  if (!Platform.isWindows) return 0;
  final w = _getWin32();
  if (w == null) return 0;
  final data = calloc<_EnumWindowData>();
  data.ref.targetPid = pid;
  data.ref.hwnd = 0;

  final cb = Pointer.fromFunction<_EnumWindowsProcNative>(_enumWindowsCallback, 1);
  try {
    w.enumWindows(cb, data.address);
    return data.ref.hwnd;
  } catch (_) {
    return 0;
  } finally {
    calloc.free(data);
  }
}
