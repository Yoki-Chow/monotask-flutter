import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/main.dart';

/// 引导模式取证（features/judge.md 判据 9-17）：模式切换、问题链终点落库、
/// 执行页倒计时 / 关联完成 / 撤回直达、延迟页组合提交、跳过与返回上一级。
/// 纪律与 full_ui_test 相同：tap 后 pump(100ms)，禁 watchX().first，
/// DB 断言用一次性查询，「消失」断言限定范围。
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

  Future<void> pinOrder(List<String> titlesOldestFirst) async {
    final base = DateTime.now().millisecondsSinceEpoch;
    for (final (i, title) in titlesOldestFirst.indexed) {
      await (db.update(db.taskItems)..where((t) => t.title.equals(title)))
          .write(TaskItemsCompanion(
              updatedAt: Value(base - (titlesOldestFirst.length - 1 - i) * 1000)));
    }
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
  }

  Future<void> pumpApp(WidgetTester tester) async {
    // 设计稿基准画布 1440x900：侧栏展开、详情面板可用。
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MonotaskApp(db: db, themeMode: themeMode));
    await settle(tester);
  }

  Future<void> go(WidgetTester tester, String label) async {
    final key = switch (label) {
      '行动' => 'nav-item-0',
      '项目' => 'nav-item-1',
      '收集' => 'nav-item-2',
      '设置' => 'nav-item-3',
      '未来可能会' => 'nav-someday',
      '参考资料' => 'nav-reference',
      '归档' => 'nav-archive',
      '回收站' => 'nav-trash',
      '回顾' => 'nav-review',
      _ => 'nav-item-3',
    };
    await tester.tap(find.byKey(Key(key)));
    await settle(tester);
  }

  /// 进入判断并切到引导模式（settle 让项目 StreamBuilder 拿到数据）。
  Future<void> enterGuide(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('openJudge')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('choice-judgeMode-guide')));
    await settle(tester);
  }

  testWidgets('判据9：默认普通模式，切换引导进入第一问，再进仍默认普通', (tester) async {
    await db.captureInboxItem(title: '一张卡');

    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('openJudge')));
    await settle(tester);

    expect(find.byKey(const Key('judgeToAction')), findsOneWidget,
        reason: '进入判断默认普通模式');
    expect(find.byKey(const Key('choice-judgeMode-guide')), findsOneWidget);

    await tester.tap(find.byKey(const Key('choice-judgeMode-guide')));
    await tester.pump();
    expect(find.text('这是什么？需要采取行动吗？'), findsOneWidget, reason: '切换引导后当前卡进入第一问');
    expect(find.byKey(const Key('guideQ1Action')), findsOneWidget);
    expect(find.byKey(const Key('judgeToAction')), findsNothing, reason: '引导模式不显示五选');

    await tester.tap(find.byKey(const Key('judgeExit')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('openJudge')));
    await settle(tester);
    expect(find.byKey(const Key('judgeToAction')), findsOneWidget,
        reason: '退出再进仍默认普通模式，选择不跨会话保留');
    await closeDb(tester);
  });

  testWidgets('判据10：不需要行动三分支过卡，垃圾箱先出确认对话框，取消不过审', (tester) async {
    final somedayCard = await db.captureInboxItem(title: '去将来');
    final refCard = await db.captureInboxItem(title: '去参考');
    final trashCard = await db.captureInboxItem(title: '去垃圾');
    await pinOrder(['去将来', '去参考', '去垃圾']); // 队列：去垃圾 → 去参考 → 去将来

    await pumpApp(tester);
    await enterGuide(tester);

    // 第一张（去垃圾）：垃圾箱
    await tester.tap(find.byKey(const Key('guideQ1NoAction')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ1bTrash')));
    await settle(tester);
    expect(
      find.byKey(const Key('judgeTrashConfirm-confirm')),
      findsOneWidget,
      reason: 'AC-JDG-10：引导答垃圾箱先出确认对话框',
    );
    await tester.tap(find.byKey(const Key('judgeTrashConfirm-cancel')));
    await settle(tester);
    expect(
      (await db.taskItemById(trashCard.id))!.status,
      Status.inbox,
      reason: '取消则不过审',
    );
    expect(find.text('需要归入什么？'), findsOneWidget, reason: '停在当前问');

    await tester.tap(find.byKey(const Key('guideQ1bTrash')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('judgeTrashConfirm-confirm')));
    await settle(tester);
    expect(find.text('去参考'), findsOneWidget, reason: '确认过卡，直接进下一张');
    final trashed = (await db.taskItemById(trashCard.id))!;
    expect(trashed.status, Status.trashed);

    // 第二张（去参考）：参考资料
    await tester.tap(find.byKey(const Key('guideQ1NoAction')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ1bReference')));
    await settle(tester);
    expect(find.text('去将来'), findsOneWidget);
    final ref = (await db.taskItemById(refCard.id))!;
    expect(ref.kind, Kind.reference);
    expect(ref.status, Status.active);

    // 第三张（去将来）：将来也许会
    await tester.tap(find.byKey(const Key('guideQ1NoAction')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ1bSomeday')));
    await settle(tester);
    expect(find.byKey(const Key('judgeCard')), findsNothing, reason: '队列耗尽自动退出');
    final someday = (await db.taskItemById(somedayCard.id))!;
    expect(someday.kind, Kind.someday);

    // 三分支 UI 副证（侧栏「沉淀」分区独立入口，直接进各盒子）。
    await go(tester, '回收站');
    expect(find.text('去垃圾'), findsOneWidget);
    await go(tester, '参考资料');
    expect(find.text('去参考'), findsOneWidget);
    await go(tester, '未来可能会');
    expect(find.text('去将来'), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('判据11：普通模式项目→新建即点即过卡，撤回项目回炉回队首', (tester) async {
    await db.captureInboxItem(title: '第二条');
    await db.captureInboxItem(title: '新项目A');
    await pinOrder(['第二条', '新项目A']); // 队列：新项目A → 第二条

    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('openJudge')));
    await settle(tester);

    await tester.tap(find.byKey(const Key('judgePickProject')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('judgeNewProject')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('judgeConfirm')));
    await settle(tester);

    final created = (await db.searchItems('新项目A')).single;
    expect(created.kind, Kind.project, reason: '卡片本身转为项目容器');
    expect(created.status, Status.active);
    expect(find.text('第二条'), findsOneWidget, reason: '过卡进下一张');

    await tester.tap(find.byKey(const Key('judgeUndo')));
    await settle(tester);
    final reverted = (await db.searchItems('新项目A')).single;
    expect(reverted.kind, Kind.inbox, reason: '撤回后卡片回队首，项目消失');
    expect(find.text('新项目A'), findsOneWidget);

    await tester.tap(find.byKey(const Key('judgeExit')));
    await settle(tester);
    await go(tester, '项目');
    expect(
      find.descendant(
        of: find.byKey(const Key('projectList')),
        matching: find.text('新项目A'),
      ),
      findsNothing,
      reason: '撤回后项目页不再有该项目',
    );
    await go(tester, '收集');
    expect(
      find.descendant(
        of: find.byKey(const Key('inboxList')),
        matching: find.text('新项目A'),
      ),
      findsOneWidget,
      reason: '收件箱回现该条',
    );
    await closeDb(tester);
  });

  testWidgets('判据12：判断中内联改标题（提交即写库）再新建项目，项目名=改后标题', (tester) async {
    await db.captureInboxItem(title: '旧标题');

    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('openJudge')));
    await settle(tester);

    // 卡片标题是内联输入框（03-判断 340,188 光标）：回车提交即写库
    await tester.enterText(find.byKey(const Key('judgeTitleField')), '改名后项目');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.text('改名后项目'), findsOneWidget, reason: '卡面显示改后标题');
    expect(find.text('旧标题'), findsNothing);
    expect((await db.searchItems('改名后项目')).single.title, '改名后项目');

    await tester.tap(find.byKey(const Key('judgePickProject')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('judgeNewProject')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('judgeConfirm')));
    await settle(tester);

    final created = (await db.searchItems('改名后项目')).single;
    expect(created.kind, Kind.project);
    expect(created.title, '改名后项目', reason: '项目名取改后的标题，不是收集原标题');
    await closeDb(tester);
  });

  testWidgets('判据13：引导需要行动→多步骤，该卡直接转为新项目', (tester) async {
    await db.captureInboxItem(title: '第二条');
    await db.captureInboxItem(title: '多步骤卡');
    await pinOrder(['第二条', '多步骤卡']); // 队列：多步骤卡 → 第二条

    await pumpApp(tester);
    await enterGuide(tester);

    await tester.tap(find.byKey(const Key('guideQ1Action')));
    await tester.pump();
    expect(find.text('它需要多个步骤吗？'), findsOneWidget);
    expect(find.text('需要行动 → 需要多步骤完成吗？'), findsOneWidget,
        reason: '面包屑保留完整问题链文案（07-第二问 422,190）');
    await tester.tap(find.byKey(const Key('guideQ2Multi')));
    await settle(tester);

    expect(find.text('第二条'), findsOneWidget, reason: '提交过卡进下一张');
    final created = (await db.searchItems('多步骤卡')).single;
    expect(created.kind, Kind.project, reason: '落库形态同判据11');
    expect(created.status, Status.active);
    expect(created.title, '多步骤卡');
    await closeDb(tester);
  });

  testWidgets('判据14：立即执行倒计时零副作用，关联完成/独立完成，撤回直达收件箱', (tester) async {
    final projectX = await db.createItem(kind: Kind.project, title: '项目X');
    await db.captureInboxItem(title: '立即独立');
    await db.captureInboxItem(title: '立即关联');
    await pinOrder(['立即独立', '立即关联']); // 队列：立即关联 → 立即独立

    await pumpApp(tester);
    await enterGuide(tester);

    // 链到执行页
    await tester.tap(find.byKey(const Key('guideQ1Action')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ2Single')));
    await tester.pump();
    expect(find.text('接下来该？'), findsOneWidget);
    await tester.tap(find.byKey(const Key('guideQ3Now')));
    await tester.pump();
    expect(find.byKey(const Key('guideExecTimer')), findsOneWidget);
    expect(find.text('02:00'), findsOneWidget);

    // 倒计时走完：状态无任何变化
    await tester.pump(const Duration(minutes: 2));
    expect(find.text('时间到'), findsOneWidget);
    final untouched = (await db.searchItems('立即关联')).single;
    expect(untouched.kind, Kind.inbox, reason: '超时纯提示，执行期间条目未落库');
    expect(untouched.status, Status.inbox);

    // 关联已有项目 X 后完成：X 的已完成子行动
    await tester.tap(find.byKey(Key('guideExecProject-${projectX.id}')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideExecDone')));
    await settle(tester);
    final linked = (await db.searchItems('立即关联')).single;
    expect(linked.kind, Kind.action);
    expect(linked.status, Status.completed);
    expect(linked.parentID, projectX.id);

    // 撤回：从已完成直达收件箱，卡片回队首
    await tester.tap(find.byKey(const Key('judgeUndo')));
    await settle(tester);
    final undone = (await db.searchItems('立即关联')).single;
    expect(undone.kind, Kind.inbox);
    expect(undone.status, Status.inbox);
    expect(undone.parentID, isNull);
    expect(find.text('立即关联'), findsOneWidget, reason: '卡片回队首，引导态重置到第一问');

    // 不关联直接完成：独立已完成行动
    await tester.tap(find.byKey(const Key('guideQ1Action')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ2Single')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ3Now')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideExecDone')));
    await settle(tester);
    final solo = (await db.searchItems('立即关联')).single;
    expect(solo.status, Status.completed);
    expect(solo.parentID, isNull);

    // 不在任何活跃盒子出现
    await tester.tap(find.byKey(const Key('judgeExit')));
    await settle(tester);
    await go(tester, '行动');
    expect(find.text('立即关联'), findsNothing, reason: '已完成行动不出现在活跃行动列表');
    await closeDb(tester);
  });

  testWidgets('判据15：延迟执行四种组合提交', (tester) async {
    final projectY = await db.createItem(kind: Kind.project, title: '项目Y');
    await db.captureInboxItem(title: '延迟新建');
    await db.captureInboxItem(title: '延迟挂靠');
    await db.captureInboxItem(title: '延迟日期');
    await db.captureInboxItem(title: '延迟空白');
    await pinOrder(['延迟新建', '延迟挂靠', '延迟日期', '延迟空白']);

    await pumpApp(tester);
    await enterGuide(tester);

    // 组合一（延迟空白）：不选直接完成 = 无日程普通行动
    await tester.tap(find.byKey(const Key('guideQ1Action')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ2Single')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ3Delay')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideDelayDone')));
    await settle(tester);
    final plain = (await db.searchItems('延迟空白')).single;
    expect(plain.kind, Kind.action);
    expect(plain.status, Status.active, reason: '延迟页完成停在活跃，不是 completed');
    expect(plain.scheduledAt, isNull);

    // 组合二（延迟日期）：只选日期 = 带日程行动（日程视图未实现，以字段值断言）
    await tester.tap(find.byKey(const Key('guideQ1Action')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ2Single')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ3Delay')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideDelayToday')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideDelayDone')));
    await settle(tester);
    final dated = (await db.searchItems('延迟日期')).single;
    final d = DateTime.fromMillisecondsSinceEpoch(dated.scheduledAt!);
    final today = DateTime.now();
    expect(dated.kind, Kind.action);
    expect([d.year, d.month, d.day], [today.year, today.month, today.day],
        reason: '日期 = 今天');
    expect(d.hour, 9, reason: '沿详情页「当天 09:00」惯例');

    // 组合三（延迟挂靠）：关联已有项目 = 该项目子行动
    await tester.tap(find.byKey(const Key('guideQ1Action')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ2Single')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ3Delay')));
    await tester.pump();
    await tester.tap(find.byKey(Key('guideDelayProject-${projectY.id}')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideDelayDone')));
    await settle(tester);
    final mounted = (await db.searchItems('延迟挂靠')).single;
    expect(mounted.kind, Kind.action);
    expect(mounted.parentID, projectY.id);

    // 组合四（延迟新建）：新建为项目，日期被忽略
    await tester.tap(find.byKey(const Key('guideQ1Action')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ2Single')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ3Delay')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideDelayToday')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideDelayNewProject')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideDelayDone')));
    await settle(tester);
    final asProject = (await db.searchItems('延迟新建')).single;
    expect(asProject.kind, Kind.project, reason: '卡片本身转成新项目');
    expect(asProject.scheduledAt, isNull, reason: '项目不带日程，日期被忽略');
    await closeDb(tester);
  });

  testWidgets('判据16：单步骤→指派他人执行进等待', (tester) async {
    await db.captureInboxItem(title: '指派卡');

    await pumpApp(tester);
    await enterGuide(tester);

    await tester.tap(find.byKey(const Key('guideQ1Action')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ2Single')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ3Delegate')));
    await settle(tester);
    expect(find.byKey(const Key('judgeCard')), findsNothing, reason: '提交过卡，队列耗尽退出');

    final waiting = (await db.searchItems('指派卡')).single;
    expect(waiting.kind, Kind.waiting);
    expect(waiting.status, Status.active);

    await go(tester, '行动');
    await tester.tap(find.byKey(const Key('saved-view-waiting')));
    await settle(tester);
    expect(find.text('指派卡'), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('判据17：执行页/延迟页跳过卡片不动进下一张', (tester) async {
    await db.captureInboxItem(title: '延迟页跳过');
    await db.captureInboxItem(title: '执行页跳过');
    await pinOrder(['延迟页跳过', '执行页跳过']); // 队列：执行页跳过 → 延迟页跳过

    await pumpApp(tester);
    await enterGuide(tester);

    // 执行页跳过（执行页内容较长，先滚动到跳过行）
    await tester.tap(find.byKey(const Key('guideQ1Action')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ2Single')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ3Now')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('judgeSkip')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('judgeSkip')));
    await settle(tester);
    expect(find.text('延迟页跳过'), findsOneWidget, reason: '跳过进下一张');
    final execSkipped = (await db.searchItems('执行页跳过')).single;
    expect(execSkipped.kind, Kind.inbox, reason: '卡片不动仍在收件箱');
    expect(execSkipped.status, Status.inbox);

    // 延迟页跳过（最后一张，队列结束退出）
    await tester.tap(find.byKey(const Key('guideQ1Action')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ2Single')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ3Delay')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('judgeSkip')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('judgeSkip')));
    await settle(tester);
    expect(find.byKey(const Key('judgeCard')), findsNothing);
    final delaySkipped = (await db.searchItems('延迟页跳过')).single;
    expect(delaySkipped.kind, Kind.inbox);
    expect(delaySkipped.status, Status.inbox);
    await closeDb(tester);
  });

  testWidgets('判据17：除第一问外可返回上一级，状态无变化', (tester) async {
    await db.captureInboxItem(title: '返回卡');

    await pumpApp(tester);
    await enterGuide(tester);

    expect(find.byKey(const Key('guideBack')), findsOneWidget);
    // 第一问按钮置灰（07 第一问 340,844 jg_dis 覆层）：点击不离开第一问
    await tester.tap(find.byKey(const Key('guideBack')));
    await tester.pump();
    expect(find.text('这是什么？需要采取行动吗？'), findsOneWidget);

    // qNext 返回 → 回到多步骤问
    await tester.tap(find.byKey(const Key('guideQ1Action')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ2Single')));
    await tester.pump();
    expect(find.byKey(const Key('guideBack')), findsOneWidget);
    await tester.tap(find.byKey(const Key('guideBack')));
    await tester.pump();
    expect(find.text('它需要多个步骤吗？'), findsOneWidget);

    // 延迟页返回 → 回到接下来该
    await tester.tap(find.byKey(const Key('guideQ2Single')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideQ3Delay')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideBack')));
    await tester.pump();
    expect(find.text('接下来该？'), findsOneWidget);

    // 执行页返回 → 回到接下来该
    await tester.tap(find.byKey(const Key('guideQ3Now')));
    await tester.pump();
    expect(find.byKey(const Key('guideExecTimer')), findsOneWidget);
    await tester.tap(find.byKey(const Key('guideBack')));
    await tester.pump();
    expect(find.text('接下来该？'), findsOneWidget);
    expect(find.byKey(const Key('guideExecTimer')), findsNothing, reason: '倒计时随页释放');

    // 从接下来该再退两级回到第一问，走 Q1b 的返回
    await tester.tap(find.byKey(const Key('guideBack')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('guideBack')));
    await tester.pump();
    expect(find.text('这是什么？需要采取行动吗？'), findsOneWidget);
    await tester.tap(find.byKey(const Key('guideQ1NoAction')));
    await tester.pump();
    expect(find.byKey(const Key('guideBack')), findsOneWidget);
    await tester.tap(find.byKey(const Key('guideBack')));
    await tester.pump();
    expect(find.text('这是什么？需要采取行动吗？'), findsOneWidget);

    final untouched = (await db.searchItems('返回卡')).single;
    expect(untouched.kind, Kind.inbox, reason: '返回不产生任何落库');
    expect(untouched.status, Status.inbox);
    await closeDb(tester);
  });
}
