// Windows 桌面端壳层取证（shell_flow_test 首次落地，Q1 侧栏「沉淀」分区改版）。
// 覆盖判据：UI-SHELL-2（侧栏结构与底部两行）、UI-SHELL-3（一级项高 38 节距 42）、
// UI-SHELL-4（折叠态：分区隐藏、五项图标块、Tooltip）、UI-SHELL-5（高亮随路由）、
// UI-SHELL-10（12 路由；一级项清栈，沉淀五项与设置 push/back）、UI-SHELL-13（侧栏文案）、
// AC-BOX-1（沉淀分区前四项计数与页面条数一致）、
// UI-SHELL-6 路由切换收起段（Q5：侧栏导航、清单视图与标签入口、页内页面进入与返回）、
// UI-SHELL-18 + UI-FLT-2 + UI-FLT-3（分区折叠、内容区 5 行上限、「等待中」固定在
// 滚动区外、标签组单独折叠；状态不跨重启；Q4，2026-12-08 落地）、
// UI-SHELL-9（Q7：同步状态按钮：绿点 +「仅本地」、悬停手型、点击无动作）。
// UI-SHELL-6 拖宽段与 UI-SHELL-16/17 内容排列 / 底部操作区（Q8，2026-12-08 落地）。
// UI-SHELL-6/13 右上文字键「关闭」与 UI-SHELL-16 按钮变体（Q10，2026-12-08 落地）。
// 运行：flutter test integration_test\windows\shell_flow_test.dart -d windows，前置环境变量见 README「测试」。
// 注意：「UI-SHELL-18 + UI-FLT-2 + UI-FLT-3：分区折叠…」与「…内容区上限…」两条按
// 文件顺序共享隔离库（前一条造 8 标签 + 8 清单视图），单独跑后一条会因缺前置数据失败；
// 其余测试不依赖前置数据。
import 'dart:convert' show jsonDecode;

import 'package:flutter/material.dart' show Icon, Tooltip;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/domain/enums.dart' show Kind;
import 'package:monotask/ui/tokens.dart';
import 'package:shadcn_ui/shadcn_ui.dart'
    show ShadButton, ShadButtonVariant, ShadTheme;

import 'harness.dart';

