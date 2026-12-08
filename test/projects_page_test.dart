import 'dart:async';

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor, Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/tag_service.dart';
import 'package:monotask/domain/transition.dart';
import 'package:monotask/main.dart';
import 'package:monotask/ui/projects/projects_page.dart';
import 'package:monotask/ui/theme.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// 项目页取证（04-项目 / projects.md 判据 1 / 5）：列表展示、标签筛选、
/// 页内搜索无结果、无项目空态、子行动完成圈、选中项目开右栏详情与归档。
/// 纪律同 full_ui_test：tap 后 pump(100ms)，浮层 pump 300ms。
void main() {
  late AppDatabase db;
  late ValueNotifier<ThemeMode> themeMode;

  setUp(() {
    db = AppDatabase.memory();
    themeMode = ValueNotifier(ThemeMode.light);
  });

  tearDown(() async {
    db.close().catchError((_) {}).ignore();
  });

  Future<void> closeDb(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    try {
      await db.close();
    } catch (_) {}
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
  }

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MonotaskApp(db: db, themeMode: themeMode));
    await settle(tester);
  }

  Future<void> go(WidgetTester tester, String label) async {
    final idx = switch (label) {
      '行动' => 0,
      '项目' => 1,
      '收集' => 2,
      '沉淀' => 3,
      _ => 4,
    };
    await tester.tap(find.byKey(Key('nav-item-$idx')));
    await settle(tester);
  }

  Future<TaskItem> seedProject(
    String title, {
    String? note,
    int? scheduledAt,
    required int updatedAt,
  }) async {
    final p = await db.createItem(
      kind: Kind.project,
      title: title,
      note: note,
      scheduledAt: scheduledAt,
    );
    await (db.update(db.taskItems)..where((t) => t.id.equals(p.id))).write(
      TaskItemsCompanion(updatedAt: Value(updatedAt)),
    );
    return p;
  }

  Future<void> seedChild(
    String projectId,
    String title, {
    bool done = false,
    int? scheduledAt,
    required int updatedAt,
  }) async {
    final c = await db.createItem(
      kind: Kind.action,
      title: title,
      parentID: projectId,
      scheduledAt: scheduledAt,
    );
    if (done) {
      await TransitionService(db).complete(c.id);
    }
    await (db.update(db.taskItems)..where((t) => t.id.equals(c.id))).write(
      TaskItemsCompanion(updatedAt: Value(updatedAt)),
    );
  }

  int at(int dayOffset, int h, int m) {
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day + dayOffset, h, m);
    return day.millisecondsSinceEpoch;
  }

  /// 今天 20:00（04 p00「今天 20:00」chip）。
  int todayEvening() => at(0, 20, 0);

  /// 固定远期日期（2027-03-01 09:00）：scheduleLabel 渲染为「2027年3月1日」，
  /// 不随运行日漂移（golden / 测试两用）。
  int farDate() => DateTime(2027, 3, 1, 9).millisecondsSinceEpoch;

  testWidgets('判据1：项目列表展示全部活跃项目，行内进度与预计 / 标签元信息', (tester) async {
    final p1 = await seedProject(
      '装修书房',
      scheduledAt: farDate(),
      updatedAt: at(0, 10, 0),
    );
    await seedProject('季度税务申报', updatedAt: at(-1, 10, 0));
    final tag = await TagService(db).createTag(name: '在家中');
    await TagService(db).attachTags(p1.id, [tag.id]);
    for (var i = 0; i < 5; i++) {
      await seedChild(p1.id, '已完成子行动 $i', done: true, updatedAt: at(0, 9, i));
    }
    await seedChild(
      p1.id,
      '采购显示器支架',
      scheduledAt: todayEvening(),
      updatedAt: at(0, 8, 30),
    );

    await pumpApp(tester);
    await go(tester, '项目');
    await tester.pumpAndSettle();

    expect(find.text('装修书房'), findsWidgets, reason: '列表行 + 详情卡标题');
    expect(find.text('季度税务申报'), findsOneWidget);
    expect(find.text('5/6'), findsOneWidget, reason: '行内 N/M 计数');
    expect(
      find.textContaining('预计 ${_shortDate(farDate())}'),
      findsWidgets,
      reason: '行元信息与详情卡头部都带预计日期',
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('projectList')),
        matching: find.textContaining('#在家中'),
      ),
      findsOneWidget,
      reason: '行元信息带首个标签',
    );
    await closeDb(tester);
  });

  testWidgets('搜索项目无结果给空态，关键词命中恢复列表（04-搜索无结果）', (tester) async {
    await seedProject('装修书房', updatedAt: at(0, 10, 0));
    await pumpApp(tester);
    await go(tester, '项目');

    await tester.enterText(
      find.byKey(const Key('search-input-projectSearch')),
      '装修',
    );
    await settle(tester);
    expect(find.text('装修书房'), findsWidgets);

    await tester.enterText(
      find.byKey(const Key('search-input-projectSearch')),
      'NAS',
    );
    await settle(tester);
    expect(find.byKey(const Key('state-search-empty')), findsOneWidget);
    expect(find.text('没有匹配的项目'), findsOneWidget);
    expect(find.text('换个关键词试试'), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('无项目给空态与新建引导（04-无项目）', (tester) async {
    await pumpApp(tester);
    await go(tester, '项目');

    expect(find.byKey(const Key('state-empty')), findsOneWidget);
    expect(find.text('还没有项目'), findsOneWidget);
    expect(find.text('在判断中选择「项目」，或点击右上角新建'), findsOneWidget);
    expect(find.byKey(const Key('newProjectEmpty')), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('判据5：项目打标签后按标签筛选命中', (tester) async {
    final tagged = await seedProject('装修书房', updatedAt: at(0, 10, 0));
    await seedProject('季度税务申报', updatedAt: at(-1, 10, 0));
    final tag = await TagService(db).createTag(name: '在家中');
    await TagService(db).attachTags(tagged.id, [tag.id]);

    await pumpApp(tester);
    await go(tester, '项目');
    expect(find.text('季度税务申报'), findsOneWidget);

    // UI-PRJ-2 / UI-FLT-1：项目页标签筛选是行动页同款下拉，先点开面板再选项。
    await tester.tap(find.byKey(const Key('tab-projTagFilter')));
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);
    await tester.tap(find.byKey(Key('projTagFilter-${tag.id}')));
    await settle(tester);
    expect(find.text('装修书房'), findsWidgets);
    expect(
      find.descendant(
        of: find.byKey(const Key('projectList')),
        matching: find.text('季度税务申报'),
      ),
      findsNothing,
      reason: '筛选后未打标签的项目不再列出',
    );
    expect(find.text('标签 ×1'), findsOneWidget, reason: '筛选中下拉 tab 显「标签 ×1」');

    // 「全部」清除：直接点「全部」tab（面板已收起）。
    await tester.tap(find.byKey(const Key('tab-projTagFilter-all')));
    await settle(tester);
    expect(find.text('季度税务申报'), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('子行动完成圈：乐观完成态不写库、窗口内点圈撤销、过窗口提交后计数与进度更新', (tester) async {
    // 手动归档：提交后停在 completed（默认 auto 会把完成子行动转归档）。
    await db.metaSet('archiveMode', 'manual');
    final p1 = await seedProject('装修书房', updatedAt: at(0, 10, 0));
    await seedChild(p1.id, '确定书桌位置与尺寸', updatedAt: at(0, 9, 0));

    await pumpApp(tester);
    await go(tester, '项目');
    await tester.tap(find.byKey(Key('project-row-${p1.id}')));
    await settle(tester);
    expect(find.text('0 / 1 已完成'), findsOneWidget);

    final child = (await db.searchItems('确定书桌位置与尺寸')).single;
    final dot = find.byKey(Key('complete-child-${child.id}'));

    // 关闭档完成：进撤销窗口，只改界面不写库（AC-PRJ-7 乐观完成态）。
    await tester.tap(dot);
    await settle(tester);
    expect(
      find.descendant(
        of: find.byKey(const Key('projectChildren')),
        matching: find.text('确定书桌位置与尺寸'),
      ),
      findsOneWidget,
      reason: '乐观完成态行留在列表',
    );
    expect(find.text('0 / 1 已完成'), findsOneWidget, reason: '计数跟随数据库，提交点前不变');
    expect((await db.taskItemById(child.id))!.status, Status.active);

    // 窗口内再点圈 = 撤销（丢弃）：行回未完成，仍无写入。
    await tester.tap(dot);
    await settle(tester);
    expect((await db.taskItemById(child.id))!.status, Status.active);

    // 再点圈不撤销：pump 过 3 秒窗口到提交点，落库 completed、计数加一、
    // 行离场（显示已完成关闭，已结清不回列表）。
    await tester.tap(dot);
    await tester.pump(const Duration(milliseconds: 3400));
    await settle(tester);
    expect((await db.taskItemById(child.id))!.status, Status.completed);
    expect(find.text('1 / 1 已完成'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('projectChildren')),
        matching: find.text('确定书桌位置与尺寸'),
      ),
      findsNothing,
      reason: '提交后已结清离场',
    );
    await closeDb(tester);
  });

  testWidgets('选中项目打开右栏详情，归档后项目离开列表', (tester) async {
    final p1 = await seedProject('装修书房', updatedAt: at(0, 10, 0));
    await pumpApp(tester);
    await go(tester, '项目');

    expect(
      find.byKey(const Key('projectDetail')),
      findsOneWidget,
      reason: '首项目默认选中，子行动卡可见',
    );
    expect(find.text('装修书房'), findsWidgets);

    await tester.tap(find.byKey(Key('project-row-${p1.id}')));
    // 右栏详情 200ms 宽度动画 + 详情流首帧：全部落地后再断言按钮。
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    expect(find.byKey(const Key('detailArchiveProject')), findsOneWidget);

    await tester.tap(find.byKey(const Key('detailArchiveProject')));
    await settle(tester);
    final archived = await db.taskItemById(p1.id);
    expect(archived!.status, Status.archived);
    expect(
      find.byKey(const Key('state-empty')),
      findsOneWidget,
      reason: '唯一项目归档后列表空',
    );
    await closeDb(tester);
  });

  testWidgets(
    'UI-PRJ-10：minimal（≤900）详情整页替换列表（返回项目 + 新建项目）；compact（1024）仍是双栏',
    (tester) async {
      final p = await seedProject('装修书房', updatedAt: at(0, 10, 0));
      await seedChild(p.id, '确定书桌位置与尺寸', updatedAt: at(-1, 9, 0));

      // minimal：列表仍在，点项目行 → 整页详情替换列表。
      await pumpApp(tester, size: const Size(800, 560));
      await go(tester, '项目');
      await settle(tester);
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('projectList')),
          matching: find.text('装修书房'),
        ),
      );
      await settle(tester);
      await settle(tester);
      expect(find.byKey(const Key('backToProjects')), findsOneWidget);
      expect(find.byKey(const Key('newProject')), findsOneWidget);
      expect(find.byKey(const Key('projectList')), findsNothing);
      expect(find.byKey(const Key('projectDetail')), findsOneWidget);
      expect(find.text('装修书房'), findsOneWidget);

      // compact（901–1200）：双栏（列表 + 子行动卡），无整页详情。
      tester.view.physicalSize = const Size(1024, 700);
      await tester.pumpAndSettle(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('projectList')), findsOneWidget);
      expect(find.byKey(const Key('backToProjects')), findsNothing);
      expect(find.byKey(const Key('projectDetail')), findsOneWidget);
      await closeDb(tester);
    },
  );

  testWidgets('#87：标签筛选 Future 在页面销毁后返回，不抛 setState-after-dispose', (
    tester,
  ) async {
    // 本用例自建门控库；先关掉 setUp 的库，避免 drift 多实例警告。
    await db.close();
    final gate = _Gate();
    final gatedDb = AppDatabase(NativeDatabase.memory().interceptWith(gate));
    final tag = await TagService(gatedDb).createTag(name: '在家中');

    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ShadApp(
        theme: appThemeLight,
        home: ProjectsPage(db: gatedDb, onOpenDetail: (_) {}),
      ),
    );
    await settle(tester);

    // 门开着先展开筛选面板，等 watchTags 首帧落地。
    await tester.tap(find.byKey(const Key('tab-projTagFilter')));
    await tester.pump(const Duration(milliseconds: 300));
    await settle(tester);
    expect(find.byKey(Key('projTagFilter-${tag.id}')), findsOneWidget);

    // 关门：filterTagIDs 的 tagById 查询已执行，结果被门拦住，Future 挂起。
    gate.completer = Completer<void>();
    await tester.tap(find.byKey(Key('projTagFilter-${tag.id}')));
    await settle(tester);

    // Future 未返回时移除页面，dispose 先于 await 续体。
    await tester.pumpWidget(const SizedBox.shrink());

    // 放行 Future：改前 setState-after-dispose 抛 FlutterError，改后无事。
    gate.completer!.complete();
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    // 关库纪律同 closeDb：先 pump 一天清掉 drift 流移除计时器，FakeAsync
    // 下计时器不自行前进，直接 close 会死等。
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    await gatedDb.close();
  });
}

/// 与页面同款 MM-dd（预计元信息断言用）。
String _shortDate(int millis) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  return '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// 门控 executor（#87 时序构造）：completer 非空时，runSelect 在底层查询
/// 完成后先挂起，等 completer 放行才交回结果，让页面 await 的 Future
/// 在测试里可控。
class _Gate extends QueryInterceptor {
  Completer<void>? completer;

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final rows = await executor.runSelect(statement, args);
    final c = completer;
    if (c != null && !c.isCompleted) await c.future;
    return rows;
  }
}
