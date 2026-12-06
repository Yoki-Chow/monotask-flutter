import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

/// 「快速入口」全局快捷键（UX-COL-2 / AC-COL-7 / AC-SET-7、8 / UI-SET-11、12）。
///
/// 2026-12-07 三方案实验（证据 `.audit\evidence\_probe_hotkey\` 与
/// `.audit\evidence\_probe_ffi\`）后选自实现 FFI：
/// - `hotkey_manager` 0.2.3：被占用组合的 register 静默成功（Windows 插件不检查
///   RegisterHotKey 返回值），AC-SET-8 的「提示已被占用」无法实现；其余
///   （空闲组合注册、注销干净、post WM_HOTKEY 后三态到前台）都通过。
/// - `hotkey_control`：pub.flutter-io.cn 镜像上不存在，解析失败。
/// - 自实现 FFI RegisterHotKey：占用可检（RegisterHotKey 返回 false）、无新依赖、
///   不依赖平台线程消息循环。选它。
///
/// 实现要点（probe_ffi 第一轮实测踩坑）：NULL 句柄注册的 WM_HOTKEY 投到线程
/// 队列，而 Flutter Windows 引擎在 Dart 线程上跑自己的消息泵（取队消息后
/// DispatchMessage），hwnd 为 NULL 的线程消息会被它取走并丢弃，轮询拿不到。
/// 所以这里注册一个 message-only 窗口（同线程创建），引擎泵 DispatchMessage
/// 会把 WM_HOTKEY 派发进自己的 WndProc（NativeCallable.isolateLocal，与 Dart
/// 同线程），零轮询零延迟。
///
/// 只在 [enable] 之后注册：enable 由 app.main() 调用（生产与 integration test）。
/// 主机 widget 测试直接 pump MonotaskApp、不经 main()，单例保持禁用，OS 注册
/// 不会发生；这些测试通过构造自己的实例注入假件。
class QuickEntryHotkey {
  QuickEntryHotkey();

  /// App 全局单例（main.dart enable 并按 local_meta 落地当前组合）。
  static final QuickEntryHotkey instance = QuickEntryHotkey();

  /// 默认组合 Ctrl+Alt+Space（docs/features/settings.md shortcuts）。
  static const defaultComboEncoded = 'ctrl+alt+space';

  /// local_meta 的键（组合存 local_meta，工作包 05）。
  static const metaKey = 'quickEntryHotkey';

  bool _enabled = false;
  String? _registered;
  bool _registeredIdIsHigh = false;

  /// 是否已由 main() 启用（Windows 上才会真的注册）。
  bool get isEnabled => _enabled;

  /// 当前已注册的组合编码；null = 未注册。
  String? get registered => _registered;

  /// 热键按下（WM_HOTKEY 经引擎消息泵派发进 WndProc）时回调。
  VoidCallback? onTriggered;

  /// main() 开头调用一次：非 Windows 平台不注册。
  void enable() {
    _enabled = Platform.isWindows;
    if (_enabled) _ensureMessageWindow();
  }

  /// 注册组合（编码形如 `ctrl+alt+space`）。幂等；失败（被系统或其他应用占用）
  /// 返回 false 且保持原组合不动（AC-SET-8）。成功后原组合注销（AC-SET-7）。
  bool apply(String encoded) {
    if (!_enabled) return false;
    final combo = HotkeyCombo.tryParse(encoded);
    final native = combo?.toNative();
    if (native == null) return false;
    if (_registered == encoded) return true;
    final newIdIsHigh = !_registeredIdIsHigh;
    if (!_registerHotKey(newIdIsHigh ? _idHigh : _idLow, native.$1, native.$2)) {
      return false;
    }
    // 新组合占住了再注销旧的：失败路径上原组合保持可用。
    _unregisterHotKey(_registeredIdIsHigh ? _idHigh : _idLow);
    _registeredIdIsHigh = newIdIsHigh;
    _registered = encoded;
    return true;
  }

  /// 注销当前组合（录制期间的临时注销由 [suspend] 承担）。
  void remove() {
    if (!_enabled) return;
    if (_registered != null) {
      _unregisterHotKey(_registeredIdIsHigh ? _idHigh : _idLow);
      _registered = null;
    }
  }

