import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/platform/quick_entry_hotkey.dart';
import 'package:monotask/ui/settings/settings_page.dart';
import 'package:monotask/ui/theme.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// 快捷键分类取证（UI-SET-11 / UI-SET-12 / UX-SET-10 的主机面）：
/// 录制、保存并生效、Esc 取消、不含修饰键提示、被占用 toast、恢复默认，
/// 加 HotkeyCombo 组合模型的纯逻辑单测。真实 OS 注册不在这里发生
/// （QuickEntryHotkey 单例只在 main() 里 enable），热键服务用假件注入。
void main() {
  late AppDatabase db;
  late _FakeHotkey hotkey;
  late ValueNotifier<ThemeMode> themeMode;

  setUp(() {
    db = AppDatabase.memory();
    hotkey = _FakeHotkey();
    themeMode = ValueNotifier(ThemeMode.light);
  });

  tearDown(() async {
    db.close().catchError((_) {}).ignore();
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
  }

  Future<void> pumpSettings(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ValueListenableBuilder(
        valueListenable: themeMode,
        builder: (context, mode, _) => ShadApp(
          theme: appThemeLight,
          darkTheme: appThemeDark,
          themeMode: mode,
          home: SettingsPage(
            db: db,
            themeMode: themeMode,
            hotkey: hotkey,
          ),
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.byKey(const Key('settings-category-shortcuts')));
    await settle(tester);
  }

  /// 录制态按键：按住修饰键再按普通键（UI-SET-11 录制语义）。
  Future<void> recordCombo(
    WidgetTester tester,
    List<LogicalKeyboardKey> modifiers,
    LogicalKeyboardKey key,
  ) async {
    for (final m in modifiers) {
      await tester.sendKeyDownEvent(m);
    }
    await tester.sendKeyEvent(key);
    for (final m in modifiers.reversed) {
      await tester.sendKeyUpEvent(m);
    }
    await settle(tester);
  }

  group('HotkeyCombo 组合模型', () {
    test('解析 / 编码 / 按钮文案 / VK 映射', () {
      final combo = HotkeyCombo.tryParse('ctrl+alt+space')!;
      expect(combo.label(), 'Ctrl + Alt + Space');
      expect(combo.encode(), 'ctrl+alt+space');
      expect(combo.toNative(), (3, 0x20)); // MOD_CONTROL|MOD_ALT, VK_SPACE
      expect(HotkeyCombo.tryParse('alt+ctrl+a')!.encode(), 'ctrl+alt+a',
          reason: '编码按 ctrl,alt,shift,win 排序');
      expect(HotkeyCombo.tryParse('win+f5')!.toNative(), (8, 0x74));
      expect(HotkeyCombo.tryParse('shift+`')!.toNative(), (4, 0xC0),
          reason: '标点键映射到 OEM VK');
    });

    test('非法组合：无修饰键、修饰键拼错、不可映射键', () {
      expect(HotkeyCombo.tryParse('ctrl'), isNull, reason: '只有修饰键没有普通键');
      expect(HotkeyCombo.tryParse('a+b'), isNull, reason: 'a 不是合法修饰键');
      expect(HotkeyCombo.tryParse('ctrl+foo')!.isValid, isFalse, reason: '不可映射键');
      final combo = HotkeyCombo(const {}, 'a');
      expect(combo.isValid, isFalse, reason: 'UI-SET-12：组合不含修饰键不合法');
    });

    test('按键捕获：修饰键按住加普通键；纯修饰键不触发捕获', () {
      final combo = HotkeyCombo.fromCapture(
        {LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.altLeft},
        LogicalKeyboardKey.space,
      )!;
      expect(combo.encode(), 'ctrl+alt+space');
      expect(
        HotkeyCombo.fromCapture(const {}, LogicalKeyboardKey.keyA)!.isValid,
        isFalse,
        reason: 'UI-SET-12：不含修饰键不保存',
      );
      expect(
        HotkeyCombo.fromCapture(const {}, LogicalKeyboardKey.controlLeft),
        isNull,
        reason: '按下的还是修饰键时不算捕获',
      );
    });
  });

  testWidgets('UI-SET-11：快捷键分类「快速入口」行：标签、说明、默认组合按钮；已是默认时不渲染恢复默认', (tester) async {
    await pumpSettings(tester);
    expect(
      find.descendant(
        of: find.byKey(const Key('settings-row-quickEntryHotkey')),
        matching: find.text('快速入口'),
      ),
      findsOneWidget,
    );
    expect(find.text('在任何应用中按下即可打开收集'), findsOneWidget);
    expect(find.text('Ctrl + Alt + Space'), findsOneWidget,
        reason: 'UI-SET-11 按钮显示当前组合（默认）');
    expect(find.byKey(const Key('hotkeyReset')), findsNothing,
        reason: '当前已是默认组合时不渲染「恢复默认」');
  });

  testWidgets('UI-SET-11 + UX-SET-10：点按键进入录制态，按出 Ctrl+Shift+J 立即保存并生效，出现恢复默认', (tester) async {
    await pumpSettings(tester);

    await tester.tap(find.byKey(const Key('hotkeyRecord')));
    await settle(tester);
    expect(find.text('按下新的组合键…'), findsOneWidget, reason: 'UI-SET-11 录制态文案');

    await recordCombo(
      tester,
      [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.shiftLeft],
      LogicalKeyboardKey.keyJ,
    );

    expect(find.text('Ctrl + Shift + J'), findsOneWidget, reason: '按钮显示新组合');
    expect(hotkey.appliedLog, contains('ctrl+shift+j'), reason: '改绑立即生效（注册新组合）');
    expect(await db.metaGet(QuickEntryHotkey.metaKey), 'ctrl+shift+j',
        reason: '组合存 local_meta');
    expect(find.byKey(const Key('hotkeyReset')), findsOneWidget,
        reason: '不再是默认组合后渲染「恢复默认」');
  });

  testWidgets('UI-SET-11：Esc 退出录制并保持原组合，未保存', (tester) async {
    await pumpSettings(tester);

    await tester.tap(find.byKey(const Key('hotkeyRecord')));
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);

    expect(find.text('Ctrl + Alt + Space'), findsOneWidget, reason: '保持原组合');
    expect(find.byKey(const Key('hotkeyReset')), findsNothing);
    expect(hotkey.appliedLog, isEmpty, reason: 'Esc 取消不触发保存');
    expect(await db.metaGet(QuickEntryHotkey.metaKey), isNull);
  });

  testWidgets('UI-SET-12：不含修饰键的组合不保存，按钮下方出 caption 提示', (tester) async {
    await pumpSettings(tester);

    await tester.tap(find.byKey(const Key('hotkeyRecord')));
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await settle(tester);

    expect(find.text('需要至少一个修饰键加一个普通键'), findsOneWidget);
    expect(hotkey.appliedLog, isEmpty, reason: '不保存（不调用注册）');
    expect(await db.metaGet(QuickEntryHotkey.metaKey), isNull);
    expect(find.text('按下新的组合键…'), findsOneWidget, reason: '仍在录制态，可继续按');
  });

  testWidgets('UI-SET-12 + AC-SET-8：被占用的组合不保存，toast 提示，原组合保持可用', (tester) async {
    hotkey.registeredCombo = 'ctrl+alt+space'; // 模拟启动时已注册的默认组合
    hotkey.occupied.add('ctrl+shift+k'); // 模拟该组合被其他应用占用
    await pumpSettings(tester);

    await tester.tap(find.byKey(const Key('hotkeyRecord')));
    await settle(tester);
    await recordCombo(
      tester,
      [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.shiftLeft],
      LogicalKeyboardKey.keyK,
    );

    expect(find.text('快捷键设置失败'), findsOneWidget);
    expect(find.text('该组合已被占用，请换一个组合'), findsOneWidget);
    expect(await db.metaGet(QuickEntryHotkey.metaKey), isNull, reason: '不保存');
    expect(hotkey.registeredCombo, 'ctrl+alt+space', reason: '原组合保持可用');
    expect(find.text('Ctrl + Alt + Space'), findsOneWidget, reason: '按钮仍是原组合');
  });

  testWidgets('UI-SET-11：恢复默认把组合写回默认并生效，按钮随之消失', (tester) async {
    await db.metaSet(QuickEntryHotkey.metaKey, 'ctrl+shift+j');
    hotkey.registeredCombo = 'ctrl+shift+j';
    await pumpSettings(tester);

    expect(find.byKey(const Key('hotkeyReset')), findsOneWidget);
    await tester.tap(find.byKey(const Key('hotkeyReset')));
    await settle(tester);

    expect(hotkey.appliedLog, contains('ctrl+alt+space'), reason: '恢复默认立即生效');
    expect(await db.metaGet(QuickEntryHotkey.metaKey), 'ctrl+alt+space');
    expect(find.text('Ctrl + Alt + Space'), findsOneWidget);
    expect(find.byKey(const Key('hotkeyReset')), findsNothing,
        reason: '回到默认后「恢复默认」不再渲染');
  });
}

/// 热键服务假件：记录 apply 调用与当前注册；[occupied] 里的组合模拟被
/// 系统或其他应用占用（apply 拒绝），其余组合正常注册。
class _FakeHotkey extends QuickEntryHotkey {
  String? registeredCombo;
  final Set<String> occupied = <String>{};
  final List<String> appliedLog = <String>[];

  @override
  String? get registered => registeredCombo;

  @override
  bool apply(String encoded) {
    appliedLog.add(encoded);
    if (occupied.contains(encoded)) return false;
    registeredCombo = encoded;
    return true;
  }

  @override
  void remove() {
    registeredCombo = null;
  }
}
