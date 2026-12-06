// Windows 桌面端收集页取证（verify-monotask-windows 的主驱动面）。
// 驱动真实 main() 起的完整 App：真实窗口、真实文件库（--db= 隔离库）、真实空库种子。
// 判据来源：docs/features/collect.md（AC-COL-n）、docs/ux/collect.md（UX-COL-n）。
// 一个文件 = 一组有序测试：每个 testWidgets 开头 launchApp 重新挂载界面（框架在测试之间
// 重置 widget 树），隔离库保留，库里的状态跨测试延续，所以测试顺序即用户旅程顺序。
// 运行：.trae\skills\verify-monotask-windows\scripts\verify.ps1 drive -Module collect
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'harness.dart';

void main() {
  windowsBinding();

  // 面板可能停在收起态（收起状态持久化在库里），需要输入前先保证展开。
  Future<void> ensurePanelOpen(WidgetTester tester) async {
    if (find.byKey(const Key('capturePanelCollapsed')).evaluate().isNotEmpty) {
      await tapAndWait(tester, find.byKey(const Key('expandCapture')));
    }
    expect(find.byKey(const Key('titleField')), findsOneWidget);
  }

  testWidgets('启动 + UX-COL-1：全新库落在收集页，种子三条在收件箱，「开始判断 3」可用', (
    tester,
  ) async {
    await launchApp(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget);
    expect(find.byKey(const Key('capturePanel')), findsOneWidget);
    for (final title in ['给妈妈挑生日礼物', '整理旧照片硬盘', '研究家庭保险方案']) {
      expect(inList('inboxList', title), findsOneWidget, reason: '种子条目：$title');
    }
    expect(
      find.descendant(
        of: find.byKey(const Key('openJudge')),
        matching: find.text('开始判断 3'),
      ),
      findsOneWidget,
    );
    await shot(tester, 'collect-01-seeded');
  });

  testWidgets('AC-COL-1 + AC-COL-5：提交标题+描述后收件箱新增、字段完整、面板收起', (
    tester,
  ) async {
    await launchApp(tester);
    await ensurePanelOpen(tester);
    await tester.enterText(find.byKey(const Key('titleField')), '买牛奶');
    await tester.enterText(find.byKey(const Key('noteField')), '下班顺路');
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('submitCapture')));

    expect(inList('inboxList', '买牛奶'), findsOneWidget, reason: 'AC-COL-1 收件箱新增');
    expect(inList('inboxList', '下班顺路'), findsOneWidget, reason: 'AC-COL-1 描述完整');
    expect(
      find.byKey(const Key('capturePanelCollapsed')),
      findsOneWidget,
      reason: 'AC-COL-5 连续收集关：提交即收起',
    );

    final db = await openDb();
    final rows = await db.searchItems('买牛奶');
    await db.close();
    expect(rows, hasLength(1));
    expect(rows.single.kind.name, 'inbox');
    expect(rows.single.status.name, 'inbox');
    expect(rows.single.note, '下班顺路', reason: 'AC-COL-1 描述落库');
    await shot(tester, 'collect-02-submitted');
  });

  testWidgets('AC-COL-3：草稿跨收起保留，收起条文案含「草稿已保留」', (tester) async {
    await launchApp(tester);
    // 上一个测试提交后面板已收起：这里展开即走「收起 → 重开 App → 展开」路径。
    expect(find.byKey(const Key('capturePanelCollapsed')), findsOneWidget);
    await ensurePanelOpen(tester);

    await tester.enterText(find.byKey(const Key('titleField')), '草稿标题');
    await tester.enterText(find.byKey(const Key('noteField')), '草稿描述');
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('collapseCapture')));

    expect(find.byKey(const Key('capturePanelCollapsed')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('capture-collapsed-hint'))).data,
      '收集面板已收起 · 草稿已保留',
      reason: 'AC-COL-3 收起条文案区分有无草稿',
    );
    await shot(tester, 'collect-03-draft-collapsed');

    await tapAndWait(tester, find.byKey(const Key('expandCapture')));
    expect(textOf(tester, 'titleField'), '草稿标题', reason: 'AC-COL-3 标题草稿仍在');
    expect(textOf(tester, 'noteField'), '草稿描述', reason: 'AC-COL-3 描述草稿仍在');
  });

  testWidgets('UX-COL-2：快速入口按钮展开面板并聚焦标题', (tester) async {
    await launchApp(tester);
    await tapAndWait(tester, find.byKey(const Key('collapseCapture')));
    expect(find.byKey(const Key('capturePanel')), findsNothing);

    await tapAndWait(tester, find.byKey(const Key('quickEntry')));
    await settle(tester);
    expect(find.byKey(const Key('capturePanel')), findsOneWidget);
    expect(
      tester
          .widget<ShadInput>(find.byKey(const Key('titleField')))
          .focusNode!
          .hasFocus,
      isTrue,
      reason: 'UX-COL-2 快速入口聚焦标题',
    );
  });

  testWidgets('UX-COL-2：焦点在壳层子树内时，Ctrl+Alt+Space 展开面板', (tester) async {
    await launchApp(tester);
    await tapAndWait(tester, find.byKey(const Key('collapseCapture')));
    expect(find.byKey(const Key('capturePanel')), findsNothing);

    await refocusShell(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    expect(find.byKey(const Key('capturePanel')), findsOneWidget);
    expect(
      tester
          .widget<ShadInput>(find.byKey(const Key('titleField')))
          .focusNode!
          .hasFocus,
      isTrue,
    );
  });

  testWidgets('UX-COL-2 缺陷取证：收进收件箱后面板收起，直接按 Ctrl+Alt+Space 应仍能展开', (
    tester,
  ) async {
    await launchApp(tester);
    await ensurePanelOpen(tester);
    await tester.enterText(find.byKey(const Key('titleField')), '快捷键缺陷探针');
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('submitCapture')));
    expect(find.byKey(const Key('capturePanelCollapsed')), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    expect(
      find.byKey(const Key('capturePanel')),
      findsOneWidget,
      reason:
          'UX-COL-2：提交后焦点落到路由 FocusScope（CallbackShortcuts 之外），'
          '快捷键不触发。2026-12-06 实机复现，见 features/collect.md Gotchas',
    );
  });

  testWidgets('AC-COL-2：只填描述不填标题时，提交不可用', (tester) async {
    await launchApp(tester);
    await ensurePanelOpen(tester);
    await tester.enterText(find.byKey(const Key('titleField')), '  ');
    await tester.enterText(find.byKey(const Key('noteField')), '只有描述');
    await tester.pump();
    expect(
      tester.widget<ShadButton>(find.byKey(const Key('submitCapture'))).onPressed,
      isNull,
      reason: 'AC-COL-2 标题必填',
    );
  });

  testWidgets('AC-COL-4：设置里打开连续收集后，提交不收起、字段清空、可继续录入', (
    tester,
  ) async {
    await launchApp(tester);
    await tapAndWait(tester, find.byKey(const Key('nav-item-4')));
    await settle(tester);
    expect(find.byKey(const Key('route-settings')), findsOneWidget);

    final scrollable = find.descendant(
      of: find.byKey(const Key('settingsScroll')),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings-continuousCapture')),
      250,
      scrollable: scrollable,
    );
    expect(
      tester.widget<ShadSwitch>(find.byKey(const Key('settings-continuousCapture'))).value,
      isFalse,
      reason: '连续收集默认关',
    );
    await tapAndWait(tester, find.byKey(const Key('settings-continuousCapture')));

    final db = await openDb();
    expect(await db.metaGet('continuousCapture'), '1');
    await db.close();

    await tapAndWait(tester, find.byKey(const Key('nav-item-2')));
    await settle(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget);
    await ensurePanelOpen(tester);

    await tester.enterText(find.byKey(const Key('titleField')), '连续第二条');
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('submitCapture')));

    expect(
      find.byKey(const Key('submitCapture')),
      findsOneWidget,
      reason: 'AC-COL-4 连续收集开：提交后面板不收起',
    );
    expect(textOf(tester, 'titleField'), '', reason: 'AC-COL-4 字段清空');
    expect(inList('inboxList', '连续第二条'), findsOneWidget);
    await shot(tester, 'collect-04-continuous-on');
  });
}