  /// 录制期间临时注销并记住当前组合；[resume] 按记住的组合重新注册，
  /// [cancelSuspend] 在改绑成功后丢弃记忆（新组合已由 apply 注册）。
  /// 读虚 getter `registered`，测试假件覆写 apply/registered 后依然自洽。
  void suspend() {
    _suspended = registered;
    remove();
  }

  String? _suspended;

  void cancelSuspend() {
    _suspended = null;
  }

  void resume() {
    final encoded = _suspended;
    _suspended = null;
    if (encoded != null) apply(encoded);
  }

  // ---- Win32：message-only 窗口 + RegisterHotKey ----

  static const int _wmHotkey = 0x0312;

  int get _idLow => 0x05D1; // 任意不与系统冲突的原子
  int get _idHigh => 0x05D2;

  static const String _windowClass = 'MonotaskQuickEntryHotkeyWindow';

  int _hotkeyHwnd = 0;
  bool _nativeReady = false;

  /// WndProc：与 Dart 同线程（引擎消息泵在 Dart 线程上 DispatchMessage），
  /// 用 isolateLocal 直接回调。进程与单例同寿命，保持持有不被 GC。
  static final NativeCallable<IntPtr Function(IntPtr, Uint32, IntPtr, IntPtr)>
      _wndProc = NativeCallable.isolateLocal(_windowProc, exceptionalReturn: 0);

  static int _windowProc(int hwnd, int msg, int wParam, int lParam) {
    if (msg == _wmHotkey) {
      final currentId = instance._registeredIdIsHigh ? instance._idHigh : instance._idLow;
      if (wParam == currentId) {
        final callback = instance.onTriggered;
        if (callback != null) callback();
      }
      return 0;
    }
    return _defWindowProcFn(hwnd, msg, wParam, lParam);
  }

  void _ensureMessageWindow() {
    if (_nativeReady) return;
    _nativeReady = true;
    final classNamePtr = _windowClass.toNativeUtf16();
    final cls = calloc<_WndClass>();
    try {
      final realModule = _getModuleHandleFn(nullptr);
      cls.ref.style = 0;
      cls.ref.wndProc = _wndProc.nativeFunction.address;
      cls.ref.cbClsExtra = 0;
      cls.ref.cbWndExtra = 0;
      cls.ref.hInstance = realModule;
      cls.ref.hIcon = 0;
      cls.ref.hCursor = 0;
      cls.ref.hbrBackground = 0;
      cls.ref.lpszMenuName = 0;
      cls.ref.lpszClassName = classNamePtr.address;
      final atom = _registerClassFn(cls);
      if (atom == 0) {
        // 注册失败：快捷键不可用，App 正常启动（apply 返回 false）。
        return;
      }
      // HWND_MESSAGE（-3）父窗口：message-only，不进 Z 序也不可见。
      _hotkeyHwnd = _createWindowExFn(
        0, classNamePtr, nullptr, 0, 0, 0, 0, 0, _hwndMessage, 0,
        realModule, 0,
      );
    } finally {
      calloc.free(cls);
      calloc.free(classNamePtr);
    }
    // 创建失败不抛：App 正常启动，只是快捷键不可用（apply 返回 false）。
  }

  static const int _hwndMessage = -3;

  bool _registerHotKey(int id, int mods, int vk) {
    if (_hotkeyHwnd == 0) return false;
    return _registerHotKeyFn(_hotkeyHwnd, id, mods, vk) != 0;
  }

  void _unregisterHotKey(int id) {
    if (_hotkeyHwnd == 0) return;
    _unregisterHotKeyFn(_hotkeyHwnd, id);
  }

  /// 测试取证用：向 message-only 窗口 post WM_HOTKEY，与 OS 物理按键共用
  /// 「投递 → 引擎泵 DispatchMessage → WndProc → onTriggered」整条路径，
  /// 只少了物理键盘一段（集成测试驱动不了「App 未聚焦时的物理按键」）。
  @visibleForTesting
  bool debugPostWmHotkey() {
    if (!_enabled || _registered == null || _hotkeyHwnd == 0) return false;
    return _postMessageFn(
          _hotkeyHwnd,
          _wmHotkey,
          _registeredIdIsHigh ? _idHigh : _idLow,
          0,
        ) !=
        0;
  }

  static final _user32 = DynamicLibrary.open('user32.dll');

