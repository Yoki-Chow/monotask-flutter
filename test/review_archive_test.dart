import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/transition.dart';
import 'package:monotask/main.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadButton;

/// 回顾与归档取证（09-回顾 / 11-归档 / review.md 判据 3、archive.md 判据 2/3/4/5）：
/// 四节翻阅与一键升级、完成回顾摘要、月度时间线、检索分组、排序持久化、
/// 多选批量恢复、懒加载。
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

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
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

  Future<void> openReview(WidgetTester tester) async {
    await go(tester, '沉淀');
    await tester.tap(find.byKey(const Key('startReview')));
    await settle(tester);
  }

  Future<void> openArchive(WidgetTester tester) async {
    await go(tester, '沉淀');
    await tester.tap(find.byKey(const Key('boxArchive')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('openArchivePage')));
    await settle(tester);
  }

  int at(int dayOffset, int h, int m) {
    final now = DateTime.now();
    return DateTime(
      now.year,
      now.month,
      now.day + dayOffset,
      h,
      m,
    ).millisecondsSinceEpoch;
  }

  Future<TaskItem> seedItem(
    Kind kind,
    String title, {
    String? note,
    int? scheduledAt,
    String? parentID,
    required int updatedAt,
  }) async {
    final item = await db.createItem(
      kind: kind,
      title: title,
      note: note,
      scheduledAt: scheduledAt,
      parentID: parentID,
    );
    await (db.update(db.taskItems)..where((t) => t.id.equals(item.id))).write(
      TaskItemsCompanion(updatedAt: Value(updatedAt)),
    );
    return item;
  }

  Future<void> archive(TaskItem item) async {
    await TransitionService(db).complete(item.id);
    await TransitionService(db).archive(item.id);
  }

  testWidgets('review 判据3：四节翻阅，someday 一键升级为行动 / 回炉，完成回顾出摘要', (
    tester,
  ) async {
    final today = await seedItem(
      Kind.action,
      '预约牙医复诊',
      scheduledAt: at(0, 17, 30),
      updatedAt: at(0, 8, 0),
    );
    await seedItem(Kind.waiting, '等物业回复停车位申请', updatedAt: at(-3, 9, 0));
    final project = await seedItem(Kind.project, '装修书房', updatedAt: at(-1, 9, 0));
    final s1 = await seedItem(Kind.someday, '学一遍 Figma 组件进阶用法', updatedAt: at(0, 7, 0));
    final s2 = await seedItem(Kind.someday, '用 NAS 跑 Home Assistant', updatedAt: at(-1, 7, 0));

    await pumpApp(tester);
    await openReview(tester);

    expect(find.text('今日行动'), findsOneWidget);
    expect(find.text('预约牙医复诊'), findsOneWidget);
    expect(find.textContaining('装修书房'), findsOneWidget, reason: '项目进度节');
    expect(find.text('学一遍 Figma 组件进阶用法'), findsOneWidget);

    // 翻阅四节（点节头计进度）。限定在回顾页路由内：侧栏清单视图分区
    // （UI-FLT-2，P12 起）也有「等待中」文案，不限定会命中两处。
    final reviewRoute = find.byKey(const Key('route-review'));
    for (final title in ['今日行动', '等待中', '项目进度', '未来可能会 · 一键升级']) {
      await tester.tap(find.descendant(of: reviewRoute, matching: find.text(title)));
      await tester.pump();
    }
    expect(find.text('本次已翻阅 4 / 4 节'), findsOneWidget);

    // 一键升级为行动（review.md 判据 3）
    await tester.tap(find.byKey(Key('review-upgrade-action-${s1.id}')));
    await settle(tester);
    final upgraded = await db.taskItemById(s1.id);
    expect(upgraded!.kind, Kind.action);
    expect(upgraded.status, Status.active);

    // 回炉（与升级是两个出口）
    await tester.tap(find.byKey(Key('review-recycle-${s2.id}')));
    await settle(tester);
    final recycled = await db.taskItemById(s2.id);
    expect(recycled!.kind, Kind.inbox);

    // 完成今日行动
    await tester.tap(find.byKey(Key('review-complete-${today.id}')));
    await settle(tester);

    await tester.tap(find.byKey(const Key('finishReview')));
    await settle(tester);
    expect(find.text('本次回顾完成'), findsOneWidget);
    expect(find.textContaining('升级 1 条未来可能会'), findsOneWidget,
        reason: '回炉不计入升级数');
    expect(find.textContaining('完成 1 条今日行动'), findsOneWidget);
    expect(
      (await db.taskItemById(project.id))!.status,
      Status.active,
      reason: '回顾操作不动项目',
    );

    await tester.tap(find.byKey(const Key('closeReview')));
    await settle(tester);
    expect(await db.metaGet('reviewLastAt'), isNotNull, reason: '上次回顾时间落库');
    await closeDb(tester);
  });

  testWidgets('review 无内容：空态与完成按钮置灰（09-无内容）', (tester) async {
    await pumpApp(tester);
    await openReview(tester);
    expect(find.text('各盒子暂无内容可回顾'), findsOneWidget);
    final btn = tester.widget<ShadButton>(find.byKey(const Key('finishReview')));
    expect(btn.onPressed, isNull, reason: '完成回顾置灰');
    await closeDb(tester);
  });

  testWidgets('UI-ARC-3 + UI-ARC-9：「完成了 MM-dd」月份两位补零', (tester) async {
    final now = DateTime.now();
    // 单位数月份（9 月 5 日）固定写进 updatedAt，断言与运行月无关。
    // complete / archive 会把 updatedAt 打成当前时刻（archive.md Gotchas），
    // 所以归档后再回写一次。
    final sept = DateTime(now.year, 9, 5, 9, 30);
    final a = await seedItem(
      Kind.action,
      '九月完成的行动',
      updatedAt: sept.millisecondsSinceEpoch,
    );
    await archive(a);
    await (db.update(db.taskItems)..where((t) => t.id.equals(a.id))).write(
      TaskItemsCompanion(updatedAt: Value(sept.millisecondsSinceEpoch)),
    );
    await pumpApp(tester);
    await openArchive(tester);
    expect(
      find.text('完成了 09-05'),
      findsOneWidget,
      reason: 'UI-ARC-3 / UI-ARC-9 MM-dd：月份两位补零（P12-7 前 1-9 月少一位）',
    );
    await closeDb(tester);
  });

  testWidgets('archive 判据2/4：月度时间线、检索按类型分组、多选批量原路恢复', (tester) async {
    final now = DateTime.now();
    final lastMonth = DateTime(now.year, now.month - 1, 15, 9);
    final a1 = await seedItem(
      Kind.action,
      '修复同步冲突日志',
      updatedAt: at(0, 9, 0),
    );
    final a2 = await seedItem(
      Kind.action,
      '牛奶盒子归档',
      note: '另一条正文样例',
      updatedAt: at(-1, 9, 0),
    );
    final a3 = await seedItem(
      Kind.action,
      '搜索正文样例',
      note: '牛奶备注在正文',
      updatedAt: lastMonth.millisecondsSinceEpoch,
    );
    await archive(a1);
    await archive(a2);
    await archive(a3);
    final project = await seedItem(Kind.project, '装修书房', updatedAt: at(0, 8, 0));
    final child = await seedItem(
      Kind.action,
      '挂项目的归档子行动',
      parentID: project.id,
      updatedAt: at(0, 7, 0),
    );
    await archive(child);

    await pumpApp(tester);
    await openArchive(tester);

    // 月度时间线分组头（本月 + 上月）与行内完成日期
    expect(find.text('归档统计'), findsOneWidget);
    expect(find.textContaining('完成了'), findsWidgets);
    expect(find.text('装修书房'), findsNothing, reason: '未归档项目不在列表');

    // 判据2：检索命中标题与正文，按类型分组
    await tester.enterText(
      find.byKey(const Key('search-input-archiveSearch')),
      '牛奶',
    );
    await settle(tester);
    expect(find.text('牛奶盒子归档'), findsOneWidget);
    expect(find.text('搜索正文样例'), findsOneWidget);
    expect(find.text('修复同步冲突日志'), findsNothing);
    await tester.enterText(
      find.byKey(const Key('search-input-archiveSearch')),
      '',
    );
    await settle(tester);

    // 判据4：多选 2 条批量原路恢复，原项目挂载保留
    await tester.tap(find.byKey(Key('archive-select-${a1.id}')));
    await tester.pump();
    await tester.tap(find.byKey(Key('archive-select-${a2.id}')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('bulkRestore')));
    await settle(tester);
    expect((await db.taskItemById(a1.id))!.status, Status.active);
    expect((await db.taskItemById(a2.id))!.status, Status.active);
    final restoredChild = await db.taskItemById(child.id);
    expect(restoredChild!.parentID, project.id, reason: '原路恢复保留挂载');
    expect(find.text('已恢复 2 条'), findsOneWidget, reason: '批量恢复 toast');
    await closeDb(tester);
  });

  testWidgets('archive 判据3：排序切换持久化，再进保持', (tester) async {
    final a1 = await seedItem(Kind.action, '甲条目', updatedAt: at(0, 9, 0));
    await archive(a1);
    final a2 = await seedItem(Kind.action, '乙条目', updatedAt: at(-1, 9, 0));
    await archive(a2);

    await pumpApp(tester);
    await openArchive(tester);
    expect(find.text('时间 倒序'), findsOneWidget);

    // 循环切换两次到 名称 倒序（timeDesc → timeAsc → nameDesc）
    await tester.tap(find.byKey(const Key('archiveSort')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('archiveSort')));
    await tester.pump();
    expect(find.text('名称 倒序'), findsOneWidget);
    expect(await db.metaGet('archiveSort'), 'nameDesc');

    // 退出再进保持
    await tester.tap(find.byKey(const Key('page-back')));
    await settle(tester);
    await openArchive(tester);
    expect(find.text('名称 倒序'), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('archive 判据5：懒加载，滚动到底增量加载', (tester) async {
    for (var i = 0; i < 60; i++) {
      final stamp = at(-(i % 5), 9, i);
      final item = await seedItem(
        Kind.action,
        '归档批量 ${i.toString().padLeft(3, '0')}',
        updatedAt: stamp,
      );
      await archive(item);
      // complete / archive 会用 now 打 updatedAt：拨回种子时间，排序才确定。
      await (db.update(db.taskItems)..where((t) => t.id.equals(item.id))).write(
        TaskItemsCompanion(updatedAt: Value(stamp)),
      );
    }

    await pumpApp(tester);
    await openArchive(tester);
    expect(find.text('归档批量 000'), findsOneWidget);
    expect(find.text('归档批量 059'), findsOneWidget, reason: '第 49 位仍在首屏');
    expect(find.text('归档批量 004'), findsNothing, reason: '首屏只加载 50 条');

    await tester.drag(find.byKey(const Key('archiveCard')), const Offset(0, -2500));
    await settle(tester);
    expect(find.text('归档批量 004'), findsOneWidget, reason: '滚动到底增量加载');
    await closeDb(tester);
  });
}
