// Windows 桌面端筛选器取证（P12 剩余规格缺口工作包）。
// 覆盖判据：AC-FLT-5 / UI-FLT-6（「显示已完成」开启出「已完成」组，completed 与
// archived 都进组且按完成时间倒序）、AC-FLT-6（开关与项目子行动列表联动）、
// AC-FLT-7 / UX-FLT-7 / UI-FLT-5（开关跨重启记忆、行动与项目读同一个值、轨道 38x22）。
// 其余筛选判据（标签筛选、清单视图）的配方见地图 features/filters.md，尚未落地。
// 运行：.trae\skills\verify-monotask-windows\scripts\verify.ps1 drive -Module filters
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

  Future<void> newActionViaHeader(WidgetTester tester, String title) async {
    await tapAndWait(tester, find.byKey(const Key('newAction')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('newAction-input')), title);
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('newAction-confirm')));
    await settle(tester);
    expect(inList('actionList', title), findsOneWidget, reason: '新行动落「以后」组');
  }

  /// 设置页两栏布局：先点分类「回顾与归档」，再开「归档方式」下拉选「手动归档」。
  Future<void> pickManualArchive(WidgetTester tester) async {
    await tapAndWait(tester, find.byKey(const Key('nav-item-4')));
    await settle(tester);
    expect(find.byKey(const Key('route-settings')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('settings-category-reviewArchive')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('select-archiveMode')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('choice-archiveMode-manual')));
    await settle(tester);
  }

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
    expect(inList('actionList', '续订域名'), findsOneWidget);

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
}