  static final int Function(int, int, int, int) _defWindowProcFn = _user32
      .lookupFunction<IntPtr Function(IntPtr, Uint32, IntPtr, IntPtr),
          int Function(int, int, int, int)>('DefWindowProcW');
  static final int Function(Pointer<_WndClass>) _registerClassFn = _user32
      .lookupFunction<Uint16 Function(Pointer<_WndClass>),
          int Function(Pointer<_WndClass>)>('RegisterClassW');
  static final int Function(int, Pointer<Utf16>, Pointer<Utf16>, int, int, int,
          int, int, int, int, int, int) _createWindowExFn =
      _user32.lookupFunction<
              IntPtr Function(
                  Uint32,
                  Pointer<Utf16>,
                  Pointer<Utf16>,
                  Uint32,
                  Int32,
                  Int32,
                  Int32,
                  Int32,
                  IntPtr,
                  IntPtr,
                  IntPtr,
                  IntPtr),
              int Function(
                  int,
                  Pointer<Utf16>,
                  Pointer<Utf16>,
                  int,
                  int,
                  int,
                  int,
                  int,
                  int,
                  int,
                  int,
                  int)>('CreateWindowExW');
  static final int Function(int, int, int, int) _registerHotKeyFn = _user32
      .lookupFunction<IntPtr Function(IntPtr, IntPtr, Uint32, Uint32),
          int Function(int, int, int, int)>('RegisterHotKey');
  static final int Function(int, int) _unregisterHotKeyFn = _user32
      .lookupFunction<IntPtr Function(IntPtr, IntPtr), int Function(int, int)>(
          'UnregisterHotKey');
  static final int Function(int, int, int, int) _postMessageFn = _user32
      .lookupFunction<IntPtr Function(IntPtr, Uint32, IntPtr, IntPtr),
          int Function(int, int, int, int)>('PostMessageW');
  static final int Function(Pointer<Utf16>) _getModuleHandleFn =
      DynamicLibrary.open('kernel32.dll').lookupFunction<
              IntPtr Function(Pointer<Utf16>), int Function(Pointer<Utf16>)>(
          'GetModuleHandleW');
}

/// WNDCLASSW（x64 布局：style 0、wndProc 8、cbClsExtra 16、cbWndExtra 20、
/// hInstance 24、hIcon 32、hCursor 40、hbrBackground 48、menuName 56、
/// className 64，总 72）。
final class _WndClass extends Struct {
  @Uint32()
  external int style;
  @Uint32()
  // x64 对齐填充（WNDPROC 指针 8 字节对齐）；仅占位，分析器按未读字段忽略。
  // ignore: unused_field
  external int _pad;
  @IntPtr()
  external int wndProc;
  @Int32()
  external int cbClsExtra;
  @Int32()
  external int cbWndExtra;
  @IntPtr()
  external int hInstance;
  @IntPtr()
  external int hIcon;
  @IntPtr()
  external int hCursor;
  @IntPtr()
  external int hbrBackground;
  @IntPtr()
  external int lpszMenuName;
  @IntPtr()
  external int lpszClassName;
}

/// 组合键模型：修饰键（ctrl / alt / shift / win）至少一个，普通键一个。
/// 编码形如 `ctrl+alt+space`（小写、+ 分隔、修饰键按 ctrl,alt,shift,win 排序）。
class HotkeyCombo {
  const HotkeyCombo(this.modifiers, this.key);

  /// 修饰键集合（小写：ctrl / alt / shift / win）。
  final Set<String> modifiers;

  /// 普通键 token（小写；字母数字单字符，其余见 [_vkByToken]）。
  final String key;

  static const defaultCombo = HotkeyCombo({'ctrl', 'alt'}, 'space');

  /// Windows 可用的修饰键（UI-SET-12）。
  static const supportedModifiers = {'ctrl', 'alt', 'shift', 'win'};

  static HotkeyCombo? tryParse(String encoded) {
    final parts =
        encoded.toLowerCase().split('+').map((p) => p.trim()).toList();
    if (parts.length < 2) return null;
    final mods = parts.sublist(0, parts.length - 1).toSet();
    final key = parts.last;
    if (mods.isEmpty || !mods.every(supportedModifiers.contains)) return null;
    if (key.isEmpty) return null;
    return HotkeyCombo(mods, key);
  }

