import 'dart:convert';
import 'dart:ui' show Tristate;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/tag_service.dart';
import 'package:monotask/main.dart';
import 'package:monotask/ui/shell/saved_views.dart';
import 'package:monotask/ui/shell/shell_scope.dart';
import 'package:monotask/ui/tokens.dart';

/// 壳层回归（design/pages/01-行动 页 + 行动-折叠边栏 + 14-响应式）：
/// - 标题栏 40 高占满窗口宽，logo + Mono Task，窗口三键 32 宽贴右缘；
/// - 侧栏 244 展开 / 64 折叠，三个主项带计数、设置在底部、标签两级分组；
/// - 路由：侧栏入口 enter，Ctrl+F 进搜索，Esc 退一级；
/// - 详情面板 240 按需出现，Esc 收起；≤1200 自动折叠且不显示详情；
/// - UI-SHELL-18：分区折叠按钮、内容区 5 行上限、折叠状态不跨重启。
void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.memory();
  });

  tearDown(() async {
    db.close().catchError((_) {}).ignore();
  });

  Future<void> setSurface(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
  }) async {
    await setSurface(tester, size);
    await tester.pumpWidget(
      MonotaskApp(db: db, themeMode: ValueNotifier(ThemeMode.light)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  ShellScope scopeOf(WidgetTester tester) =>
      ShellScope.of(tester.element(find.byKey(const Key('route-collect'))));

  /// 收尾：先卸载整棵 App（切断 drift stream 的活跃订阅），再推一帧清掉挂起的微任务。
  /// 否则 fake async 下 db.close() 可能永等（见 full_ui_test 的 closeDb 注释）。
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('标题栏：40 高全宽，logo + Mono Task，窗口三键 32 宽贴右缘', (tester) async {
    await pumpApp(tester);

    final bar = tester.getRect(find.byKey(const Key('titlebar')));
    expect(bar.height, AppTokens.titleBarHeight);
    expect(bar.width, 1440);
    expect(find.text('Mono Task'), findsOneWidget);

    final minimize = tester.getRect(find.byKey(const Key('titlebar-minimize')));
    final close = tester.getRect(find.byKey(const Key('titlebar-close')));
    expect(minimize.width, 32);
    expect(close.right, 1440);
    expect(close.left - minimize.right, 32, reason: '三键紧邻无间隔');
    await finish(tester);
  });

  testWidgets('侧栏展开 244：三个一级项带计数，沉淀分区五项，设置在底部，标签分区可见', (tester) async {
    await pumpApp(tester);

    final rail = tester.getRect(find.byKey(const Key('nav-rail')));
    expect(rail.width, AppTokens.sidebarWidth);
    expect(rail.top, AppTokens.titleBarHeight);

    // 一级项 行动 / 项目 / 收集；设置句柄是 nav-item-3（nav-item-4 已取消）。
    for (var i = 0; i < 3; i++) {
      expect(find.byKey(Key('nav-item-$i')), findsOneWidget);
    }
    expect(find.byKey(const Key('nav-item-3')), findsOneWidget, reason: '设置');
    expect(find.byKey(const Key('nav-item-4')), findsNothing);

    // 「沉淀」分区五项（UI-SHELL-2）。
    for (final key in [
      'nav-someday',
      'nav-reference',
      'nav-archive',
      'nav-trash',
      'nav-review',
    ]) {
      expect(find.byKey(Key(key)), findsOneWidget);
    }
    expect(
      find.descendant(
        of: find.byKey(const Key('nav-rail')),
        matching: find.text('行动'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('nav-rail')),
        matching: find.text('项目'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('nav-rail')),
        matching: find.text('收集'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('nav-rail')),
        matching: find.text('沉淀'),
      ),
      findsOneWidget,
      reason: '「沉淀」只是分区标题，一级项里没有它',
    );
    expect(find.text('标签 · 两级分组'), findsOneWidget);
    // UI-FLT-7 / UI-SHELL-2：清单视图分区常显，无保存视图时只有内置「等待中」一项。
    expect(find.text('清单视图'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('nav-rail')),
        matching: find.byKey(const Key('saved-view-waiting')),
      ),
      findsOneWidget,
    );

    // 底部两行：设置；同步状态按钮（左）与折叠开关（右）同一行。
    final settings = tester.getRect(find.byKey(const Key('nav-item-3')));
    expect(settings.bottom, lessThanOrEqualTo(900 - 16));
    final sync = tester.getRect(find.byKey(const Key('sync-status')));
    final toggle = tester.getRect(find.byKey(const Key('sidebar-collapse')));
    expect((sync.center.dy - toggle.center.dy).abs(), lessThan(2),
        reason: '同步状态按钮与折叠开关同一行');
    expect(sync.left, lessThan(toggle.left), reason: '同步状态按钮在左');
    expect(find.text('设置'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('侧栏项高 38、节距 42', (tester) async {
    await pumpApp(tester);
    final first = tester.getRect(find.byKey(const Key('nav-item-0')));
    final second = tester.getRect(find.byKey(const Key('nav-item-1')));
    expect(first.height, AppTokens.sidebarItemHeight);
    expect(second.top - first.top, AppTokens.sidebarItemPitch);
    await finish(tester);
  });

  testWidgets('点击侧栏底部开关折叠为 64 纯图标；Ctrl+B 再展开', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.byKey(const Key('sidebar-collapse')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(tester.getSize(find.byKey(const Key('nav-rail'))).width, 64);
    expect(
      find.descendant(
        of: find.byKey(const Key('nav-rail')),
        matching: find.text('行动'),
      ),
      findsNothing,
      reason: '折叠态不渲染导航标签文本',
    );
    expect(
      find.byKey(const Key('titlebar-close')),
      findsOneWidget,
      reason: '折叠不影响标题栏',
    );

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(
      tester.getSize(find.byKey(const Key('nav-rail'))).width,
      AppTokens.sidebarWidth,
    );
    expect(find.text('项目'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('侧栏折叠态：块 44x44 内缩 10，节距 54，计数药丸 22x16（A1-A3）', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('sidebar-collapse')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    final rail = tester.getRect(find.byKey(const Key('nav-rail')));
    final first = tester.getRect(find.byKey(const Key('nav-item-0')));
    final second = tester.getRect(find.byKey(const Key('nav-item-1')));
    expect(first.left - rail.left, 10, reason: 'A1 折叠态内缩 10');
    expect(first.width, 44, reason: 'A1 选中块 44 宽');
    expect(first.height, 44, reason: 'A1 选中块 44 高');
    expect(second.top - first.top, 54, reason: 'A3 节距 54 = 块 44 + 间 10');

    // 计数药丸（收集项 nav-item-2 的计数）：22x16，块右缘外扩 4（rail 内 x 36..58）。
    final pill = tester.getRect(
      find.descendant(
        of: find.byKey(const Key('nav-item-2')),
        matching: find.byKey(const Key('nav-count-pill')),
      ),
    );
    expect(pill.width, 22, reason: 'A2 药丸 22 宽');
    expect(pill.height, 16, reason: 'A2 药丸 16 高');
    expect(pill.left - rail.left, 36, reason: 'A2 药丸 rail 内 x 36..58');
    expect(pill.right - rail.left, 58);
    await finish(tester);
  });

  testWidgets('侧栏折叠态：同步状态点居中 x=32（A5）', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('sidebar-collapse')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    final rail = tester.getRect(find.byKey(const Key('nav-rail')));
    final dot = tester.getRect(find.byKey(const Key('sync-dot')));
    final dotCenter = (dot.left + dot.right) / 2 - rail.left;
    expect(dotCenter, closeTo(32, 0.5), reason: 'A5 折叠态点居中到 x=32');
    await finish(tester);
  });

  testWidgets('UI-SHELL-9 + UI-SHELL-12：同步状态绿点读主题色板 token，深色换 AppColorsDark.success', (tester) async {
    Color? dotColor() =>
        (tester.widget<Container>(find.byKey(const Key('sync-dot'))).decoration
                as BoxDecoration)
            .color;

    Future<void> pumpWithMode(ThemeMode mode) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await setSurface(tester, const Size(1440, 900));
      await tester.pumpWidget(
        MonotaskApp(db: db, themeMode: ValueNotifier(mode)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await pumpWithMode(ThemeMode.light);
    expect(
      dotColor(),
      AppColorsLight.success,
      reason: '浅色：绿点 = 色板 success token（#22803C）',
    );
    await pumpWithMode(ThemeMode.dark);
    expect(
      dotColor(),
      AppColorsDark.success,
      reason: '深色：绿点换深色色板 success token（#4CB782），不写死浅色值',
    );
    await finish(tester);
  });

  testWidgets('UI-SHELL-9：同步状态按钮悬停手型，点击无动作（路由与文案不变）', (tester) async {
    await pumpApp(tester);

    // 按钮语义：sync-status 上有 MouseRegion 提供手型光标。
    final regions = tester.widgetList<MouseRegion>(
      find.ancestor(
        of: find.byKey(const Key('sync-status')),
        matching: find.byType(MouseRegion),
      ),
    );
    expect(regions, isNotEmpty, reason: '同步状态按钮应有 MouseRegion 提供手型');
    expect(
      regions.first.cursor,
      SystemMouseCursors.click,
      reason: 'UI-SHELL-9 悬停手型（SystemMouseCursors.click）',
    );

    // 点击：同步通道实现之前无动作（2026-12-07 已确认），不弹提示。
    await tester.tap(find.byKey(const Key('sync-status')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('route-collect')), findsOneWidget,
        reason: '点击后路由根不变');
    expect(
      find.descendant(
        of: find.byKey(const Key('sync-status')),
        matching: find.text('仅本地'),
      ),
      findsOneWidget,
      reason: '点击后「仅本地」仍在',
    );
    expect(find.text('同步中'), findsNothing);
    expect(find.text('已同步'), findsNothing);
    await finish(tester);
  });

  testWidgets('侧栏折叠态：悬停图标显示 tooltip（A4）', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('sidebar-collapse')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    // 折叠态不渲染标签文本；悬停 400ms（等待 300ms 延迟 + 渲染帧）后 tooltip 出现。
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(
      location: tester.getCenter(find.byKey(const Key('nav-someday'))),
    );
    addTearDown(gesture.removePointer);
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.descendant(
        of: find.byKey(const Key('nav-rail')),
        matching: find.text('未来可能会'),
      ),
      findsOneWidget,
      reason: 'A4 折叠图标悬停出 tooltip（文本与展开态标签相同）',
    );
    await finish(tester);
  });

  testWidgets('路由：侧栏各入口各到对应页面，默认落在收集', (tester) async {
    await pumpApp(tester);
    expect(
      find.byKey(const Key('route-collect')),
      findsOneWidget,
      reason: '默认入口是收集',
    );

    final expected = {
      'nav-item-0': 'route-actions',
      'nav-item-1': 'route-projects',
      'nav-item-2': 'route-collect',
      'nav-someday': 'route-someday',
      'nav-reference': 'route-reference',
      'nav-archive': 'route-archive',
      'nav-trash': 'route-trash',
      'nav-review': 'route-review',
      'nav-item-3': 'route-settings',
    };
    for (final entry in expected.entries) {
      await tester.tap(find.byKey(Key(entry.key)));
      await tester.pumpAndSettle();
      expect(find.byKey(Key(entry.value)), findsOneWidget);
    }
    expect(
      find.byKey(const Key('route-actions')),
      findsNothing,
      reason: '入口页替换栈底，不叠加',
    );
    await finish(tester);
  });

  testWidgets('Ctrl+F 进搜索页，Esc 退回入口页', (tester) async {
    await pumpApp(tester);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('route-search')), findsOneWidget);
    expect(find.text('搜索'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('route-search')), findsNothing);
    expect(find.byKey(const Key('route-collect')), findsOneWidget);
    await finish(tester);
  });

  testWidgets('详情面板：打开后 240 宽出现，Esc 收起', (tester) async {
    await pumpApp(tester);
    expect(find.byKey(const Key('detail-panel')), findsNothing);

    scopeOf(tester).openDetail('no-such-item');
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    final panel = tester.getRect(find.byKey(const Key('detail-panel')));
    expect(panel.width, AppTokens.detailPanelWidth);
    expect(panel.right, 1440, reason: '面板贴窗口右缘');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('detail-panel')), findsNothing);
    await finish(tester);
  });

  testWidgets('详情面板宽度：拖左缘超上限停在 600 落库，同一库重启后保持', (tester) async {
    await pumpApp(tester);
    scopeOf(tester).openDetail('no-such-item');
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    Future<double> dragLeftEdge(double dx) async {
      final handle = tester.getCenter(
        find.byKey(const Key('detail-panel-resize')),
      );
      final g = await tester.startGesture(handle);
      await g.moveTo(handle - Offset(dx, 0));
      await tester.pump();
      await g.up();
      await tester.pumpAndSettle(const Duration(milliseconds: 300));
      return tester.getRect(find.byKey(const Key('detail-panel'))).width;
    }

    expect(
      await dragLeftEdge(1000),
      AppTokens.detailPanelMaxWidth,
      reason: 'UI-SHELL-6 拖超上限停在 600',
    );
    expect(
      await db.metaGet('detailPanelWidth'),
      '600',
      reason: '拖后宽度写入 local_meta',
    );

    // 重启等价（UI-SHELL-6 跨重启记忆的主机取证）：卸载整棵 App，
    // DetailPanel State 随之销毁，再挂载时 initState 重新从 meta 读宽。
    await finish(tester);
    await pumpApp(tester);
    scopeOf(tester).openDetail('no-such-item');
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(
      tester.getRect(find.byKey(const Key('detail-panel'))).width,
      AppTokens.detailPanelMaxWidth,
      reason: '重启后宽度保持 600',
    );
    await finish(tester);
  });

  testWidgets('断点：1024 宽自动折叠侧栏且不显示详情；800 宽进入 minimal；1440 恢复', (tester) async {
    await pumpApp(tester, size: const Size(1024, 700));
    expect(scopeOf(tester).layout, ShellLayout.compact);
    expect(tester.getSize(find.byKey(const Key('nav-rail'))).width, 64);
    scopeOf(tester).openDetail('x');
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('detail-panel')),
      findsNothing,
      reason: 'compact 下详情面板收起',
    );

    tester.view.physicalSize = const Size(800, 560);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpAndSettle();
    expect(scopeOf(tester).layout, ShellLayout.minimal);

    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(scopeOf(tester).layout, ShellLayout.wide);
    expect(
      tester.getSize(find.byKey(const Key('nav-rail'))).width,
      AppTokens.sidebarWidth,
    );
    await finish(tester);
  });

  testWidgets('C2：侧栏项、行动行、收件箱行语义为 button，选中项带 isSelected', (tester) async {
    final handle = tester.ensureSemantics();
    await db.createItem(kind: Kind.action, title: '语义测试行动');
    await db.captureInboxItem(title: '语义测试收件');
    await pumpApp(tester);

    final nav = tester.getSemantics(find.byKey(const Key('nav-item-2')));
    expect(
      nav.flagsCollection.isButton,
      isTrue,
      reason: 'C2 侧栏项 button 角色',
    );
    expect(
      nav.flagsCollection.isSelected,
      Tristate.isTrue,
      reason: '默认路由收集，选中态进语义树',
    );

    Future<void> navTo(int idx) async {
      await tester.tap(find.byKey(Key('nav-item-$idx')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
    }

    await navTo(0);
    final actionId = (await db.searchItems('语义测试行动')).single.id;
    final row = tester.getSemantics(find.byKey(Key('task-row-$actionId')));
    expect(
      row.flagsCollection.isButton,
      isTrue,
      reason: 'C2 行动行 button 角色',
    );

    await navTo(2);
    final inboxId = (await db.searchItems('语义测试收件')).single.id;
    final inbox = tester.getSemantics(find.byKey(Key('inbox-item-$inboxId')));
    expect(
      inbox.flagsCollection.isButton,
      isTrue,
      reason: 'C2 收件箱行 button 角色',
    );
    handle.dispose();
    await finish(tester);
  });

  testWidgets('UI-SHELL-18：分区折叠与 5 行上限：预置库滚动区按行高算足 5 行、不滚动第 5 行完整可见第 6 行不可见、组折叠收子标签、重启后折叠复位', (tester) async {
    // 预置库（主机侧前置直写，非用户路径）：1 组 + 6 子标签 + 1 独立标签、
    // 8 个清单视图。实机的用户路径取证见 integration_test/windows/shell_flow_test.dart。
    expect(
      AppTokens.sidebarSectionMaxHeight(
        AppTokens.sidebarItemHeight,
        AppTokens.sidebarItemPitch,
      ),
      206,
      reason: 'UI-SHELL-18：38 号行按行高算足 5 行（4*42+38）；'
          '现源码没有 38 号行的滚动分区，「沉淀」固定五行不设滚动区',
    );
    expect(
      AppTokens.sidebarSectionMaxHeight(
        AppTokens.sidebarSubItemHeight,
        AppTokens.sidebarSubItemPitch,
      ),
      168,
      reason: 'UI-SHELL-18：二级 32 号行按行高算足 5 行（4*34+32）',
    );
    final group = await TagService(db).createTag(name: '工作', isGroup: true);
    final childIds = <String, String>{};
    for (var i = 1; i <= 6; i++) {
      final child = await TagService(db).createTag(
        name: 'c$i',
        parentID: group.id,
      );
      childIds['c$i'] = child.id;
    }
    await TagService(db).createTag(name: '在家中');
    await db.metaSet(
      SavedViewsStore.metaKey,
      jsonEncode([
        for (var i = 1; i <= 8; i++)
          SavedView(id: 'sv_$i', name: '视图$i').toJson(),
      ]),
    );
    await pumpApp(tester);

    // 清单视图分区滚动区 = 168（按行高算足 5 行），「等待中」在滚动区外；
    // 不滚动时第 5 行（视图5）完整可见，第 6 行（视图6）不可见。
    final savedScroll = find.byKey(const Key('sidebar-scroll-savedViews'));
    expect(
      tester.getSize(savedScroll).height,
      AppTokens.sidebarSectionMaxHeight(
        AppTokens.sidebarSubItemHeight,
        AppTokens.sidebarSubItemPitch,
      ),
      reason: '内容区高度按行高算足 5 行（4*34+32=168）',
    );
    final viewRow5 = tester.getRect(find.byKey(const Key('saved-view-sv_5')));
    expect(
      viewRow5.bottom,
      lessThanOrEqualTo(tester.getRect(savedScroll).bottom),
      reason: '不滚动时第 5 行（视图5）的底边在滚动区内',
    );
    final viewRow6 = find.byKey(const Key('saved-view-sv_6'));
    if (viewRow6.evaluate().isEmpty) {
      expect(viewRow6, findsNothing, reason: '第 6 行（视图6）不可见：懒构建未挂树');
    } else {
      expect(
        tester.getRect(viewRow6).top,
        greaterThanOrEqualTo(tester.getRect(savedScroll).bottom),
        reason: '第 6 行（视图6）不可见：行顶在滚动区底边之下',
      );
    }
    expect(
      find.descendant(
        of: savedScroll,
        matching: find.byKey(const Key('saved-view-waiting')),
      ),
      findsNothing,
      reason: '「等待中」固定在滚动区外',
    );
    // 分区内滚动到最后一个视图。
    await tester.drag(savedScroll, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('视图8')).dy,
      lessThan(tester.getRect(savedScroll).bottom),
      reason: '能滚到最后一个视图',
    );

    // 标签分区同规则：第 5 行（c4）完整可见，第 6 行（c5）不可见。
    final tagsScroll = find.byKey(const Key('sidebar-scroll-tags'));
    expect(
      tester.getSize(tagsScroll).height,
      AppTokens.sidebarSectionMaxHeight(
        AppTokens.sidebarSubItemHeight,
        AppTokens.sidebarSubItemPitch,
      ),
      reason: '标签滚动区同样按行高算足 5 行（168）',
    );
    final tagRow5 = tester.getRect(
      find.byKey(Key('sidebar-tag-${childIds['c4']}')),
    );
    expect(
      tagRow5.bottom,
      lessThanOrEqualTo(tester.getRect(tagsScroll).bottom),
      reason: '不滚动时第 5 行（c4）的底边在滚动区内',
    );
    final tagRow6 = find.byKey(Key('sidebar-tag-${childIds['c5']}'));
    if (tagRow6.evaluate().isEmpty) {
      expect(tagRow6, findsNothing, reason: '第 6 行（c5）不可见：懒构建未挂树');
    } else {
      expect(
        tester.getRect(tagRow6).top,
        greaterThanOrEqualTo(tester.getRect(tagsScroll).bottom),
        reason: '第 6 行（c5）不可见：行顶在滚动区底边之下',
      );
    }

    // 标签组折叠箭头收子标签，组行仍在；再点恢复。
    await tester.tap(find.byKey(Key('sidebar-tag-toggle-${group.id}')));
    await tester.pumpAndSettle();
    expect(find.text('c1'), findsNothing, reason: '组收起后子标签隐藏');
    expect(find.text('#工作'), findsOneWidget, reason: '组行仍在');
    await tester.tap(find.byKey(Key('sidebar-tag-toggle-${group.id}')));
    await tester.pumpAndSettle();
    expect(find.text('c1'), findsOneWidget, reason: '再点恢复子标签');

    // 分区折叠收起后只剩标题；重新 pumpApp（重启语义）恢复展开，
    // 折叠状态只在本次运行内保持。
    await tester.tap(find.byKey(const Key('sidebar-section-savedViews')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('saved-view-waiting')), findsNothing);
    expect(find.text('清单视图'), findsOneWidget, reason: '收起后只剩标题');
    await tester.pumpWidget(const SizedBox.shrink());
    await pumpApp(tester);
    expect(find.byKey(const Key('saved-view-waiting')), findsOneWidget,
        reason: '重启后分区恢复展开');
    await finish(tester);
  });
}
