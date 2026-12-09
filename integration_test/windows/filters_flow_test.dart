// Windows 桌面端筛选器取证（P12 剩余规格缺口工作包）。
// 覆盖判据：AC-FLT-5 / UI-FLT-6（「显示已完成」开启出「已完成」组，completed 与
// archived 都进组且按完成时间倒序）、AC-FLT-6（开关与项目子行动列表联动）、
// AC-FLT-7 / UX-FLT-7 / UI-FLT-5（开关跨重启记忆、行动与项目读同一个值、轨道 38x22）、
// UX-FLT-5 / UI-FLT-7 / UI-FLT-2 / UI-SHELL-2（侧栏「清单视图」分区常显内置「等待中」）、
// AC-FLT-2 / UX-FLT-4（清单视图保存范围，切走再切回恢复）、AC-FLT-4（清空等待后内置项计数 0）、
// UI-FLT-1 / UI-PRJ-2（标签下拉面板选中项高亮，项目页与行动页共用同款下拉控件）。
// 运行：.trae\skills\verify-monotask-windows\scripts\verify.ps1 drive -Module filters
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/ui/tokens.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'harness.dart';

void main() {
  windowsBinding();

  Future<void> goActions(WidgetTester tester) async {
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    expect(find.byKey(const Key('route-actions')), findsOneWidget);
  }

  Future<void> goProjects(WidgetTester tester) async {
    await tapAndWait(tester, find.byKey(const Key('nav-item-1')));
    await settle(tester);
    expect(find.byKey(const Key('route-projects')), findsOneWidget);
  }

  Future<void> switchShowCompleted(WidgetTester tester) async {
    await tapAndWait(tester, find.byKey(const Key('switch-showCompleted')));
    await settle(tester);
  }

  bool switchValue(WidgetTester tester) => tester
      .widget<ShadSwitch>(find.byKey(const Key('switch-showCompleted')))
      .value;

  Future<String?> metaFlag() async {
    final db = await openDb();
    final v = await db.metaGet('showCompleted');
    await db.close();
    return v;
  }

  Future<String> idOf(String title, Kind kind) async {
    final db = await openDb();
    final rows = await db.searchItems(title, kind: kind);
    await db.close();
    expect(rows, hasLength(1), reason: '种子唯一性：$title');
    return rows.single.id;
  }

  Future<String> pollStatus(String id, String want) async {
    var status = '';
    for (var i = 0; i < 25; i++) {
      final db = await openDb();
      final row = await db.taskItemById(id);
      await db.close();
      status = row!.status.name;
      if (status == want) break;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return status;
  }

  /// 经页头新建一条行动并确认它落在行动列表（「以后」段）。
  /// 主列表是 ListView.builder，行按需构建：目标行在可视区加缓存区之外时还没造出来，
  /// 直接断言是 0 行（issue #119 的确定复现）。先在 actionList 的 Scrollable 里
  /// 滚到目标行出现再断言；行还没从库里流出来时（写库偶发超过 300ms）这个循环
  /// 同时是有界等待：50 次 × 100ms。
  Future<void> newActionViaHeader(WidgetTester tester, String title) async {
    await tapAndWait(tester, find.byKey(const Key('newAction')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('newAction-input')), title);
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('newAction-confirm')));
    await settle(tester);
    await tester.scrollUntilVisible(
      inList('actionList', title),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('actionList')),
            matching: find.byType(Scrollable),
          )
          .first,
      duration: const Duration(milliseconds: 100),
    );
    expect(inList('actionList', title), findsOneWidget, reason: '新行动落「以后」组');
  }

  /// 设置页两栏布局：先点分类「回顾与归档」，再开「归档方式」下拉选「手动归档」。
  Future<void> pickManualArchive(WidgetTester tester) async {
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    expect(find.byKey(const Key('route-settings')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('settings-category-reviewArchive')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('select-archiveMode')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('choice-archiveMode-manual')));
    await settle(tester);
  }

  /// 经设置页「标签管理」造一个标签（用户路径），返回 tagId。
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

  testWidgets('UX-FLT-5 + UI-FLT-7 + UI-FLT-2 + UI-SHELL-2：侧栏「清单视图」分区常显内置「等待中」，无保存视图时只有它，点击切到等待中范围且页面标题仍「行动」', (
    tester,
  ) async {
    await launchApp(tester);
    // 默认落在收集页：分区常显，新库没有保存视图，分区里只有内置项。
    expect(find.text('清单视图'), findsOneWidget);
    final builtIn = find.byKey(const Key('saved-view-waiting'));
    expect(builtIn, findsOneWidget);
    expect(
      find.descendant(of: builtIn, matching: find.text('1')),
      findsOneWidget,
      reason: '内置项计数 = 等待中条数（种子 1 条）',
    );

    // 点击：切到等待中范围，页面停留行动、标题仍「行动」。
    await tapAndWait(tester, builtIn);
    await settle(tester);
    expect(find.byKey(const Key('route-actions')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('page-title'))).data,
      '行动',
      reason: 'UX-FLT-5 页面停留在行动，标题仍「行动」',
    );
    expect(find.byKey(const Key('waitingList')), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const Key('waitingList')), matching: find.text('等待中')),
      findsNothing,
      reason: '等待视图没有分组标题（UI-ACT-4）',
    );
    expect(find.byKey(const Key('actionList')), findsNothing);
    await shot(tester, 'filters-05-sidebar-waiting-view');

    // 内置项当前视图选中态（UI-FLT-2：底 accentSoft、字 accent）。
    // 选中底画在 SidebarHoverTile 的 Container 上，字色随 selected 切 accent。
    final colors = routeColors(tester, 'actions');
    final tile = tester.widget<Container>(
      find.descendant(of: builtIn, matching: find.byType(Container)).first,
    );
    expect(
      (tile.decoration as BoxDecoration).color,
      colors.accent,
      reason: 'UI-FLT-2 当前视图底 accentSoft',
    );
    expect(
      tester
          .widget<Text>(
            find.descendant(of: builtIn, matching: find.text('等待中')),
          )
          .style!
          .color,
      colors.primary,
      reason: 'UI-FLT-2 当前视图字 accent',
    );
  });

  testWidgets('AC-FLT-5 + UI-FLT-6：显示已完成开启出「已完成」组，completed 与 archived 都进组且按完成时间倒序', (
    tester,
  ) async {
    await launchApp(tester);

    // 先切手动归档：完成的行动停在 completed（验证 completed 也进组）；
    // 种子里的归档条目（archived）同组可见。
    await pickManualArchive(tester);
    final db0 = await openDb();
    final mode = await db0.metaGet('archiveMode');
    await db0.close();
    expect(mode, 'manual', reason: '前置：手动归档，完成的行动停在 completed');

    await goActions(tester);
    await switchShowCompleted(tester);
    expect(await metaFlag(), '1', reason: '开关即时持久化');

    await newActionViaHeader(tester, '开启档甲');
    final idA = await idOf('开启档甲', Kind.action);
    await tester.ensureVisible(find.byKey(Key('task-row-$idA')));
    await tester.pump(const Duration(milliseconds: 300));
    await tapAndWait(
      tester,
      find.descendant(
        of: find.byKey(Key('task-row-$idA')),
        matching: find.byKey(const Key('completeDot')),
      ),
    );
    expect(await pollStatus(idA, 'completed'), 'completed',
        reason: '开启档完成立即写库，手动归档停在 completed');

    await newActionViaHeader(tester, '开启档乙');
    final idB = await idOf('开启档乙', Kind.action);
    await tester.ensureVisible(find.byKey(Key('task-row-$idB')));
    await tester.pump(const Duration(milliseconds: 300));
    await tapAndWait(
      tester,
      find.descendant(
        of: find.byKey(Key('task-row-$idB')),
        matching: find.byKey(const Key('completeDot')),
      ),
    );
    expect(await pollStatus(idB, 'completed'), 'completed');
    await settle(tester);

    // 「已完成」组在列表底部：completed 两条 + 种子 archived 两条。
    expect(find.byKey(const Key('group-completed')), findsOneWidget);
    expect(find.text('已完成'), findsOneWidget);
    expect(inList('actionList', '开启档甲'), findsOneWidget);
    expect(inList('actionList', '开启档乙'), findsOneWidget);
    expect(inList('actionList', '预约年度体检'), findsOneWidget);
    // 按完成时间倒序：乙（最后完成）→ 甲 → 种子归档（启动时归档）。
    double dyOf(Finder f) => tester.getTopLeft(f).dy;
    expect(
      dyOf(inList('actionList', '开启档乙')),
      lessThan(dyOf(inList('actionList', '开启档甲'))),
      reason: 'AC-FLT-5 完成时间倒序：后完成的在上',
    );
    expect(
      dyOf(inList('actionList', '开启档甲')),
      lessThan(dyOf(inList('actionList', '预约年度体检'))),
      reason: 'completed 条目在启动时归档的 archived 条目之上',
    );
    // 续订域名是已完成组最后一行，列表懒构建时可能还没造出来：滚到底再断言。
    await tester.drag(find.byKey(const Key('actionList')), const Offset(0, -600));
    await settle(tester);
    expect(inList('actionList', '续订域名'), findsOneWidget);

    // 行样式同 UI-ACT-6：完成圈 success 绿底白勾、标题 textFaint 无删除线。
    final colors = routeColors(tester, 'actions');
    final circle = tester.widget<Container>(
      find.descendant(
        of: find.byKey(Key('task-row-$idA')),
        matching: find.byKey(const Key('completeDotCircle')),
      ),
    );
    expect(
      (circle.decoration as BoxDecoration).color,
      colors.custom['success'],
      reason: 'UI-FLT-6 完成圈 success 绿',
    );
    final title = tester.widget<Text>(
      find.descendant(of: find.byKey(Key('task-row-$idA')), matching: find.text('开启档甲')),
    );
    expect(
      title.style!.color,
      colors.custom['textFaint'],
      reason: 'UI-FLT-6 标题 textFaint',
    );
    expect(title.style!.decoration, isNot(TextDecoration.lineThrough),
        reason: 'UI-FLT-6 不加删除线');
    await shot(tester, 'filters-01-completed-group');
  });

  testWidgets('AC-FLT-6：开关开着项目已完成子行动显示，关闭后子行动只剩未完成、行动「已完成」组消失', (
    tester,
  ) async {
    await launchApp(tester);

    // 前一条测试留下的状态：手动归档、开关开、「开启档甲/乙」在「已完成」组。
    await goActions(tester);
    expect(find.byKey(const Key('group-completed')), findsOneWidget,
        reason: '前置延续：开关开着，组在');

    await goProjects(tester);
    final laptopId = await idOf('换新笔记本电脑', Kind.project);
    await tapAndWait(tester, find.byKey(Key('project-row-$laptopId')));
    await settle(tester);

    // 完成一条子行动（手动归档停 completed），开关开着时灰显列出。
    final childId = await idOf('等促销下单', Kind.action);
    await tester.ensureVisible(find.byKey(Key('complete-child-$childId')));
    await tester.pump(const Duration(milliseconds: 300));
    await tapAndWait(tester, find.byKey(Key('complete-child-$childId')));
    expect(await pollStatus(childId, 'completed'), 'completed');
    await waitFor(
      tester,
      inList('projectChildren', '等促销下单'),
      reason: '开关开着：已完成子行动显示在子行动列表',
    );
    expect(find.text('1 / 3 已完成'), findsOneWidget);
    await shot(tester, 'filters-02-project-children-on');

    // 关闭开关：项目只剩未完成子行动。
    await switchShowCompleted(tester);
    expect(switchValue(tester), isFalse);
    await waitUntilGone(
      tester,
      inList('projectChildren', '等促销下单'),
      reason: 'AC-FLT-6 关闭后项目隐藏已完成子行动',
    );

    // 行动页的「已完成」组同时消失（同一个值）。
    await goActions(tester);
    await settle(tester);
    expect(find.byKey(const Key('group-completed')), findsNothing,
        reason: 'AC-FLT-6 关闭后行动「已完成」组消失');
    expect(inList('actionList', '开启档甲'), findsNothing);

    // 重新打开：项目子行动恢复显示。
    await goProjects(tester);
    await tapAndWait(tester, find.byKey(Key('project-row-$laptopId')));
    await settle(tester);
    await switchShowCompleted(tester);
    await waitFor(
      tester,
      inList('projectChildren', '等促销下单'),
      reason: '重新开启后已完成子行动回到列表',
    );
    await shot(tester, 'filters-03-project-children-on-again');
  });

  testWidgets('AC-FLT-7 + UX-FLT-7 + UI-FLT-5：跨重启记忆，行动与项目读到同一个值，开关轨道 38x22', (
    tester,
  ) async {
    // 重新启动（上一条测试把开关留成开）：行动页读到上次的值。
    await launchApp(tester);
    expect(await metaFlag(), '1', reason: 'AC-FLT-7 关闭应用重新打开，设置保持');
    await goActions(tester);
    expect(switchValue(tester), isTrue, reason: '重启后行动页开关为开');
    expect(find.text('显示已完成'), findsOneWidget);

    // 轨道 38x22（UI-FLT-5，ShadSwitch 规格，主题单点）。
    final size = tester.getSize(find.byKey(const Key('switch-showCompleted')));
    expect(size.width, AppTokens.switchTrackWidth);
    expect(size.height, AppTokens.switchTrackHeight);

    // 项目页读到同一个值；在一处切换，另一处读到新值。
    await goProjects(tester);
    expect(switchValue(tester), isTrue, reason: '行动与项目读到同一个值');
    expect(find.text('显示已完成'), findsOneWidget);
    await switchShowCompleted(tester);
    expect(await metaFlag(), '0', reason: '切换即时持久化');

    await goActions(tester);
    expect(switchValue(tester), isFalse, reason: '项目页切的，行动页读到关闭');
    await shot(tester, 'filters-04-switch-off-actions');
  });

  testWidgets('AC-FLT-2 + UX-FLT-3 + UX-FLT-4：清单视图记录范围，等待范围保存后切走再切回范围恢复', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);

    // 经侧栏内置项切到等待范围（UI-FLT-2 入口），保存为清单视图。
    await tapAndWait(tester, find.byKey(const Key('saved-view-waiting')));
    await settle(tester);
    expect(find.byKey(const Key('waitingList')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('outline-action-saveView')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('saveView-input')), '晨间等待');
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('saveView-confirm')));
    await settle(tester);

    // 保存后直接落到该视图：范围仍是等待中；库侧 scope = waiting。
    expect(find.byKey(const Key('waitingList')), findsOneWidget);
    final db0 = await openDb();
    final raw = await db0.metaGet('savedViews');
    await db0.close();
    final decoded = (jsonDecode(raw!) as List)
        .map((e) => e as Map<String, Object?>)
        .toList();
    final saved = decoded.singleWhere((v) => v['name'] == '晨间等待');
    expect(saved['scope'], 'waiting', reason: 'AC-FLT-2 视图记录保存时的范围');
    final viewId = saved['id'] as String;

    // 切走：回行动范围（页内 tab 已取消，UX-FLT-5 唯一入口是侧栏；回行动范围点一级项）。
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    expect(find.byKey(const Key('actionList')), findsOneWidget);
    expect(find.byKey(const Key('waitingList')), findsNothing);

    // 一键切回：范围恢复为保存时的等待中。
    await tapAndWait(tester, find.byKey(Key('saved-view-$viewId')));
    await settle(tester);
    expect(find.byKey(const Key('waitingList')), findsOneWidget);
    expect(find.byKey(const Key('actionList')), findsNothing);
    await shot(tester, 'filters-06-saved-view-scope-restored');
  });

  testWidgets('AC-FLT-4 + UI-FLT-7：清空等待中后侧栏内置「等待中」项仍在、计数 0', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);

    // 在等待范围内多选清空（种子唯一等待条目，进入即全选）。
    await tapAndWait(tester, find.byKey(const Key('saved-view-waiting')));
    await settle(tester);
    expect(find.byKey(const Key('waitingList')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('outline-action-multi')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('batch-delete')));
    await settle(tester);
    // 「删除所选」先出确认对话框（UI-SHELL-15）。
    await tapAndWait(tester, find.byKey(const Key('batchDeleteConfirm-confirm')));
    await settle(tester);

    // 内置项仍在，计数变 0；等待条目已清空（空列表在「今天没有已结清条目」时
    // 渲染空态而非列表，见地图 UI-FLT-9 Gotchas，以行消失判断）。
    final builtIn = find.byKey(const Key('saved-view-waiting'));
    expect(builtIn, findsOneWidget, reason: 'AC-FLT-4 清空后「等待中」视图仍存在');
    await waitFor(
      tester,
      find.descendant(of: builtIn, matching: find.text('0')),
      reason: 'UI-FLT-7 计数 0',
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('route-actions')),
        matching: find.text('等装修队回报价单'),
      ),
      findsNothing,
    );
    await shot(tester, 'filters-07-waiting-empty-count-0');
  });

  testWidgets('UI-FLT-1 + UI-PRJ-2：下拉面板选中项高亮为次级样式，项目页与行动页共用同款下拉控件', (
    tester,
  ) async {
    await launchApp(tester);

    // 前置：设置页造标签「在家中」，挂到项目「换新笔记本电脑」。
    final tagId = await createTagViaSettings(tester, '在家中');
    await tapAndWait(tester, find.byKey(const Key('nav-item-1')));
    await settle(tester);
    final laptopId = await idOf('换新笔记本电脑', Kind.project);
    await tapAndWait(tester, find.byKey(Key('project-row-$laptopId')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('detailTagsEdit')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(Key('tagOption-$tagId')));
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('tagPickerConfirm')));
    await settle(tester);

    // 项目页筛选行：与行动页同款下拉（tab-projTagFilter + projTagFilterMenu）。
    expect(find.byKey(const Key('tab-projTagFilter')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('tab-projTagFilter')));
    await settle(tester);
    expect(find.byKey(const Key('projTagFilterMenu')), findsOneWidget);
    // 选中项高亮：未选时行是 ghost，点选后面板里该行变次级样式。
    expect(
      tester
          .widget<ShadButton>(find.byKey(Key('projTagFilter-$tagId')))
          .variant,
      ShadButtonVariant.ghost,
      reason: 'UI-FLT-1 未选中行为 ghost',
    );
    await tapAndWait(tester, find.byKey(Key('projTagFilter-$tagId')));
    await settle(tester);
    expect(find.text('标签 ×1'), findsOneWidget);
    expect(
      inList('projectList', '换新笔记本电脑'),
      findsOneWidget,
      reason: '按标签筛选命中挂标签的项目',
    );
    await tapAndWait(tester, find.byKey(const Key('tab-projTagFilter')));
    await settle(tester);
    expect(
      tester
          .widget<ShadButton>(find.byKey(Key('projTagFilter-$tagId')))
          .variant,
      ShadButtonVariant.secondary,
      reason: 'UI-FLT-1 面板选中项高亮（次级样式）',
    );
    await shot(tester, 'filters-08-proj-dropdown-selected');
    await tapAndWait(tester, find.byKey(const Key('tab-projTagFilter-all')));
    await settle(tester);

    // 行动页：同一控件（tagFilterMenu），选中项同样高亮。
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('tab-tagFilter')));
    await settle(tester);
    expect(find.byKey(const Key('tagFilterMenu')), findsOneWidget);
    await tapAndWait(tester, find.byKey(Key('tagFilter-$tagId')));
    await settle(tester);
    expect(find.text('标签 ×1'), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('tab-tagFilter')));
    await settle(tester);
    expect(
      tester
          .widget<ShadButton>(find.byKey(Key('tagFilter-$tagId')))
          .variant,
      ShadButtonVariant.secondary,
      reason: 'UI-FLT-1 行动页面板选中项高亮',
    );
    await shot(tester, 'filters-09-actions-dropdown-selected');
  });
}