  /// 按键捕获：[heldModifiers] 是录制中按住的修饰键 logicalKey 集合，[key] 是
  /// 触发捕获的普通键。普通键本身是修饰键时返回 null（等下一个普通键）。
  static HotkeyCombo? fromCapture(
    Set<LogicalKeyboardKey> heldModifiers,
    LogicalKeyboardKey key,
  ) {
    final mods = <String>{};
    for (final held in heldModifiers) {
      final token = _modifierToken(held);
      if (token != null) mods.add(token);
    }
    if (_modifierToken(key) != null) return null;
    final keyToken = _normalizeKey(key);
    if (keyToken == null) return null;
    return HotkeyCombo(mods, keyToken);
  }

  /// 合法组合 = 至少一个修饰键 + 一个可映射到 Windows VK 的普通键（UI-SET-12）。
  bool get isValid => modifiers.isNotEmpty && toNative() != null;

  String encode() {
    final order = ['ctrl', 'alt', 'shift', 'win'];
    final mods = order.where(modifiers.contains).join('+');
    return '$mods+$key';
  }

  /// 设置页按钮文案（UI-SET-11：默认「Ctrl + Alt + Space」）。
  String label() {
    const display = {'ctrl': 'Ctrl', 'alt': 'Alt', 'shift': 'Shift', 'win': 'Win'};
    final parts = [
      for (final m in ['ctrl', 'alt', 'shift', 'win'])
        if (modifiers.contains(m)) display[m]!,
      keyDisplay,
    ];
    return parts.join(' + ');
  }

  /// 普通键显示：可读名或字符本身。
  String get keyDisplay {
    const named = {
      'space': 'Space', 'enter': 'Enter', 'tab': 'Tab', 'esc': 'Esc',
      'backspace': 'Backspace', 'delete': 'Delete', 'insert': 'Insert',
      'home': 'Home', 'end': 'End', 'pgup': 'PgUp', 'pgdn': 'PgDn',
      'left': '←', 'up': '↑', 'right': '→', 'down': '↓',
    };
    if (named.containsKey(key)) return named[key]!;
    return key.toUpperCase();
  }

  /// (fsModifiers, vk)；普通键不可映射（键盘上没有对应 Windows VK）时返回 null。
  (int, int)? toNative() {
    if (key.length == 1) {
      final c = key;
      final code = c.codeUnitAt(0);
      if (code >= 'a'.codeUnitAt(0) && code <= 'z'.codeUnitAt(0)) {
        return (_mods(), code - 32); // VK 0x41-0x5A 与大写 ASCII 相同
      }
      if (code >= '0'.codeUnitAt(0) && code <= '9'.codeUnitAt(0)) {
        return (_mods(), code);
      }
      final punctuation = _vkByToken[c];
      if (punctuation != null) return (_mods(), punctuation);
      return null;
    }
    final vk = _vkByToken[key];
    if (vk == null) return null;
    return (_mods(), vk);
  }

  int _mods() {
    var m = 0;
    if (modifiers.contains('ctrl')) m |= _kModControl;
    if (modifiers.contains('alt')) m |= _kModAlt;
    if (modifiers.contains('shift')) m |= _kModShift;
    if (modifiers.contains('win')) m |= _kModWin;
    return m;
  }

  static const int _kModAlt = 0x0001;
  static const int _kModControl = 0x0002;
  static const int _kModShift = 0x0004;
  static const int _kModWin = 0x0008;

  /// 该键是否是修饰键（录制中按住不算捕获，松开普通键才算）。
  static bool isModifier(LogicalKeyboardKey key) =>
      _modifierToken(key) != null;

