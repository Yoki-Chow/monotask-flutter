import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/transition.dart';
import 'package:monotask/main.dart';

/// 全 UI 主环取证：判断归类 → 盒子 → 完成 → 归档 / 恢复，删除两路径，
/// 项目新建/子行动/降级，设置主题切换（features/judge|actions|projects|boxes|settings.md）。
void main() {
  late AppDatabase db;
  late ValueNotifier<ThemeMode> themeMode;

  setUp(() {
    db = AppDatabase.memory();
    themeMode = ValueNotifier(ThemeMode.light);
  });

  tearDown(() async {
    try {
      await db.close();
    } catch (_) {}
  });

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(MonotaskApp(db: db, themeMode: themeMode));
    await tester.pump(const Duration(milliseconds: 100));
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
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('判断主环：五选归类分流到对应盒子，跳过留收件箱，撤回回队首', (tester) async {
    await db.captureInboxItem(title: '去行动');
    await db.captureInboxItem(title: '去等待');
    await db.captureInboxItem(title: '去回收站');

    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('openJudge')));
    await tester.pump();

    // 队列 LIFO：最新在前 = 去回收站 → 去等待 → 去行动
    expect(find.byKey(const Key('judgeCard')), findsOneWidget);
    expect(find.text('去回收站'), findsOneWidget);

    // 跳过：第一张不动状态
    await tester.tap(find.byKey(const Key('judgeSkip')));
    await tester.pump();
    expect(find.text('去等待'), findsOneWidget, reason: '跳过推进到下一张');

    // 等待 → 归类行动
    await tester.tap(find.byKey(const Key('judgeToAction')));
    await tester.pump();
    expect(find.text('去行动'), findsOneWidget);

    // 撤回：去等待回队首
    await tester.tap(find.byKey(const Key('judgeUndo')));
    await tester.pump();
    expect(find.text('去等待'), findsOneWidget, reason: '撤回后卡片回队首');

    // 再归类等待，然后最后一张进垃圾箱（删除路径一）
    await tester.tap(find.byKey(const Key('judgeToWaiting')));
    await tester.pump();
    expect(find.text('去行动'), findsOneWidget);
    await tester.tap(find.byKey(const Key('judgeToTrash')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();

    // 判断结束自动退出：收件箱剩被跳过的「去回收站」
    expect(find.byKey(const Key('judgeCard')), findsNothing);
    expect(find.text('去回收站'), findsOneWidget, reason: '跳过的不归类');

    // 行动页有「去行动」；等待中分段有「去等待」
    await go(tester, '行动');
    expect(find.text('去行动'), findsOneWidget);
    await tester.tap(find.text('等待中'));
    await tester.pump();
    expect(find.text('去等待'), findsOneWidget);

    // 沉淀 → 回收站有「去行动」？不：进垃圾箱的是最后一张 =「去行动」
    await go(tester, '沉淀');
    await tester.tap(find.byKey(const Key('boxTrash')));
    await tester.pump();
    expect(find.text('去行动'), findsOneWidget, reason: '判断选垃圾箱 = 删除路径一');
  });

  testWidgets('行动完成：自动归档下完成即出列并进归档，可恢复原路', (tester) async {
    final item = await db.createItem(kind: Kind.action, title: '买猫粮');

    await pumpApp(tester);
    await go(tester, '行动');
    expect(find.text('买猫粮'), findsOneWidget);

    await tester.tap(find.byKey(const Key('completeDot')).first);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.text('买猫粮'), findsNothing, reason: '完成即出行动列表');

    await go(tester, '沉淀');
    await tester.tap(find.byKey(const Key('boxArchive')));
    await tester.pump();
    expect(find.text('买猫粮'), findsOneWidget, reason: '默认自动归档');

    await tester.tap(find.text('恢复'));
    await tester.pump();
    expect(find.text('买猫粮'), findsNothing, reason: '恢复回行动原盒');

    await go(tester, '行动');
    expect(find.text('买猫粮'), findsOneWidget);
    expect((await db.taskItemById(item.id))!.status, Status.active);
  });

  testWidgets('详情页删除（删除路径二）+ 回收站恢复', (tester) async {
    await db.createItem(kind: Kind.someday, title: '学吉他');

    await pumpApp(tester);
    await go(tester, '沉淀');
    await tester.tap(find.byKey(const Key('boxSomeday')));
    await tester.pump();
    await tester.tap(find.text('学吉他'));
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byKey(const Key('detailDelete')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('学吉他'), findsNothing, reason: '详情删除进垃圾箱');

    await tester.tap(find.byKey(const Key('backToBoxes')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('boxTrash')));
    await tester.pump();
    expect(find.text('学吉他'), findsOneWidget);

    await tester.tap(find.text('恢复'));
    await tester.pump();
    expect(find.text('学吉他'), findsNothing, reason: '恢复回收件箱');
    final restored = (await db.watchInbox().first).single;
    expect(restored.title, '学吉他');
  });

  testWidgets('项目：新建 → 子行动挂载 → 降级回炉脱离', (tester) async {
    await pumpApp(tester);
    await go(tester, '项目');

    await tester.tap(find.byKey(const Key('newProject')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byKey(const Key('promptInput')), '装修');
    await tester.pump();
    await tester.tap(find.byKey(const Key('promptConfirm')));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('装修'), findsOneWidget);
    await tester.tap(find.text('装修'));
    await tester.pump();
    expect(find.byKey(const Key('projectChildren')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('newChildInput')), '量尺寸');
    await tester.pump();
    await tester.tap(find.byKey(const Key('addChild')));
    await tester.pump();
    expect(find.text('量尺寸'), findsOneWidget);
    final project = (await db.watchProjects().first).single;
    final child = (await db.watchChildren(project.id).first).single;
    expect(child.parentID, project.id, reason: '子行动挂载指向项目');

    await tester.tap(find.byKey(const Key('demoteProject')));
    await tester.pump();
    expect(find.byKey(const Key('projectList')), findsOneWidget,
        reason: '降级后回项目列表');

    final demotedChild = await db.taskItemById(child.id);
    expect(demotedChild!.parentID, isNull, reason: '项目回炉子行动脱离挂载');
    expect((await db.watchInbox().first).map((i) => i.title), contains('装修'));
  });

  testWidgets('设置：主题切换即时生效并持久化', (tester) async {
    await pumpApp(tester);
    await go(tester, '设置');

    await tester.tap(find.byKey(const Key('choice-themeMode-dark')));
    await tester.pump();
    expect(themeMode.value, ThemeMode.dark, reason: '即时生效');
    expect(await db.metaGet('themeMode'), 'dark', reason: '持久化到 local_meta');
  });

  testWidgets('全局搜索：跨盒子命中、垃圾箱不出现', (tester) async {
    await db.captureInboxItem(title: '买牛奶', note: '下班顺路');
    final archived = await db.createItem(kind: Kind.action, title: '续订牛奶配送');
    final ts = TransitionService(db);
    await ts.archive((await ts.complete(archived.id)).id);
    final trashedItem = await db.createItem(kind: Kind.action, title: '牛奶盒子丢掉');
    await ts.trash(trashedItem.id);

    await pumpApp(tester);
    await go(tester, '行动');
    await tester.enterText(find.byKey(const Key('globalSearch')), '牛奶');
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byKey(const Key('searchResults')), findsOneWidget);
    expect(find.text('买牛奶'), findsOneWidget, reason: '收件命中');
    expect(find.text('续订牛奶配送'), findsOneWidget, reason: '归档命中');
    expect(find.text('牛奶盒子丢掉'), findsNothing, reason: '垃圾箱不进搜索');
  });
}