void main() {
  windowsBinding();

  /// 计数控件没有文档化句柄：按地图配方用「项 Key 内的纯数字 Text」定位。
  String navCount(WidgetTester tester, String name) {
    final texts = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(Key('nav-$name')),
            matching: find.byWidgetPredicate(
              (w) => w is Text && RegExp(r'^\d+$').hasMatch(w.data ?? ''),
            ),
          ),
        )
        .toList();
    expect(texts, hasLength(1), reason: 'nav-$name 应恰有一个计数控件');
    return texts.single.data!;
  }

  /// 侧栏项选中态：SidebarHoverTile 的 Container 选中底 accent（accentSoft token）。
  /// 色板从 nav-rail 取：push 页面下 route-collect 不在树上。
  bool navSelected(WidgetTester tester, Key key) {
    final accent = ShadTheme.of(
      tester.element(find.byKey(const Key('nav-rail'))),
    ).colorScheme.accent;
    final containers = tester.widgetList<Container>(
      find.descendant(of: find.byKey(key), matching: find.byType(Container)),
    );
    return containers.any(
      (c) =>
          c.decoration is BoxDecoration &&
          (c.decoration! as BoxDecoration).color == accent,
    );
  }

  /// 行动页行句柄 task-row-<id>：二开隔离库按标题找种子 id。
  Future<String> actionIdOf(String title) async {
    final db = await openDb();
    final rows = await db.searchItems(title, kind: Kind.action);
    await db.close();
    expect(rows, hasLength(1), reason: '种子唯一性：$title');
    return rows.single.id;
  }

  /// 详情面板内按文案定位操作按钮并读变体（UI-SHELL-16）。
  ShadButtonVariant actionVariant(WidgetTester tester, String label) =>
      tester
          .widget<ShadButton>(
            find
                .ancestor(
                  of: find.descendant(
                    of: find.byKey(const Key('detail-panel')),
                    matching: find.text(label),
                  ),
                  matching: find.byType(ShadButton),
                )
                .first,
          )
          .variant;

  /// 经设置页「标签管理」造一个独立标签（用户路径），返回 tagId。
  Future<String> createTagViaSettings(WidgetTester tester, String name) async {
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('settings-category-tags')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('newTag')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('promptInput')), name);
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('promptConfirm')));
    await settle(tester);
    final db = await openDb();
    final id = (await db.allTags()).firstWhere((t) => t.name == name).id;
    await db.close();
    return id;
  }

  testWidgets('UI-SHELL-2 + UI-SHELL-3 + UI-SHELL-13 + AC-BOX-1：侧栏展开态：三个一级项、三个分区、沉淀五项带计数、底部两行', (
    tester,
  ) async {
    await launchApp(tester);
    await settle(tester); // 计数是流驱动：多等一拍拿首帧数据

    final rail = tester.getRect(find.byKey(const Key('nav-rail')));
    expect(rail.width, AppTokens.sidebarWidth, reason: '侧栏展开 244');
    expect(rail.top, AppTokens.titleBarHeight, reason: '侧栏顶 = 标题栏高 40');

    // 一级项只剩 行动 / 项目 / 收集，高 38 节距 42；设置句柄是 nav-item-3。
    for (var i = 0; i < 3; i++) {
      expect(find.byKey(Key('nav-item-$i')), findsOneWidget);
    }
    expect(
      find.byKey(const Key('nav-item-4')),
      findsNothing,
      reason: '设置的句柄从 nav-item-4 改成 nav-item-3，nav-item-4 已取消',
    );
    expect(
      tester.getSize(find.byKey(const Key('nav-item-0'))).height,
      AppTokens.sidebarItemHeight,
      reason: 'UI-SHELL-3 一级项高 38',
    );
    expect(
      tester.getTopLeft(find.byKey(const Key('nav-item-1'))).dy -
          tester.getTopLeft(find.byKey(const Key('nav-item-0'))).dy,
      AppTokens.sidebarItemPitch,
      reason: 'UI-SHELL-3 一级项节距 42',
    );

    // 三个分区自上而下：清单视图 → 沉淀 → 标签；「沉淀」只是分区标题。
    final captionSaved = tester.getRect(find.text('清单视图'));
    final captionBoxes = tester.getRect(find.text('沉淀'));
    final captionTags = tester.getRect(find.text('标签 · 两级分组'));
    expect(captionSaved.top, lessThan(captionBoxes.top), reason: '清单视图分区在沉淀分区之上');
    expect(captionBoxes.top, lessThan(captionTags.top), reason: '沉淀分区在标签分区之上');
    expect(find.text('沉淀'), findsOneWidget, reason: '一级项里没有「沉淀」，只剩分区标题');
    for (final label in ['未来可能会', '参考资料', '归档', '回收站', '回顾']) {
      expect(find.text(label), findsOneWidget, reason: 'UI-SHELL-13 文案「$label」');
    }
    for (final key in [
      'nav-someday',
      'nav-reference',
      'nav-archive',
      'nav-trash',
      'nav-review',
    ]) {
      expect(find.byKey(Key(key)), findsOneWidget, reason: '沉淀分区句柄 $key');
    }
    expect(
      tester.getTopLeft(find.byKey(const Key('nav-someday'))).dy,
      greaterThan(captionBoxes.bottom),
      reason: '沉淀五项在分区标题之下',
    );
    expect(
      tester.getBottomRight(find.byKey(const Key('nav-review'))).dy,
      lessThan(captionTags.top),
      reason: '沉淀五项在标签分区之上',
    );

    // AC-BOX-1：前四项带计数，与种子各盒子条数一致；回顾不带计数。
    expect(navCount(tester, 'someday'), '2', reason: '种子未来可能会 2 条');
    expect(navCount(tester, 'reference'), '1', reason: '种子参考资料 1 条');
    expect(navCount(tester, 'archive'), '2', reason: '种子归档 2 条');
    expect(navCount(tester, 'trash'), '1', reason: '种子回收站 1 条');
    expect(
      find.descendant(
        of: find.byKey(const Key('nav-review')),
        matching: find.byWidgetPredicate(
          (w) => w is Text && RegExp(r'^\d+$').hasMatch(w.data ?? ''),
        ),
      ),
      findsNothing,
      reason: '回顾项不带计数',
    );

    // 底部两行：设置一行；同步状态按钮（左）与折叠开关（右）同一行。
    final settings = tester.getRect(find.byKey(const Key('nav-item-3')));
    final sync = tester.getRect(find.byKey(const Key('sync-status')));
    final toggle = tester.getRect(find.byKey(const Key('sidebar-collapse')));
    expect(
      settings.bottom,
      lessThanOrEqualTo(sync.top),
      reason: '设置行在同步状态按钮行之上',
    );
    expect(
      (sync.center.dy - toggle.center.dy).abs(),
      lessThan(2),
      reason: '同步状态按钮与折叠开关同一行',
    );
    expect(sync.left, lessThan(toggle.left), reason: '同步状态按钮在左');
    expect(
      find.descendant(
        of: find.byKey(const Key('sync-status')),
        matching: find.text('仅本地'),
      ),
      findsOneWidget,
      reason: 'UI-SHELL-9 绿点 +「仅本地」',
    );
    await shot(tester, 'shell-01-sidebar-expanded');
  });

  testWidgets('UI-SHELL-10：侧栏各项可达：一级项替换栈底，沉淀五项与设置是带返回的页面', (
    tester,
  ) async {
    await launchApp(tester);

    // 一级项：enter 清栈，每步只有栈顶路由在树上。
    for (final (i, route) in ['actions', 'projects', 'collect'].indexed) {
      await tapAndWait(tester, find.byKey(Key('nav-item-$i')));
      await settle(tester);
      expect(
        find.byKey(Key('route-$route')),
        findsOneWidget,
        reason: 'nav-item-$i → route-$route',
      );
    }
    expect(
      find.byKey(const Key('route-projects')),
      findsNothing,
      reason: '一级项入口替换栈底：进收集后项目页不在树上',
    );

    // 沉淀分区五项：push，页头 page-back 回到进入前的页面（收集）。
    const entries = [
      ('nav-someday', 'someday'),
      ('nav-reference', 'reference'),
      ('nav-archive', 'archive'),
      ('nav-trash', 'trash'),
      ('nav-review', 'review'),
    ];
    for (final (key, route) in entries) {
      await tapAndWait(tester, find.byKey(Key(key)));
      await settle(tester);
      expect(
        find.byKey(Key('route-$route')),
        findsOneWidget,
        reason: '$key → route-$route',
      );
      expect(
        find.byKey(const Key('page-back')),
        findsOneWidget,
        reason: '$route 页头有返回',
      );
      expect(
        find.byKey(const Key('route-collect')),
        findsNothing,
        reason: '内容区只渲染栈顶：进入 $route 后收集页不在树上',
      );
      await tapAndWait(tester, find.byKey(const Key('page-back')));
      await settle(tester);
      expect(
        find.byKey(const Key('route-collect')),
        findsOneWidget,
        reason: '$key 返回回到进入前的页面（收集）',
      );
      expect(find.byKey(Key('route-$route')), findsNothing);
    }

    // 设置：push，返回键是 settingsBack（UI-SET-13「← 返回」）。
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    expect(find.byKey(const Key('route-settings')), findsOneWidget);
    expect(
      find.byKey(const Key('route-collect')),
      findsNothing,
      reason: '内容区只渲染栈顶：进入设置后收集页不在树上',
    );
    await tapAndWait(tester, find.byKey(const Key('settingsBack')));
    await settle(tester);
    expect(
      find.byKey(const Key('route-collect')),
      findsOneWidget,
      reason: 'nav-item-3 返回回到进入前的页面（收集）',
    );
    await shot(tester, 'shell-02-nav-reachable');
  });

  testWidgets('UI-SHELL-4：点底部开关折叠：分区隐藏，沉淀五项成 44x44 图标块（前四项带药丸、各有 Tooltip）', (
    tester,
  ) async {
    await launchApp(tester);
    await tapAndWait(tester, find.byKey(const Key('sidebar-collapse')));
    await tester.pump(const Duration(milliseconds: 250));
    await settle(tester); // 药丸是流驱动：多等一拍拿首帧数据

    final rail = tester.getRect(find.byKey(const Key('nav-rail')));
    expect(rail.width, AppTokens.sidebarCollapsedWidth, reason: '折叠 64');

    final first = tester.getRect(find.byKey(const Key('nav-item-0')));
    expect(first.width, 44, reason: '折叠态块 44 宽');
    expect(first.height, 44, reason: '折叠态块 44 高');
    expect(first.left - rail.left, 10, reason: '折叠态内缩 10');
    expect(
      tester.getTopLeft(find.byKey(const Key('nav-item-1'))).dy - first.top,
      54,
      reason: '折叠节距 54 = 块 44 + 间 10',
    );
    final pill = tester.getRect(
      find.descendant(
        of: find.byKey(const Key('nav-item-2')),
        matching: find.byKey(const Key('nav-count-pill')),
      ),
    );
    expect(pill.width, 22, reason: '计数药丸 22 宽');
    expect(pill.height, 16, reason: '计数药丸 16 高');

    // 沉淀五项：排在三个一级项之后、设置之前；前四项带药丸，各有 Tooltip。
    const boxesEntries = [
      ('nav-someday', '未来可能会'),
      ('nav-reference', '参考资料'),
      ('nav-archive', '归档'),
      ('nav-trash', '回收站'),
      ('nav-review', '回顾'),
    ];
    var prevBottom = tester.getBottomRight(find.byKey(const Key('nav-item-2'))).dy;
    for (final (key, label) in boxesEntries) {
      final block = tester.getRect(find.byKey(Key(key)));
      expect(block.width, 44, reason: '$label 折叠态 44 宽图标块');
      expect(block.height, 44, reason: '$label 折叠态 44 高图标块');
      expect(
        block.top,
        greaterThanOrEqualTo(prevBottom),
        reason: '$label 排在前一项之后',
      );
      prevBottom = block.bottom;
      expect(
        tester
            .widget<Tooltip>(
              find.descendant(
                of: find.byKey(Key(key)),
                matching: find.byType(Tooltip),
              ),
            )
            .message,
        label,
        reason: '$label 折叠态图标块有 Tooltip',
      );
    }
    expect(
      tester.getTopLeft(find.byKey(const Key('nav-item-3'))).dy,
      greaterThanOrEqualTo(prevBottom),
      reason: '设置在沉淀五项之后',
    );
    for (final (key, _) in boxesEntries) {
      final hasPill = key != 'nav-review';
      expect(
        find.descendant(
          of: find.byKey(Key(key)),
          matching: find.byKey(const Key('nav-count-pill')),
        ),
        hasPill ? findsOneWidget : findsNothing,
        reason: '$key ${hasPill ? '带' : '不带'}计数药丸',
      );
    }

    // 折叠态隐藏清单视图与标签分区（沉淀分区标题也不渲染，只剩五项）。
    for (final text in ['清单视图', '沉淀', '标签 · 两级分组']) {
      expect(
        find.descendant(
          of: find.byKey(const Key('nav-rail')),
          matching: find.text(text),
        ),
        findsNothing,
        reason: '折叠态隐藏「$text」',
      );
    }
    expect(
      find.descendant(
        of: find.byKey(const Key('nav-rail')),
        matching: find.byKey(const Key('saved-view-waiting')),
      ),
      findsNothing,
      reason: '折叠态隐藏清单视图分区项',
    );

    // 同步状态只剩绿点，居中 x=32；导航标签文本不渲染。
    final dot = tester.getRect(find.byKey(const Key('sync-dot')));
    expect(
      (dot.center.dx - rail.left - 32).abs(),
      lessThan(0.5),
      reason: '折叠态绿点居中 x=32',
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('nav-rail')),
        matching: find.text('行动'),
      ),
      findsNothing,
      reason: '折叠态不渲染导航标签文本',
    );
    await shot(tester, 'shell-03-sidebar-collapsed');

    // 再点一次恢复展开。
    await tapAndWait(tester, find.byKey(const Key('sidebar-collapse')));
    await tester.pump(const Duration(milliseconds: 250));
    expect(
      tester.getRect(find.byKey(const Key('nav-rail'))).width,
      AppTokens.sidebarWidth,
      reason: '再点一次恢复 244',
    );
  });

  testWidgets('UI-SHELL-5：高亮随路由：judge 归收集，沉淀五项各高亮自己，设置高亮设置项，搜索页不高亮', (
    tester,
  ) async {
    await launchApp(tester);
    expect(
      navSelected(tester, const Key('nav-item-2')),
      isTrue,
      reason: '默认收集页 → 收集项选中',
    );

    // judge 归收集（UI-SHELL-5）。
    await tapAndWait(tester, find.byKey(const Key('openJudge')));
    await settle(tester);
    expect(find.byKey(const Key('route-judge')), findsOneWidget);
    expect(
      navSelected(tester, const Key('nav-item-2')),
      isTrue,
      reason: '判断页仍高亮收集项',
    );
    await tapAndWait(tester, find.byKey(const Key('judgeExit')));
    await settle(tester);

    // 沉淀分区五项各高亮自己的项，一级项都不选中。
    const boxesEntries = [
      ('nav-someday', 'someday'),
      ('nav-reference', 'reference'),
      ('nav-archive', 'archive'),
      ('nav-trash', 'trash'),
      ('nav-review', 'review'),
    ];
    for (final (key, route) in boxesEntries) {
      await tapAndWait(tester, find.byKey(Key(key)));
      await settle(tester);
      expect(find.byKey(Key('route-$route')), findsOneWidget);
      expect(
        navSelected(tester, Key(key)),
        isTrue,
        reason: 'route-$route 高亮 $key',
      );
      for (var i = 0; i < 4; i++) {
        expect(
          navSelected(tester, Key('nav-item-$i')),
          isFalse,
          reason: 'route-$route 下 nav-item-$i 不选中',
        );
      }
      await tapAndWait(tester, find.byKey(const Key('page-back')));
      await settle(tester);
    }

    // 设置高亮设置项。
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    expect(find.byKey(const Key('route-settings')), findsOneWidget);
    expect(
      navSelected(tester, const Key('nav-item-3')),
      isTrue,
      reason: '设置页高亮 nav-item-3',
    );
    await tapAndWait(tester, find.byKey(const Key('settingsBack')));
    await settle(tester);

    // 搜索页不高亮任何项（Ctrl+F push，Esc 退回）。
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    expect(find.byKey(const Key('route-search')), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      expect(
        navSelected(tester, Key('nav-item-$i')),
        isFalse,
        reason: '搜索页 nav-item-$i 不选中',
      );
    }
    for (final (key, _) in boxesEntries) {
      expect(
        navSelected(tester, Key(key)),
        isFalse,
        reason: '搜索页 $key 不选中',
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    await shot(tester, 'shell-04-highlight-follows-route');
  });

  testWidgets('UI-SHELL-6：路由切换收起详情面板：切项目页、进设置再返回、清单视图与标签入口都收起', (
    tester,
  ) async {
    await launchApp(tester);

    // 经设置页「标签管理」造一个独立标签（用户路径），侧栏标签分区出现 sidebar-tag-<id>。
    final tagId = await createTagViaSettings(tester, '在家中');
    final tagTile = find.byKey(Key('sidebar-tag-$tagId'));
    await tester.ensureVisible(tagTile);
    expect(tagTile, findsOneWidget, reason: '侧栏标签分区渲染独立标签');

    // 行动页点一条行动行开详情（每条路径前重新开）。
    Future<void> openDetailOnActions() async {
      await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
      await settle(tester);
      expect(find.byKey(const Key('route-actions')), findsOneWidget);
      final id = await actionIdOf('回复张老师关于家长会的事');
      await tapAndWait(tester, find.byKey(Key('task-row-$id')));
      await settle(tester);
      expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    }

    // ① 侧栏导航：行动页开详情后切项目页，面板不在（issue #42 的现象）。
    await openDetailOnActions();
    await tapAndWait(tester, find.byKey(const Key('nav-item-1')));
    await settle(tester);
    expect(find.byKey(const Key('route-projects')), findsOneWidget);
    await waitUntilGone(
      tester,
      find.byKey(const Key('detail-panel')),
      reason: '切到项目页收起详情面板',
    );

    // ② 页内页面进入与返回：进设置收起，settingsBack 返回后保持收起。
    await openDetailOnActions();
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    expect(find.byKey(const Key('route-settings')), findsOneWidget);
    await waitUntilGone(
      tester,
      find.byKey(const Key('detail-panel')),
      reason: '进入设置收起详情面板',
    );
    await tapAndWait(tester, find.byKey(const Key('settingsBack')));
    await settle(tester);
    expect(find.byKey(const Key('route-actions')), findsOneWidget);
    expect(
      find.byKey(const Key('detail-panel')),
      findsNothing,
      reason: '设置返回后面板保持收起',
    );

    // ③ 清单视图入口：点内置「等待中」，面板不在。
    await openDetailOnActions();
    await tapAndWait(tester, find.byKey(const Key('saved-view-waiting')));
    await settle(tester);
    expect(find.byKey(const Key('route-actions')), findsOneWidget);
    await waitUntilGone(
      tester,
      find.byKey(const Key('detail-panel')),
      reason: '清单视图入口收起详情面板',
    );

    // ④ 标签入口：点「#在家中」，面板不在。
    await openDetailOnActions();
    await tapAndWait(tester, tagTile);
    await settle(tester);
    expect(find.byKey(const Key('route-actions')), findsOneWidget);
    await waitUntilGone(
      tester,
      find.byKey(const Key('detail-panel')),
      reason: '标签入口收起详情面板',
    );
    await shot(tester, 'shell-05-detail-closes-on-route');
  });

  testWidgets('UI-SHELL-6：页内页面进入与返回收起详情面板：判断页进入退出、沉淀页 page-back', (
    tester,
  ) async {
    await launchApp(tester);

    // 进入：收集页点收件条目开详情，点「判断」进入判断页，面板收起。
    await tapAndWait(tester, inList('inboxList', '给妈妈挑生日礼物'));
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('openJudge')));
    await settle(tester);
    expect(find.byKey(const Key('route-judge')), findsOneWidget);
    await waitUntilGone(
      tester,
      find.byKey(const Key('detail-panel')),
      reason: '进入判断页收起详情面板',
    );

    // 返回：判断页退出回收集，面板保持收起。
    await tapAndWait(tester, find.byKey(const Key('judgeExit')));
    await settle(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget);
    expect(
      find.byKey(const Key('detail-panel')),
      findsNothing,
      reason: '返回收集后面板保持收起',
    );

    // 沉淀分区页：未来可能会条目行开详情，页头 page-back 返回收集，面板收起。
    await tapAndWait(tester, find.byKey(const Key('nav-someday')));
    await settle(tester);
    expect(find.byKey(const Key('route-someday')), findsOneWidget);
    await tapAndWait(tester, inList('somedayList', '学吉他'));
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('page-back')));
    await settle(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget);
    await waitUntilGone(
      tester,
      find.byKey(const Key('detail-panel')),
      reason: 'page-back 返回收起详情面板',
    );
    await shot(tester, 'shell-06-detail-closes-inpage');
  });
  /// 在设置页（已进入）造一个标签 / 组 / 子标签（用户路径，
  /// 走新建组、新建子标签、新建独立标签的入口）。调用方保持在设置页内连续调用，
  /// 不要每次重新进设置（push 会叠栈，settingsScroll 会出现多份）。
  Future<void> createTagOnSettings(
    WidgetTester tester, {
    String? childOf,
    bool group = false,
    required String name,
  }) async {
    final key = group
        ? 'newTagGroup'
        : (childOf != null ? 'addChildTag-$childOf' : 'newTag');
    await tester.scrollUntilVisible(
      find.byKey(Key(key)),
      250,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('settingsScroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tapAndWait(tester, find.byKey(Key(key)));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('promptInput')), name);
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('promptConfirm')));
    await settle(tester);
  }

  /// 二开隔离库按名取标签 id。
  Future<String> tagIdOf(String name) async {
    final db = await openDb();
    final id = (await db.allTags()).firstWhere((t) => t.name == name).id;
    await db.close();
    return id;
  }

  /// 二开隔离库按创建顺序取保存的清单视图 id（meta savedViews JSON 数组）。
  Future<List<String>> savedViewIds() async {
    final db = await openDb();
    final raw = await db.metaGet('savedViews');
    await db.close();
    return (jsonDecode(raw!) as List)
        .map((e) => (e as Map<String, Object?>)['id']! as String)
        .toList();
  }

  /// 滚内层分区滚动区（实机探针 2026-12-08：对内层 Scrollable 直接 drag
  /// 会滚内层、外层侧栏 ListView 不动；滚轮指针信号在实机 harness 里不生效）。
  Future<void> innerScroll(
    WidgetTester tester,
    Finder innerScrollable,
    double dy,
  ) async {
    await tester.drag(innerScrollable, Offset(0, dy));
    await settle(tester);
    await settle(tester);
  }


  testWidgets('UI-SHELL-6：详情面板宽度可调：拖左缘加宽、上限 600、最小 240，收起再开保持', (
    tester,
  ) async {
    await launchApp(tester);

    Future<void> openDetail() async {
      await tapAndWait(tester, inList('inboxList', '给妈妈挑生日礼物'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    }

    /// 从面板左缘把手水平拖 [dx]（负值向右），返回拖后面板宽。
    Future<double> dragLeftEdge(double dx) async {
      final handle = tester.getCenter(
        find.byKey(const Key('detail-panel-resize')),
      );
      final g = await tester.startGesture(handle);
      await g.moveTo(handle - Offset(dx, 0));
      await tester.pump(const Duration(milliseconds: 250));
      await g.up();
      await tester.pump(const Duration(milliseconds: 250));
      return tester.getRect(find.byKey(const Key('detail-panel'))).width;
    }

    await openDetail();
    expect(
      tester.getRect(find.byKey(const Key('detail-panel'))).width,
      AppTokens.detailPanelWidth,
      reason: 'UI-SHELL-6 默认宽 240',
    );

    // 向左拖 160：240 → 400。
    expect(await dragLeftEdge(160), 400, reason: '拖左缘 160 后宽 400');
    // 拖动结果落 local_meta（跨重启记忆的载体）。
    final db = await openDb();
    expect(await db.metaGet('detailPanelWidth'), '400', reason: '宽度写入 local_meta');
    await db.close();

    // 再向左拖 500：停在 600。
    expect(
      await dragLeftEdge(500),
      AppTokens.detailPanelMaxWidth,
      reason: 'UI-SHELL-6 上限 600',
    );

    // 收起再点开同一条：保持 600。
    await refocusShell(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const Key('detail-panel')), findsNothing);
    await openDetail();
    expect(
      tester.getRect(find.byKey(const Key('detail-panel'))).width,
      AppTokens.detailPanelMaxWidth,
      reason: '收起再开保持拖后的宽度',
    );

    // 向右拖 500：最小停在 240。
    expect(
      await dragLeftEdge(-500),
      AppTokens.detailPanelWidth,
      reason: 'UI-SHELL-6 最小 240',
    );
    await shot(tester, 'shell-07-detail-resize');
  });

  testWidgets('UI-SHELL-16 + UI-SHELL-17：操作区固定面板底部，属性区底对齐紧贴操作区，描述占满剩余高度，超高时上段内滚动', (
    tester,
  ) async {
    await launchApp(tester);

    // 行动条目：有属性行（循环 / 项目）与标签区。
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    expect(find.byKey(const Key('route-actions')), findsOneWidget);
    final actionId = await actionIdOf('回复张老师关于家长会的事');
    await tapAndWait(tester, find.byKey(Key('task-row-$actionId')));
    await tester.pump(const Duration(milliseconds: 250));

    final panel = tester.getRect(find.byKey(const Key('detail-panel')));
    final delRect = tester.getRect(find.byKey(const Key('detailDelete')));
    expect(
      delRect.bottom,
      closeTo(panel.bottom - AppTokens.space4, 0.5),
      reason: 'UI-SHELL-16 操作区贴面板底部（面板下内边距 16）',
    );

    final tagsRect = tester.getRect(find.byKey(const Key('detailTags')));
    // 操作区顶部取操作按钮的 Wrap（面板内树序最后一个 Wrap：徽标、标签徽标之后）；
    // detailDelete 在 Wrap 里可能换行，它到属性区的距离随换行变化。
    final actionAreaTop = tester
        .getTopLeft(
          find
              .descendant(
                of: find.byKey(const Key('detail-panel')),
                matching: find.byType(Wrap),
              )
              .last,
        )
        .dy;
    expect(
      actionAreaTop - tagsRect.bottom,
      allOf(greaterThanOrEqualTo(0), lessThan(60)),
      reason:
          'UI-SHELL-17 属性区底对齐紧贴操作区；中间只有固定间距：分隔线（默认上下 margin 16+线厚 1）+ 12',
    );

    // 上段滚动区底 = 属性区顶：描述占满上下两段之间的剩余高度。
    final topRect = tester.getRect(
      find
          .descendant(
            of: find.byKey(const Key('detail-panel')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    // 最靠上的字段行文本（有哪些行随条目字段而定：日程 / 循环 / 估时 / 项目）。
    final fieldTops = ['日程：', '循环：', '估时：', '项目：']
        .map(
          (t) => find.descendant(
            of: find.byKey(const Key('detail-panel')),
            matching: find.text(t),
          ),
        )
        .where((f) => f.evaluate().isNotEmpty)
        .map((f) => tester.getTopLeft(f.first).dy)
        .toList()
      ..sort();
    expect(fieldTops, isNotEmpty, reason: '属性区至少有一行字段');
    expect(
      topRect.bottom,
      closeTo(fieldTops.first, 0.5),
      reason: 'UI-SHELL-17 描述占满剩余高度，属性区从上段底开始',
    );
    final titleTop = tester
        .getTopLeft(
          find.descendant(
            of: find.byKey(const Key('detail-panel')),
            matching: find.text('回复张老师关于家长会的事'),
          ),
        )
        .dy;
    expect(titleTop, greaterThan(panel.top), reason: '标题在上段');
    expect(
      titleTop,
      lessThan(topRect.top + 48),
      reason: '标题在上段顶部（徽标行之下）',
    );
    await shot(tester, 'shell-08-detail-layout-short');

    // 描述超高时上段内滚动、操作区不动。前置：收集页录入一条长描述收件（用户路径）。
    await tapAndWait(tester, find.byKey(const Key('nav-item-2')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('expandCapture')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('titleField')), '长描述条目');
    await tester.enterText(
      find.byKey(const Key('noteField')),
      '详细描述内容。' * 240,
    );
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('submitCapture')));
    await waitFor(
      tester,
      find.byKey(const Key('capturePanelCollapsed')),
      reason: 'AC-COL-5 提交即收起',
    );
    await tapAndWait(tester, inList('inboxList', '长描述条目'));
    await tester.pump(const Duration(milliseconds: 250));

    final panel2 = tester.getRect(find.byKey(const Key('detail-panel')));
    final del2 = tester.getRect(find.byKey(const Key('detailDelete')));
    expect(
      del2.bottom,
      closeTo(panel2.bottom - AppTokens.space4, 0.5),
      reason: 'UI-SHELL-16 长描述下操作区仍贴面板底部',
    );

    final scrollable = find
        .descendant(
          of: find.byKey(const Key('detail-panel')),
          matching: find.byType(Scrollable),
        )
        .first;
    final panelNote = find.descendant(
      of: find.byKey(const Key('detail-panel')),
      matching: find.textContaining('详细描述内容。'),
    );
    final noteBefore = tester.getTopLeft(panelNote).dy;
    await tester.drag(scrollable, const Offset(0, -300));
    await tester.pump(const Duration(milliseconds: 250));
    final noteAfter = tester.getTopLeft(panelNote).dy;
    expect(noteAfter, lessThan(noteBefore), reason: 'UI-SHELL-17 上段内滚动（描述滚出视口顶部）');
    final delAfter = tester.getRect(find.byKey(const Key('detailDelete')));
    expect(
      delAfter,
      del2,
      reason: 'UI-SHELL-16 操作区固定在面板底部，不随内容滚动',
    );
    await shot(tester, 'shell-09-detail-layout-scroll');
  });

  testWidgets('UI-SHELL-18 + UI-FLT-2 + UI-FLT-3：分区折叠：点分区标题收起只剩标题、下方分区上移，再点恢复，重启后恢复展开', (
    tester,
  ) async {
    await launchApp(tester);

    // 前置（用户路径）：标签 8 行（组「工作」+ 6 个子标签 + 独立「在最后」，
    // 按名排序排在最后一行的位置）与清单视图 8 个，供本测试与下一条上限测试用。
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    expect(find.byKey(const Key('route-settings')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('settings-category-tags')));
    await settle(tester);
    await createTagOnSettings(tester, group: true, name: '工作');
    final groupId = await tagIdOf('工作');
    for (var i = 1; i <= 6; i++) {
      await createTagOnSettings(tester, childOf: groupId, name: 'c$i');
    }
    await createTagOnSettings(tester, name: '在最后');

    // 清单视图：行动页连续保存 8 个（无标签条件，名字区分）。
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    expect(find.byKey(const Key('route-actions')), findsOneWidget);
    for (var i = 1; i <= 8; i++) {
      await tapAndWait(tester, find.byKey(const Key('outline-action-saveView')));
      await settle(tester);
      await tester.enterText(find.byKey(const Key('saveView-input')), '视图$i');
      await tester.pump();
      await tapAndWait(tester, find.byKey(const Key('saveView-confirm')));
      await settle(tester);
    }

    // 前置可观察：三个分区标题折叠按钮在，内置「等待中」在分区里。
    for (final key in [
      'sidebar-section-savedViews',
      'sidebar-section-boxes',
      'sidebar-section-tags',
    ]) {
      expect(find.byKey(Key(key)), findsOneWidget, reason: '分区标题折叠按钮 $key');
    }
    expect(find.byKey(const Key('saved-view-waiting')), findsOneWidget);
    final tagsCaptionBefore = tester.getRect(find.text('标签 · 两级分组'));

    // 收起清单视图：内置项与滚动区消失，只剩标题。
    await tapAndWait(tester, find.byKey(const Key('sidebar-section-savedViews')));
    await settle(tester);
    expect(find.byKey(const Key('saved-view-waiting')), findsNothing,
        reason: '收起后清单视图分区只剩标题');
    expect(find.byKey(const Key('sidebar-scroll-savedViews')), findsNothing);
    // 收起沉淀：五项消失。
    await tapAndWait(tester, find.byKey(const Key('sidebar-section-boxes')));
    await settle(tester);
    expect(find.byKey(const Key('nav-someday')), findsNothing);
    // 收起标签：标签行消失。
    await tapAndWait(tester, find.byKey(const Key('sidebar-section-tags')));
    await settle(tester);
    expect(find.byKey(Key('sidebar-tag-$groupId')), findsNothing);
    // 三个标题仍在；收起后下方分区上移。
    for (final caption in ['清单视图', '沉淀', '标签 · 两级分组']) {
      expect(find.text(caption), findsOneWidget, reason: '收起后只剩标题「$caption」');
    }
    final tagsCaptionAfter = tester.getRect(find.text('标签 · 两级分组'));
    expect(tagsCaptionAfter.top, lessThan(tagsCaptionBefore.top),
        reason: '收起后标题下方的分区上移');
    await shot(tester, 'shell-07-sections-collapsed');

    // 再点恢复：项都回来。
    for (final key in [
      'sidebar-section-savedViews',
      'sidebar-section-boxes',
      'sidebar-section-tags',
    ]) {
      await tapAndWait(tester, find.byKey(Key(key)));
    }
    await settle(tester);
    expect(find.byKey(const Key('saved-view-waiting')), findsOneWidget);
    expect(find.byKey(const Key('nav-someday')), findsOneWidget);
    expect(find.byKey(Key('sidebar-tag-$groupId')), findsOneWidget);

    // 重启（同隔离库再跑一遍 main）：折叠状态只在本次运行内保持，重启恢复展开。
    await launchApp(tester);
    await settle(tester);
    expect(find.byKey(const Key('saved-view-waiting')), findsOneWidget,
        reason: '重启后分区恢复展开');
    expect(find.byKey(const Key('sidebar-scroll-savedViews')), findsOneWidget);
    await shot(tester, 'shell-08-sections-expanded-after-restart');
  });

  testWidgets('UI-SHELL-18 + UI-FLT-2 + UI-FLT-3：内容区上限：滚动区按行高算足 5 行，不滚动时第 5 行完整可见第 6 行不可见、能滚到最后、「等待中」固定在滚动区外，标签组可单独折叠', (
    tester,
  ) async {
    await launchApp(tester);
    await settle(tester);

    // 清单视图分区：滚动区高度 = 按行高算足 5 行（4*34+32=168）；
    // 不滚动时第 5 行（视图5）底边在滚动区内，第 6 行（视图6）不可见；
    // 「等待中」固定在滚动区外。
    final savedScroll = find.byKey(const Key('sidebar-scroll-savedViews'));
    expect(savedScroll, findsOneWidget);
    final savedViewport = tester.getRect(savedScroll);
    expect(
      savedViewport.height,
      AppTokens.sidebarSectionMaxHeight(
        AppTokens.sidebarSubItemHeight,
        AppTokens.sidebarSubItemPitch,
      ),
      reason: 'UI-SHELL-18：内容区高度按行高算足 5 行（4*34+32=168）',
    );
    final viewIds = await savedViewIds();
    expect(viewIds, hasLength(8), reason: '前置：上一条测试保存了 8 个视图');
    final row5 = tester.getRect(find.byKey(Key('saved-view-${viewIds[4]}')));
    expect(
      row5.bottom,
      lessThanOrEqualTo(savedViewport.bottom),
      reason: '不滚动时第 5 行（视图5）的底边在滚动区内',
    );
    final row6 = find.byKey(Key('saved-view-${viewIds[5]}'));
    if (row6.evaluate().isEmpty) {
      expect(row6, findsNothing, reason: '第 6 行（视图6）不可见：懒构建未挂树');
    } else {
      expect(
        tester.getRect(row6).top,
        greaterThanOrEqualTo(savedViewport.bottom),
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
    final waitingBefore = tester.getRect(find.byKey(const Key('saved-view-waiting')));
    // 最后一个视图在视口外：shrinkWrap ListView 懒构建，视口外的行不挂树。
    expect(find.text('视图8'), findsNothing, reason: '最后一个视图在滚动区视口外');
    await innerScroll(
      tester,
      find.descendant(of: savedScroll, matching: find.byType(Scrollable)).first,
      -400,
    );
    expect(
      tester.getTopLeft(find.text('视图8')).dy,
      lessThan(savedViewport.bottom),
      reason: '分区内滚动后能滚到最后一个视图',
    );
    expect(
      tester.getRect(find.byKey(const Key('saved-view-waiting'))),
      waitingBefore,
      reason: '分区内滚动不动「等待中」（固定在滚动区外）',
    );

    // 标签分区：同规则（显示顺序：组、c1..c6、#在家中、#在最后，
    // 第 5 行是 c4、第 6 行是 c5）；组可单独折叠，组行本身仍是筛选入口。
    final tagsScroll = find.byKey(const Key('sidebar-scroll-tags'));
    final tagsViewport = tester.getRect(tagsScroll);
    expect(
      tagsViewport.height,
      AppTokens.sidebarSectionMaxHeight(
        AppTokens.sidebarSubItemHeight,
        AppTokens.sidebarSubItemPitch,
      ),
      reason: '标签滚动区同样按行高算足 5 行（168）',
    );
    final groupId = await tagIdOf('工作');
    final childId = await tagIdOf('c1');
    final c4Id = await tagIdOf('c4');
    final c5Id = await tagIdOf('c5');
    expect(find.byKey(Key('sidebar-tag-$childId')), findsOneWidget,
        reason: '标签滚动区在顶部：子标签可见');
    final tagRow5 = tester.getRect(find.byKey(Key('sidebar-tag-$c4Id')));
    expect(
      tagRow5.bottom,
      lessThanOrEqualTo(tagsViewport.bottom),
      reason: '不滚动时第 5 行（c4）的底边在滚动区内',
    );
    final tagRow6 = find.byKey(Key('sidebar-tag-$c5Id'));
    if (tagRow6.evaluate().isEmpty) {
      expect(tagRow6, findsNothing, reason: '第 6 行（c5）不可见：懒构建未挂树');
    } else {
      expect(
        tester.getRect(tagRow6).top,
        greaterThanOrEqualTo(tagsViewport.bottom),
        reason: '第 6 行（c5）不可见：行顶在滚动区底边之下',
      );
    }
    await tapAndWait(tester, find.byKey(Key('sidebar-tag-toggle-$groupId')));
    await settle(tester);
    expect(find.byKey(Key('sidebar-tag-$childId')), findsNothing,
        reason: '组收起后子标签隐藏');
    expect(find.byKey(Key('sidebar-tag-$groupId')), findsOneWidget,
        reason: '组行仍在');
    await tapAndWait(tester, find.byKey(Key('sidebar-tag-$groupId')));
    await settle(tester);
    expect(find.byKey(const Key('route-actions')), findsOneWidget);
    expect(find.text('标签 ×1'), findsOneWidget, reason: '点组行仍进行动对应筛选（UX-FLT-2）');
    await tapAndWait(tester, find.byKey(Key('sidebar-tag-toggle-$groupId')));
    await settle(tester);
    expect(find.byKey(Key('sidebar-tag-$childId')), findsOneWidget,
        reason: '再点恢复子标签');
    // 标签滚动区滚到最后一行（显示顺序：组、c1..c6、#在家中、#在最后）。
    await innerScroll(
      tester,
      find.descendant(of: tagsScroll, matching: find.byType(Scrollable)).first,
      -400,
    );
    await settle(tester);
    expect(
      tester.getTopLeft(find.text('#在最后')).dy,
      lessThan(tester.getRect(tagsScroll).bottom),
      reason: '标签分区能滚到最后一个',
    );
    await shot(tester, 'shell-09-section-scroll-limit');
  });

  testWidgets('UI-SHELL-9：同步状态按钮：绿点 +「仅本地」、悬停手型，点击无动作（路由、界面、库都不变）', (
    tester,
  ) async {
    await launchApp(tester);
    await settle(tester);

    // 呈现：绿点 +「仅本地」，绿点在文字左侧。
    expect(find.byKey(const Key('sync-status')), findsOneWidget);
    expect(find.byKey(const Key('sync-dot')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('sync-status')),
        matching: find.text('仅本地'),
      ),
      findsOneWidget,
    );
    expect(
      tester.getRect(find.byKey(const Key('sync-dot'))).right,
      lessThanOrEqualTo(tester.getRect(find.text('仅本地')).left),
      reason: '绿点在「仅本地」左侧',
    );

    // 按钮语义：鼠标移到 sync-status 上是手型光标。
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

    // 库基线：同步留痕表在点击前为空（无同步引擎）。
    final dbBefore = await openDb();
    final before = await dbBefore
        .customSelect('SELECT count(*) AS n FROM sync_log')
        .getSingle();
    await dbBefore.close();

    // 点击：同步通道实现之前无动作（2026-12-07 已确认），不弹提示。
    await tapAndWait(tester, find.byKey(const Key('sync-status')));
    await settle(tester);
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
    final dbAfter = await openDb();
    final after = await dbAfter
        .customSelect('SELECT count(*) AS n FROM sync_log')
        .getSingle();
    await dbAfter.close();
    expect(
      after.read<int>('n'),
      before.read<int>('n'),
      reason: '点击不写库（sync_log 行数不变）',
    );
    await shot(tester, 'shell-10-sync-status-button');
  });

  testWidgets('UI-SHELL-6 + UI-SHELL-13：右上文字键「关闭」收起详情面板，Esc 照旧可用', (
    tester,
  ) async {
    await launchApp(tester);

    await tapAndWait(tester, inList('inboxList', '给妈妈挑生日礼物'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);

    // 右上是文字键「关闭」，不再是与窗口关闭键同图的 x 图标。
    final closeKey = find.byKey(const Key('detail-panel-close'));
    expect(closeKey, findsOneWidget);
    expect(
      find.descendant(of: closeKey, matching: find.text('关闭')),
      findsOneWidget,
      reason: 'UI-SHELL-6 右上文字键「关闭」（UI-SHELL-13 文案）',
    );
    expect(
      find.descendant(of: closeKey, matching: find.byType(Icon)),
      findsNothing,
      reason: '关闭键不再用 x 图标',
    );
    await shot(tester, 'shell-11-detail-text-close');

    // 点文字键收起。
    await tapAndWait(tester, closeKey);
    await waitUntilGone(
      tester,
      find.byKey(const Key('detail-panel')),
      reason: '点「关闭」收起详情面板',
    );

    // 重开后 Esc 照旧可用。
    await tapAndWait(tester, inList('inboxList', '给妈妈挑生日礼物'));
    await tester.pump(const Duration(milliseconds: 250));
    await refocusShell(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 250));
    expect(
      find.byKey(const Key('detail-panel')),
      findsNothing,
      reason: 'Esc 照旧收起详情面板',
    );
  });

  testWidgets('UI-SHELL-16：各类条目详情的按钮变体：完成 primary、回炉到收件箱/归档/升级为行动/恢复原路 secondary、清除日程 outline、移到回收站 destructive', (
    tester,
  ) async {
    await launchApp(tester);

    // 归档方式切「手动归档」：完成后条目停在已完成，详情才有「归档」（用户路径）。
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(
      tester,
      find.byKey(const Key('settings-category-reviewArchive')),
    );
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('select-archiveMode')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('choice-archiveMode-manual')));
    await settle(tester);

    // ① 活跃行动（回复张老师…，今天 09:00）。
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    final actionId = await actionIdOf('回复张老师关于家长会的事');
    await tapAndWait(tester, find.byKey(Key('task-row-$actionId')));
    await tester.pump(const Duration(milliseconds: 250));
    expect(actionVariant(tester, '完成'), ShadButtonVariant.primary,
        reason: 'UI-SHELL-16 完成 primary');
    expect(actionVariant(tester, '清除日程'), ShadButtonVariant.outline,
        reason: 'UI-SHELL-16 清除日程 outline');
    expect(actionVariant(tester, '回炉到收件箱'), ShadButtonVariant.secondary,
        reason: 'UI-SHELL-16 回炉到收件箱 secondary（Q10 从 ghost 改来）');
    expect(
      tester.widget<ShadButton>(find.byKey(const Key('detailDelete'))).variant,
      ShadButtonVariant.destructive,
      reason: 'UI-SHELL-16 移到回收站 destructive（红底白字）',
    );
    await shot(tester, 'shell-12-variants-active-action');

    // ② 完成它（手动归档停在已完成）：已完成条目「归档」secondary。
    await tapAndWait(
      tester,
      find.descendant(
        of: find.byKey(const Key('detail-panel')),
        matching: find.text('完成'),
      ),
    );
    await waitFor(
      tester,
      find.descendant(
        of: find.byKey(const Key('detail-panel')),
        matching: find.text('归档'),
      ),
      reason: '完成后详情停在已完成态，出现「归档」',
    );
    expect(actionVariant(tester, '归档'), ShadButtonVariant.secondary,
        reason: 'UI-SHELL-16 已完成条目归档 secondary（Q10 从 primary 改来）');
    await shot(tester, 'shell-13-variants-completed');

    // ③ 循环实例：完成种子循环行动「每周复盘」（今天+3，循环 7 天），
    // 旧实例直达 archived 并派生后继（TransitionService.complete）。
    final reviewId = await actionIdOf('每周复盘');
    await tapAndWait(tester, find.byKey(Key('task-row-$reviewId')));
    await tester.pump(const Duration(milliseconds: 250));
    await tapAndWait(
      tester,
      find.descendant(
        of: find.byKey(const Key('detail-panel')),
        matching: find.text('完成'),
      ),
    );
    await waitFor(
      tester,
      find.descendant(
        of: find.byKey(const Key('detail-panel')),
        matching: find.text('恢复原路'),
      ),
      reason: '循环旧实例完成即归档，详情出现「恢复原路」',
    );
    expect(actionVariant(tester, '恢复原路'), ShadButtonVariant.secondary,
        reason: 'UI-SHELL-16 恢复原路 secondary（循环旧实例）');
    await shot(tester, 'shell-14-variants-recurring-instance');

    // ④ 活跃项目：归档（detailArchiveProject）与回炉都是 secondary。
    await tapAndWait(tester, find.byKey(const Key('nav-item-1')));
    await settle(tester);
    final db = await openDb();
    final projectRows = await db.searchItems('换新笔记本电脑');
    await db.close();
    expect(projectRows, hasLength(1), reason: '种子唯一性：换新笔记本电脑');
    await tapAndWait(tester, find.byKey(Key('project-row-${projectRows.single.id}')));
    await tester.pump(const Duration(milliseconds: 250));
    expect(
      tester
          .widget<ShadButton>(
            find.byKey(const Key('detailArchiveProject')),
          )
          .variant,
      ShadButtonVariant.secondary,
      reason: 'UI-SHELL-16 活跃项目归档 secondary',
    );
    expect(actionVariant(tester, '回炉到收件箱'), ShadButtonVariant.secondary,
        reason: 'UI-SHELL-16 项目详情回炉到收件箱 secondary');
    await shot(tester, 'shell-15-variants-project');

    // ⑤ 未来可能会：升级为行动与回炉都是 secondary。
    await tapAndWait(tester, find.byKey(const Key('nav-someday')));
    await settle(tester);
    await tapAndWait(tester, inList('somedayList', '学吉他'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(actionVariant(tester, '升级为行动'), ShadButtonVariant.secondary,
        reason: 'UI-SHELL-16 升级为行动 secondary');
    expect(actionVariant(tester, '回炉到收件箱'), ShadButtonVariant.secondary,
        reason: 'UI-SHELL-16 未来可能会详情回炉到收件箱 secondary');
    await shot(tester, 'shell-16-variants-someday');

    // ⑥ 参考资料：回炉 secondary。
    await tapAndWait(tester, find.byKey(const Key('nav-reference')));
    await settle(tester);
    await tapAndWait(tester, inList('referenceList', '证件扫描件存档'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(actionVariant(tester, '回炉到收件箱'), ShadButtonVariant.secondary,
        reason: 'UI-SHELL-16 参考资料详情回炉到收件箱 secondary');
    await shot(tester, 'shell-17-variants-reference');

    // 「恢复」（回收站条目详情）不在本测试：回收站条目行 onOpen 为空
    //（trash_page.dart），搜索范围也不含垃圾箱，回收站条目的详情面板
    // 在现源码没有用户路径可达；源码已按 secondary 实现（detail_pane.dart
    // Status.trashed 分支），取证缺口记在地图与 PR。
  });
}