  static String? _modifierToken(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.controlLeft ||
        key == LogicalKeyboardKey.controlRight) {
      return 'ctrl';
    }
    if (key == LogicalKeyboardKey.altLeft ||
        key == LogicalKeyboardKey.altRight) {
      return 'alt';
    }
    if (key == LogicalKeyboardKey.shiftLeft ||
        key == LogicalKeyboardKey.shiftRight) {
      return 'shift';
    }
    if (key == LogicalKeyboardKey.metaLeft ||
        key == LogicalKeyboardKey.metaRight) {
      return 'win';
    }
    return null;
  }

  /// LogicalKeyboardKey → 组合键 token；null = 本 App 不支持绑定的键。
  /// LogicalKeyboardKey 重写了 ==，不能当 const map 的键，这里用 switch。
  static String? _normalizeKey(LogicalKeyboardKey key) {
    final label = key.keyLabel;
    if (label.length == 1) {
      final c = label.toLowerCase();
      // 带控制字符 label 的常用键（space 的 label 是单个空格）。
      if (c == ' ') return 'space';
      if (c == '\n' || c == '\r') return 'enter';
      if (c == '\t') return 'tab';
      if ((c.codeUnitAt(0) >= 'a'.codeUnitAt(0) &&
              c.codeUnitAt(0) <= 'z'.codeUnitAt(0)) ||
          (c.codeUnitAt(0) >= '0'.codeUnitAt(0) &&
              c.codeUnitAt(0) <= '9'.codeUnitAt(0))) {
        return c;
      }
      if (_vkByToken.containsKey(c)) return c;
      return null;
    }
    switch (key) {
      case LogicalKeyboardKey.space:
        return 'space';
      case LogicalKeyboardKey.enter:
        return 'enter';
      case LogicalKeyboardKey.tab:
        return 'tab';
      case LogicalKeyboardKey.backspace:
        return 'backspace';
      case LogicalKeyboardKey.delete:
        return 'delete';
      case LogicalKeyboardKey.insert:
        return 'insert';
      case LogicalKeyboardKey.home:
        return 'home';
      case LogicalKeyboardKey.end:
        return 'end';
      case LogicalKeyboardKey.pageUp:
        return 'pgup';
      case LogicalKeyboardKey.pageDown:
        return 'pgdn';
      case LogicalKeyboardKey.arrowLeft:
        return 'left';
      case LogicalKeyboardKey.arrowUp:
        return 'up';
      case LogicalKeyboardKey.arrowRight:
        return 'right';
      case LogicalKeyboardKey.arrowDown:
        return 'down';
      case LogicalKeyboardKey.f1:
        return 'f1';
      case LogicalKeyboardKey.f2:
        return 'f2';
      case LogicalKeyboardKey.f3:
        return 'f3';
      case LogicalKeyboardKey.f4:
        return 'f4';
      case LogicalKeyboardKey.f5:
        return 'f5';
      case LogicalKeyboardKey.f6:
        return 'f6';
      case LogicalKeyboardKey.f7:
        return 'f7';
      case LogicalKeyboardKey.f8:
        return 'f8';
      case LogicalKeyboardKey.f9:
        return 'f9';
      case LogicalKeyboardKey.f10:
        return 'f10';
      case LogicalKeyboardKey.f11:
        return 'f11';
      case LogicalKeyboardKey.f12:
        return 'f12';
      default:
        return null;
    }
  }

  /// token → Windows VK（标点的 VK 是 OEM 值，与 ASCII 不同）。
  static const _vkByToken = <String, int>{
    '`': 0xC0, '-': 0xBD, '=': 0xBB, '[': 0xDB, ']': 0xDD, '\\': 0xDC,
    ';': 0xBA, "'": 0xDE, ',': 0xBC, '.': 0xBE, '/': 0xBF,
    'space': 0x20, 'enter': 0x0D, 'tab': 0x09, 'esc': 0x1B,
    'backspace': 0x08, 'delete': 0x2E, 'insert': 0x2D,
    'home': 0x24, 'end': 0x23, 'pgup': 0x21, 'pgdn': 0x22,
    'left': 0x25, 'up': 0x26, 'right': 0x27, 'down': 0x28,
    'f1': 0x70, 'f2': 0x71, 'f3': 0x72, 'f4': 0x73, 'f5': 0x74,
    'f6': 0x75, 'f7': 0x76, 'f8': 0x77, 'f9': 0x78, 'f10': 0x79,
    'f11': 0x7A, 'f12': 0x7B,
  };
}

/// 全局热键按下后把窗口带到前台（AC-COL-7：未聚焦 / 最小化 / 被遮挡都成立）。
/// AppShell 与探针共用这一份实现。按热键时 Windows 把前台激活权授予注册
/// 热键的进程（RegisterHotKey 文档语义），所以 SetForegroundWindow 不被拒。
Future<void> bringWindowToFront() async {
  if (!Platform.isWindows) return;
  if (await windowManager.isMinimized()) await windowManager.restore();
  await windowManager.show();
  await windowManager.focus();
}
