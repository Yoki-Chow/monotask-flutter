// Windows 桌面端跨模块旅程取证（P13 流程测试补全工作包）。
// 按 docs/features/journeys.md 串联 7 条旅程：GTD 主环、循环行动的一生、
// 删除到清除、批量完成与整批撤销、标签的传播、恢复到收集与原路恢复、
// 离线全程（本机段）。旅程共享同一个隔离库、按文件内顺序执行，每条旅程
// 用「旅程-」前缀的独有标题造数，互不撞名。purge 门控（源码只落文案，
// boxes.md Gotchas）与同步传播（设备未配对）不在测试内，结论在 report
// 与总表按 FAIL / BLOCKED 记。驱动序列来自各模块 flow test 已落地的写法。
// 配方：.trae/skills/verify-monotask-windows/features/journeys.md。
// 运行：.trae\skills\verify-monotask-windows\scripts\verify.ps1 drive -Module journeys
import 'dart:io';

import 'package:drift/drift.dart' show Variable, Value;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/transition.dart';

import 'harness.dart';

void main() {
  windowsBinding();

  // 跨测试传递（同库延续）：旅程 3 经详情删除的收件样例，旅程 6 从回收站恢复。
  var deletedInboxId = '';
  var deletedInboxTitle = '';

  Future<String> idOf(String title, [Kind? kind]) async {
    final db = await openDb();
    final rows = await db.searchItems(title, kind: kind);
    await db.close();
    expect(rows, hasLength(1), reason: '唯一性：$title');
    return rows.single.id;
  }

  Future<TaskItem> rowOf(String id) async {
    final db = await openDb();
    final row = await db.taskItemById(id);
    await db.close();
    expect(row, isNotNull, reason: '条目存在：$id');
    return row!;
  }

  /// 有界轮询库侧状态（提交点 fire-and-forget 落库需要真实时间）。
  Future<String> pollStatus(String id, String want) async {
    var status = '';
    for (var i = 0; i < 25; i++) {
      final row = await rowOf(id);
      status = row.status.name;
      if (status == want) break;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return status;
  }

  Future<void> goNav(WidgetTester tester, int index, String route) async {
    await tapAndWait(tester, find.byKey(Key('nav-item-$index')));
    await settle(tester);
    expect(find.byKey(Key('route-$route')), findsOneWidget);
  }

  /// 收集页面板提交一条（面板常规启动一律收起，先展开），返回 id。
  Future<String> captureItem(WidgetTester tester, String title) async {
    await tapAndWait(tester, find.byKey(const Key('expandCapture')));
    await tester.enterText(find.byKey(const Key('titleField')), title);
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('submitCapture')));
    await waitFor(tester, inList('inboxList', title), reason: '收集提交');
    return idOf(title);
  }

  /// 列表行滚进视口。行动页列表懒构建，视口外的行不在树上，ensureVisible
  /// 直接报 No element（2026-12-07 实测，12 行的列表底部行就触发过）。手动
  /// 拖拽 actionList 双向找：先向下拖（视口上移回顶部，前一次操作可能把
  /// 列表停在底部、顶部行已被懒回收），再向上拖。
  Future<void> scrollRowIntoView(WidgetTester tester, String id) async {
    final row = find.byKey(Key('task-row-$id'));
    if (row.evaluate().isNotEmpty) {
      await tester.ensureVisible(row);
      await tester.pump(const Duration(milliseconds: 300));
      return;
    }
    final listFinder = find.byKey(const Key('actionList'));
    for (var i = 0; i < 15 && row.evaluate().isEmpty; i++) {
      await tester.drag(listFinder, const Offset(0, 250));
      await tester.pump(const Duration(milliseconds: 120));
    }
    for (var i = 0; i < 30 && row.evaluate().isEmpty; i++) {
      await tester.drag(listFinder, const Offset(0, -250));
      await tester.pump(const Duration(milliseconds: 120));
    }
    expect(row.evaluate(), isNotEmpty, reason: '滚动后行应可见：task-row-$id');
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// 行动页顶栏新建一条行动，返回 id。
  Future<String> newAction(WidgetTester tester, String title) async {
    await tapAndWait(tester, find.byKey(const Key('newAction')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('newAction-input')), title);
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('newAction-confirm')));
    await settle(tester);
    final id = await idOf(title, Kind.action);
    await scrollRowIntoView(tester, id);
    expect(inList('actionList', title), findsOneWidget, reason: '新行动落「以后」组');
    return id;
  }

  /// 完成一条行动并真实时钟过 3 秒撤销窗口到提交点。
  Future<void> completeRow(WidgetTester tester, String id) async {
    await tester.ensureVisible(find.byKey(Key('task-row-$id')));
    await tester.pump(const Duration(milliseconds: 300));
    await tapAndWait(
      tester,
      find.descendant(
        of: find.byKey(Key('task-row-$id')),
        matching: find.byKey(const Key('completeDot')),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 3400));
    await settle(tester);
  }

  /// 归档详情入口（沉淀页 → 归档卡 → 打开归档）。
  Future<void> openArchive(WidgetTester tester) async {
    await goNav(tester, 3, 'boxes');
    await tapAndWait(tester, find.byKey(const Key('boxArchive')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('openArchivePage')));
    await settle(tester);
    expect(find.byKey(const Key('route-archive')), findsOneWidget);
  }

  /// 点输入框拿回焦点再输入，输入后核对控制器文本（IME client 附加有一帧延迟，
  /// 偶发把文本写到空客户端上），不对就重试，3 次不中点名失败。
  Future<void> inputText(WidgetTester tester, String key, String text) async {
    await tapAndWait(tester, find.byKey(Key(key)));
    for (var attempt = 1; ; attempt++) {
      await tester.enterText(find.byKey(Key(key)), text);
      await tester.pump(const Duration(milliseconds: 100));
      if (textOf(tester, key) == text) return;
      if (attempt >= 3) {
        fail('输入 $key 失败：重试 3 次后文本仍是「${textOf(tester, key)}」（期望「$text」）');
      }
    }
  }

  /// 设置页长列表滚动到按钮再点。
  Future<void> scrollToAndTap(WidgetTester tester, String key) async {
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
  }

  /// 设置页「标签管理」造组 / 子标签 / 独立标签（用户路径），返回 tagId。
  Future<String> createTag(
    WidgetTester tester, {
    String? groupName,
    String? childOf,
    required String name,
  }) async {
    await goNav(tester, 4, 'settings');
    await tapAndWait(tester, find.byKey(const Key('settings-category-tags')));
    await settle(tester);
    final key = groupName != null
        ? 'newTagGroup'
        : (childOf != null ? 'addChildTag-$childOf' : 'newTag');
    await scrollToAndTap(tester, key);
    await tester.enterText(find.byKey(const Key('promptInput')), name);
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('promptConfirm')));
    await settle(tester);
    final db = await openDb();
    final id = (await db.allTags()).firstWhere((t) => t.name == name).id;
    await db.close();
    return id;
  }

  /// 详情面板给条目挂一个标签并确认落库，然后关面板。
  Future<void> attachTag(WidgetTester tester, String rowId, String tagId) async {
    await scrollRowIntoView(tester, rowId);
    await tapAndWait(tester, find.byKey(Key('task-row-$rowId')));
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('detailTagsEdit')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(Key('tagOption-$tagId')));
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('tagPickerConfirm')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('detail-panel-close')));
    await waitUntilGone(tester, find.byKey(const Key('detail-panel')));
  }

  /// 前置直写（非用户路径）：造一条 trashedAt 在 daysAgo 天前的回收站探针。
  Future<String> makeTrashProbe(String title, int daysAgo) async {
    final db = await openDb();
    final ts = TransitionService(db);
    final item = await db.createItem(kind: Kind.reference, title: title);
    await ts.trash(item.id);
    await (db.update(db.taskItems)..where((t) => t.id.equals(item.id))).write(
      TaskItemsCompanion(
        trashedAt: Value(
          DateTime.now()
              .subtract(Duration(days: daysAgo))
              .millisecondsSinceEpoch,
        ),
      ),
    );
    await db.close();
    return item.id;
  }

  /// 前置直写（非用户路径）：设自动清理门控 meta（周期 + 起算时刻，daysAgo 天前）。
  Future<void> setCleanupGate(String cycleDays, int? startedDaysAgo) async {
    final db = await openDb();
    await db.metaSet('trashCycleDays', cycleDays);
    await db.metaSet(
      AppDatabase.trashCleanupStartedAtKey,
      startedDaysAgo == null
          ? ''
          : '${DateTime.now().subtract(Duration(days: startedDaysAgo)).millisecondsSinceEpoch}',
    );
    await db.close();
  }

  testWidgets('旅程-GTD 主环：收集 → 判断五选 → 各目标盒子各多一条 → 完成 → 归档内检索与原路恢复', (
    tester,
  ) async {
    await launchApp(tester);
    final milkId = await captureItem(tester, '旅程-买牛奶');

    // 判断队列后进先出：首张是刚收集的（inboxSnapshot 按 updatedAt 倒序）。
    final db0 = await openDb();
    final queue = await db0.inboxSnapshot();
    await db0.close();
    expect(queue, hasLength(4), reason: '旅程-买牛奶 + 三条种子收件');
    expect(queue.first.title, '旅程-买牛奶', reason: 'LIFO 首张');
    final laptopId = await idOf('换新笔记本电脑', Kind.project);

    await tapAndWait(tester, find.byKey(const Key('openJudge')));
    await settle(tester);
    await waitFor(tester, find.byKey(const Key('judgeCard')), reason: '判断卡出现');
    expect(textOf(tester, 'judgeTitleField'), '旅程-买牛奶');
    await shot(tester, 'journeys-01-judge-first-card');

    // 1/4 → 行动。
    await tapAndWait(tester, find.byKey(const Key('judgeToAction')));
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('judgeConfirm')));
    // 2/4 → 项目「换新笔记本电脑」：挂为该项目的子行动。
    await waitFor(
      tester,
      find.descendant(
        of: find.byKey(const Key('judgeCard')),
        matching: find.text(queue[1].title),
      ),
      reason: '过卡推进到第二张',
    );
    await tapAndWait(tester, find.byKey(const Key('judgePickProject')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(Key('judgeProjectOption-$laptopId')));
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('judgeConfirm')));
    // 3/4 → 未来可能会。
    await waitFor(
      tester,
      find.descendant(
        of: find.byKey(const Key('judgeCard')),
        matching: find.text(queue[2].title),
      ),
      reason: '过卡推进到第三张',
    );
    await tapAndWait(tester, find.byKey(const Key('judgeToSomeday')));
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('judgeConfirm')));
    // 4/4 → 等待。
    await waitFor(
      tester,
      find.descendant(
        of: find.byKey(const Key('judgeCard')),
        matching: find.text(queue[3].title),
      ),
      reason: '过卡推进到第四张',
    );
    await tapAndWait(tester, find.byKey(const Key('judgeToWaiting')));
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('judgeConfirm')));

    // 完成页：队列非空进判断，完成页标题是「判断完成」（空队列进才是
    // 「收件箱已清空」，judge_page 的 emptyAtEntry 按进入判断时的队列判）。
    await waitFor(
      tester,
      find.byKey(const Key('judge-done-title')),
      reason: '四张全部过卡，完成页出现',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('judge-done-title'))).data,
      '判断完成',
    );
    await shot(tester, 'journeys-02-judge-done');
    await tapAndWait(tester, find.byKey(const Key('judgeExit')));
    await settle(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget);
    expect(find.byKey(const Key('inboxList')), findsNothing, reason: '收件箱清空');
    await waitFor(tester, find.text('收件箱已清空'), reason: '收集页空态');

    // kind / status 迁移符合 contracts/schema.md。
    final milk = await rowOf(milkId);
    expect(milk.kind, Kind.action, reason: '旅程-买牛奶 inbox → action');
    expect(milk.status, Status.active);
    final child = await rowOf(queue[1].id);
    expect(child.kind, Kind.action, reason: '归类项目 = 挂为项目子行动');
    expect(child.status, Status.active);
    expect(child.parentID, laptopId);
    final somedayRow = await rowOf(queue[2].id);
    expect(somedayRow.kind, Kind.someday);
    expect(somedayRow.status, Status.active);
    final waitingRow = await rowOf(queue[3].id);
    expect(waitingRow.kind, Kind.waiting);
    expect(waitingRow.status, Status.active);

    // 项目页：换新笔记本电脑的 projectChildren 多一条。
    await goNav(tester, 1, 'projects');
    await tapAndWait(tester, find.byKey(Key('project-row-$laptopId')));
    await settle(tester);
    expect(inList('projectChildren', queue[1].title), findsOneWidget);

    // 完成「旅程-买牛奶」：过撤销窗口提交，默认自动归档直达 archived。
    await goNav(tester, 0, 'actions');
    await completeRow(tester, milkId);
    await waitUntilGone(tester, find.byKey(Key('task-row-$milkId')), reason: '提交后离场');
    expect(await pollStatus(milkId, 'archived'), 'archived');
    final archivedMilk = await rowOf(milkId);
    expect(archivedMilk.archivedAt, isNotNull, reason: '归档时间一并落列');

    // 归档内检索 + 原路恢复。
    await openArchive(tester);
    await inputText(tester, 'search-input-archiveSearch', '旅程');
    await settle(tester);
    expect(find.text('旅程-买牛奶'), findsOneWidget, reason: '归档可检索');
    await shot(tester, 'journeys-03-archive-search');
    await inputText(tester, 'search-input-archiveSearch', '');
    await settle(tester);
    await tester.ensureVisible(find.byKey(Key('archive-restore-$milkId')));
    await tapAndWait(tester, find.byKey(Key('archive-restore-$milkId')));
    await waitFor(tester, find.text('已恢复到「行动」'), reason: '原路恢复 toast');
    await waitUntilGone(tester, find.byKey(Key('archive-restore-$milkId')));
    final restored = await rowOf(milkId);
    expect(restored.status, Status.active, reason: '原路恢复回活跃');
    expect(restored.archivedAt, isNull, reason: '恢复清归档时间');

    await goNav(tester, 0, 'actions');
    expect(inList('actionList', '旅程-买牛奶'), findsOneWidget, reason: '回到行动列表');
    await shot(tester, 'journeys-04-restored');
  });

  testWidgets('旅程-循环行动的一生：完成物化后继（新 UUID、+7 天、spawnedFromID），序列末端原路恢复回滚后继进回收站', (
    tester,
  ) async {
    await launchApp(tester);
    await goNav(tester, 0, 'actions');

    // 库里「每周复盘」全部实例（唯一种子循环行动，各实例同标题）。
    Future<List<({String id, String status, String? spawnedFromID})>>
        weeklyRows() async {
      final db = await openDb();
      final rows = await db.customSelect(
        "SELECT id, status, spawnedFromID FROM task_items WHERE title = '每周复盘'",
      ).get();
      await db.close();
      return rows
          .map(
            (r) => (
              id: r.data['id']! as String,
              status: r.data['status']! as String,
              spawnedFromID: r.data['spawnedFromID'] as String?,
            ),
          )
          .toList();
    }

    final i1 = (await weeklyRows()).singleWhere((r) => r.status == 'active').id;
    await completeRow(tester, i1);

    // 列表里仍有同名的新实例，行尾 chip「7 天」。
    final rows1 = await weeklyRows();
    expect(rows1, hasLength(2), reason: '旧实例 + 物化后继');
    expect(rows1.singleWhere((r) => r.id == i1).status, 'archived',
        reason: '循环旧实例完成即归档（归档方式设置的唯一例外）');
    final succ = rows1.singleWhere((r) => r.spawnedFromID == i1);
    expect(succ.status, 'active');
    expect(succ.id, isNot(i1), reason: '新实例新 UUID');
    final succRow = await rowOf(succ.id);
    final expectedAt =
        DateTime.now().millisecondsSinceEpoch + 7 * 24 * 60 * 60 * 1000;
    expect(
      (succRow.scheduledAt! - expectedAt).abs(),
      lessThan(6500),
      reason: 'scheduledAt = 完成时刻 + 7 天（含撤销窗口 3.4 秒余量）',
    );
    expect(inList('actionList', '每周复盘'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(Key('task-row-${succ.id}')),
        matching: find.text('7 天'),
      ),
      findsOneWidget,
      reason: '行尾循环 chip「7 天」',
    );
    await shot(tester, 'journeys-05-recurring-successor');

    // 序列末端补偿：完成 succ 物化 i3；归档里 succ 是序列末端，原路恢复 succ
    // 回 active，后继 i3 软删进回收站（系统回滚路径）。
    await completeRow(tester, succ.id);
    final rows2 = await weeklyRows();
    final i3 = rows2.singleWhere((r) => r.spawnedFromID == succ.id).id;
    expect(rows2.singleWhere((r) => r.id == succ.id).status, 'archived');
    await openArchive(tester);
    await tester.ensureVisible(find.byKey(Key('archive-restore-${succ.id}')));
    await tapAndWait(tester, find.byKey(Key('archive-restore-${succ.id}')));
    await waitFor(tester, find.text('已恢复到「行动」'), reason: '序列末端可恢复');
    expect((await rowOf(succ.id)).status, Status.active, reason: '补偿：实例回 active');
    final rolledBack = await rowOf(i3);
    expect(rolledBack.status, Status.trashed, reason: '后继软删进回收站');
    expect(rolledBack.statusBeforeTrash, 'active', reason: '系统回滚：回收站内可恢复');
    await shot(tester, 'journeys-06-recurring-compensation');
  });

  testWidgets('旅程-删除到清除：判断垃圾箱与详情删除两来源进回收站，满周期启动物理清除留 tombstone（purge 门控源码未实现，报告记 FAIL）', (
    tester,
  ) async {
    await launchApp(tester);

    // 来源一：判断归类「垃圾箱」（先出确认对话框）。
    final viaJudge = await captureItem(tester, '旅程-删除样例甲');
    await tapAndWait(tester, find.byKey(const Key('openJudge')));
    await settle(tester);
    await waitFor(tester, find.byKey(const Key('judgeCard')));
    expect(textOf(tester, 'judgeTitleField'), '旅程-删除样例甲', reason: 'LIFO 首张');
    await tapAndWait(tester, find.byKey(const Key('judgeToTrash')));
    await tapAndWait(tester, find.byKey(const Key('judgeConfirm')));
    expect(
      find.byKey(const Key('judgeTrashConfirm-confirm')),
      findsOneWidget,
      reason: '归类垃圾箱先出确认对话框',
    );
    await tapAndWait(tester, find.byKey(const Key('judgeTrashConfirm-confirm')));
    await settle(tester);
    expect((await rowOf(viaJudge)).status, Status.trashed);
    await tapAndWait(tester, find.byKey(const Key('judgeExit')));
    await settle(tester);

    // 来源二：收件详情「移到回收站」（确认对话框）。id 留给旅程 6 恢复。
    deletedInboxTitle = '旅程-删除样例乙';
    deletedInboxId = await captureItem(tester, deletedInboxTitle);
    await tapAndWait(tester, find.byKey(Key('inbox-item-$deletedInboxId')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('detailDelete')));
    expect(
      find.byKey(const Key('detailDeleteConfirm-confirm')),
      findsOneWidget,
      reason: '详情删除先出确认对话框',
    );
    await tapAndWait(tester, find.byKey(const Key('detailDeleteConfirm-confirm')));
    await waitUntilGone(tester, find.byKey(const Key('detail-panel')));
    expect((await rowOf(deletedInboxId)).status, Status.trashed);

    // 回收站可见两条来源（列表入口全局唯一，沉淀页）。
    await goNav(tester, 3, 'boxes');
    await tapAndWait(tester, find.byKey(const Key('boxTrash')));
    await settle(tester);
    expect(inList('trashList', '旅程-删除样例甲'), findsOneWidget);
    expect(inList('trashList', deletedInboxTitle), findsOneWidget);
    await shot(tester, 'journeys-07-trash-sources');

    // 清除周期：开启 30 天、起算直写到 31 天前，重启后超期条目物理清除。
    final expiredId = await makeTrashProbe('旅程-清理探针-31天', 31);
    final freshId = await makeTrashProbe('旅程-清理探针-29天', 29);
    await setCleanupGate('30', 31);
    await launchApp(tester);
    await goNav(tester, 3, 'boxes');
    await tapAndWait(tester, find.byKey(const Key('boxTrash')));
    await settle(tester);
    expect(inList('trashList', '旅程-清理探针-31天'), findsNothing, reason: '超期物理清除');
    expect(inList('trashList', '旅程-清理探针-29天'), findsOneWidget, reason: '未超期保留');
    expect(inList('trashList', deletedInboxTitle), findsOneWidget, reason: '近期删除不受影响');
    final db1 = await openDb();
    expect(await db1.taskItemById(expiredId), isNull, reason: '超 30 天物理清除');
    expect(await db1.taskItemById(freshId), isNotNull, reason: '未超期保留');
    final tomb = await db1.customSelect(
      "SELECT recordID FROM tombstones WHERE recordType = 'task_item' AND recordID = ?",
      variables: [Variable.withString(expiredId)],
    ).get();
    await db1.close();
    expect(tomb, hasLength(1), reason: '物理清除留 tombstone');
    await shot(tester, 'journeys-08-purge-due');
    // purge 门控（配对设备确认后才物理清除）：源码只有文案没有检查（boxes.md
    // Gotchas），无可断言控件，本旅程不取证，结论按 FAIL 记入 report 总表。
  });

  testWidgets('旅程-批量完成与整批撤销：窗口内整批撤销回未完成，提交后撤销走补偿逐条反向迁移，退出多选后入口消失', (
    tester,
  ) async {
    await launchApp(tester);
    await goNav(tester, 0, 'actions');
    final idA = await newAction(tester, '旅程-批量甲');
    final idB = await newAction(tester, '旅程-批量乙');

    // 进多选（进入即全选当前列表），把目标之外的行全部点掉。
    await tapAndWait(tester, find.byKey(const Key('outline-action-multi')));
    await settle(tester);
    final db0 = await openDb();
    final allActive = await db0.customSelect(
      "SELECT id FROM task_items WHERE kind = 'action' AND status = 'active'",
    ).get();
    await db0.close();
    final targets = {idA, idB};
    for (final r in allActive) {
      final id = r.data['id'] as String;
      if (targets.contains(id)) continue;
      await scrollRowIntoView(tester, id);
      await tapAndWait(tester, find.byKey(Key('task-row-$id')));
    }
    await settle(tester);
    expect(
      tester.widget<Text>(find.byKey(const Key('selection-count'))).data,
      '已选择 2 项',
      reason: '目标行留在多选里',
    );

    // 批量标记完成：乐观完成态，多选保持，整批撤销条出现，窗口内不写库。
    await tapAndWait(tester, find.byKey(const Key('batch-complete')));
    await settle(tester);
    expect(find.byKey(const Key('selection-bar')), findsOneWidget);
    expect(
      inRoute('actions', find.text('上一次：已完成 2 项 · 撤销')),
      findsOneWidget,
      reason: '整批撤销条固定面板底部',
    );
    expect((await rowOf(idA)).status, Status.active, reason: '窗口内不写库');
    expect((await rowOf(idB)).status, Status.active);

    // 窗口内整批撤销：两行回未完成（无写入可撤），入口消失。
    await tapAndWait(tester, find.byKey(const Key('batch-undo')));
    await settle(tester);
    expect(inRoute('actions', find.text('上一次：已完成 2 项 · 撤销')), findsNothing);
    expect((await rowOf(idA)).status, Status.active);
    expect((await rowOf(idB)).status, Status.active);
    await shot(tester, 'journeys-09-batch-undone');

    // 不撤销再走一遍：真实时钟过窗口提交 archived；提交后整批撤销逐条反向迁移。
    await tapAndWait(tester, find.byKey(const Key('batch-complete')));
    await Future<void>.delayed(const Duration(milliseconds: 3400));
    await settle(tester);
    expect(await pollStatus(idA, 'archived'), 'archived');
    expect(await pollStatus(idB, 'archived'), 'archived');
    await waitUntilGone(tester, find.byKey(Key('task-row-$idA')));
    expect(find.byKey(const Key('selection-bar')), findsOneWidget, reason: '提交后多选保持');
    expect(
      inRoute('actions', find.text('上一次：已完成 2 项 · 撤销')),
      findsOneWidget,
    );
    await tapAndWait(tester, find.byKey(const Key('batch-undo')));
    await settle(tester);
    await waitFor(tester, find.byKey(Key('task-row-$idA')), reason: '补偿回列表');
    expect((await rowOf(idA)).status, Status.active, reason: '反向迁移 archived → active');
    expect((await rowOf(idB)).status, Status.active);

    // 退出多选（Esc）后撤销入口消失。
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.byKey(const Key('selection-bar')), findsNothing);
    expect(inRoute('actions', find.text('上一次：已完成 2 项 · 撤销')), findsNothing);
    await shot(tester, 'journeys-10-batch-compensated');
  });

  testWidgets('旅程-标签的传播：建组与子标签、编辑中打标签、按组筛选、重命名随新名、删除挂载消失、导出全路径 frontmatter', (
    tester,
  ) async {
    await launchApp(tester);
    final groupId = await createTag(tester, groupName: '工作', name: '工作');
    final deepId = await createTag(tester, childOf: groupId, name: '深排');
    final homeId = await createTag(tester, name: '在家中');

    final db0 = await openDb();
    final tags = await db0.allTags();
    await db0.close();
    expect(tags.firstWhere((t) => t.id == groupId).isGroup, isTrue, reason: '组也是标签');
    expect(tags.firstWhere((t) => t.id == deepId).parentID, groupId, reason: '子标签归属组');

    // 编辑中打标签：行动挂子标签「工作/深排」、组「工作」、独立「在家中」。
    await goNav(tester, 0, 'actions');
    final machineId = await idOf('列出候选机型与评测', Kind.action);
    final teacherId = await idOf('回复张老师关于家长会的事', Kind.action);
    final catId = await idOf('买猫粮', Kind.action);
    await attachTag(tester, machineId, deepId);
    await attachTag(tester, teacherId, groupId);
    await attachTag(tester, catId, homeId);

    // 按组筛选：组 = 挂组条目 ∪ 挂子标签条目。
    await tapAndWait(tester, find.byKey(const Key('tab-tagFilter')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(Key('tagFilter-$groupId')));
    await settle(tester);
    expect(inList('actionList', '列出候选机型与评测'), findsOneWidget, reason: '挂子标签条目入组');
    expect(inList('actionList', '回复张老师关于家长会的事'), findsOneWidget, reason: '挂组条目入组');
    expect(inList('actionList', '旅程-批量甲'), findsNothing, reason: '未挂标签条目不在组');
    await shot(tester, 'journeys-11-tag-filter');
    await tapAndWait(tester, find.byKey(const Key('tab-tagFilter-all')));
    await settle(tester);

    // 重命名随全部挂载条目生效（输入框预填旧名，enterText 整体替换）。
    await goNav(tester, 4, 'settings');
    await tapAndWait(tester, find.byKey(const Key('settings-category-tags')));
    await settle(tester);
    await scrollToAndTap(tester, 'renameTag-$homeId');
    await tester.enterText(find.byKey(const Key('promptInput')), '宅家');
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('promptConfirm')));
    await settle(tester);
    expect(inRoute('settings', find.text('#宅家')), findsOneWidget);
    expect(inRoute('settings', find.text('#在家中')), findsNothing, reason: '旧名消失');
    final dbR = await openDb();
    final renamed = await dbR.tagById(homeId);
    await dbR.close();
    expect(renamed!.name, '宅家', reason: 'id 不变只改名');

    // 删除（tombstone，无二次确认）：行消失，挂载条目的 chip 随之消失。
    await scrollToAndTap(tester, 'deleteTag-$homeId');
    await settle(tester);
    expect(inRoute('settings', find.text('#宅家')), findsNothing);
    final dbD = await openDb();
    final deleted = await dbD.tagById(homeId);
    final listed = await dbD.allTags();
    await dbD.close();
    expect(listed.where((t) => t.id == homeId), isEmpty, reason: 'allTags 过滤 deleted');
    expect(deleted!.deleted, isTrue, reason: '软删除留 tombstone');

    await goNav(tester, 0, 'actions');
    await scrollRowIntoView(tester, catId);
    expect(
      find.descendant(
        of: find.byKey(Key('task-row-$catId')),
        matching: find.text('#宅家'),
      ),
      findsNothing,
      reason: '删除后挂载条目的标签消失',
    );

    // 导出 frontmatter 全路径。前置直写 exportDir（原生目录对话框不可驱动）。
    final exportDir = '${evidenceDir().path}${Platform.pathSeparator}export';
    await Directory(exportDir).create(recursive: true);
    final dbE = await openDb();
    await dbE.metaSet('exportDir', exportDir);
    await dbE.close();
    await goNav(tester, 4, 'settings');
    // 导出行在「数据与导出」分类；设置页重进默认落「外观」，先切分类。
    await tapAndWait(tester, find.byKey(const Key('settings-category-dataExport')));
    await settle(tester);
    await scrollToAndTap(tester, 'exportNow');
    await waitFor(tester, find.byKey(const Key('exportDoneOk')), reason: '导出完成');
    await tapAndWait(tester, find.byKey(const Key('exportDoneOk')));
    await settle(tester);
    final machineFile = File(
      '$exportDir${Platform.pathSeparator}列出候选机型与评测-${machineId.substring(0, 8)}.md',
    );
    expect(machineFile.existsSync(), isTrue, reason: '导出文件存在：${machineFile.path}');
    expect(
      machineFile.readAsStringSync(),
      contains('tags: ["工作/深排"]'),
      reason: '组内子标签写全路径记法',
    );
    final teacherFile = File(
      '$exportDir${Platform.pathSeparator}回复张老师关于家长会的事-${teacherId.substring(0, 8)}.md',
    );
    expect(
      teacherFile.readAsStringSync(),
      contains('tags: ["工作"]'),
      reason: '根标签按名记法',
    );
    // 同步传播段（删除随同步在配对设备消失）BLOCKED：设备未配对，不进本测试。
    await shot(tester, 'journeys-12-tag-export');
  });

  testWidgets('旅程-恢复到收集与原路恢复：归档原路恢复回原盒子，项目降级到收集，回收站恢复回原处，两种迁移语义不同', (
    tester,
  ) async {
    await launchApp(tester);

    // 原路恢复：归档种子「预约年度体检」（行动）回行动，入口与恢复到收集不重叠。
    final checkupId = await idOf('预约年度体检');
    await openArchive(tester);
    await tester.ensureVisible(find.byKey(Key('archive-restore-$checkupId')));
    await tapAndWait(tester, find.byKey(Key('archive-restore-$checkupId')));
    await waitFor(tester, find.text('已恢复到「行动」'));
    final checkup = await rowOf(checkupId);
    expect(checkup.status, Status.active, reason: '原路恢复状态回活跃');
    expect(checkup.kind, Kind.action, reason: '回原盒子（行动）');

    // 恢复到收集：项目「五一家庭旅行」详情「降级到收件箱」。
    final tripId = await idOf('五一家庭旅行', Kind.project);
    await goNav(tester, 1, 'projects');
    await tapAndWait(tester, find.byKey(Key('project-row-$tripId')));
    await settle(tester);
    expect(
      tester.widget<Text>(find.byKey(const Key('projectDetailTitle'))).data,
      '五一家庭旅行',
      reason: 'demoteProject 作用于当前选中项目',
    );
    await tapAndWait(tester, find.byKey(const Key('demoteProject')));
    await settle(tester);
    expect(inList('projectList', '五一家庭旅行'), findsNothing, reason: '项目离场');
    final trip = await rowOf(tripId);
    expect(trip.kind, Kind.inbox, reason: '恢复到收集：kind 回 inbox');
    expect(trip.status, Status.inbox);
    expect(trip.parentID, isNull, reason: '脱离项目挂载');
    expect(trip.scheduledAt, isNull, reason: '清日程时间');
    await goNav(tester, 2, 'collect');
    expect(inList('inboxList', '五一家庭旅行'), findsOneWidget);
    await shot(tester, 'journeys-13-demote-to-inbox');

    // 回收站恢复回原处：旅程 3 经详情删除的收件样例回收件箱。
    await goNav(tester, 3, 'boxes');
    await tapAndWait(tester, find.byKey(const Key('boxTrash')));
    await settle(tester);
    expect(inList('trashList', deletedInboxTitle), findsOneWidget);
    await tapAndWait(tester, find.byKey(Key('restore-$deletedInboxId')));
    await waitUntilGone(tester, inList('trashList', deletedInboxTitle));
    final sample = await rowOf(deletedInboxId);
    expect(sample.kind, Kind.inbox, reason: '收集条目恢复回原处 = 收件箱');
    expect(sample.status, Status.inbox);
    expect(sample.trashedAt, isNull);
    expect(sample.statusBeforeTrash, isNull, reason: '恢复清 statusBeforeTrash');
    await goNav(tester, 2, 'collect');
    expect(inList('inboxList', deletedInboxTitle), findsOneWidget);
    await shot(tester, 'journeys-14-restore-paths');
  });

  testWidgets('旅程-离线全程（本机段）：收集 → 判断 → 完成 → 归档 → 原路恢复，全程侧栏「仅本地」', (
    tester,
  ) async {
    void expectLocalOnly() {
      expect(
        find.descendant(
          of: find.byKey(const Key('sync-status')),
          matching: find.text('仅本地'),
        ),
        findsOneWidget,
      );
    }

    await launchApp(tester);
    expectLocalOnly();
    expect(find.text('已同步'), findsNothing, reason: '全程无同步态');

    // 收集 → 判断（LIFO 首张）→ 行动。
    final offlineId = await captureItem(tester, '旅程-离线');
    await tapAndWait(tester, find.byKey(const Key('openJudge')));
    await settle(tester);
    await waitFor(tester, find.byKey(const Key('judgeCard')));
    expect(textOf(tester, 'judgeTitleField'), '旅程-离线');
    await tapAndWait(tester, find.byKey(const Key('judgeToAction')));
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('judgeConfirm')));
    await settle(tester);
    expect((await rowOf(offlineId)).kind, Kind.action);
    expectLocalOnly();
    await tapAndWait(tester, find.byKey(const Key('judgeExit')));
    await settle(tester);

    // 完成 → 归档 → 原路恢复。
    await goNav(tester, 0, 'actions');
    await completeRow(tester, offlineId);
    await waitUntilGone(tester, find.byKey(Key('task-row-$offlineId')));
    expect(await pollStatus(offlineId, 'archived'), 'archived');
    expectLocalOnly();
    await openArchive(tester);
    expect(inRoute('archive', find.text('旅程-离线')), findsOneWidget);
    await tester.ensureVisible(find.byKey(Key('archive-restore-$offlineId')));
    await tapAndWait(tester, find.byKey(Key('archive-restore-$offlineId')));
    await waitFor(tester, find.text('已恢复到「行动」'));
    expect(await pollStatus(offlineId, 'active'), 'active');
    await goNav(tester, 2, 'collect');
    expectLocalOnly();
    // 断网与之后的同步属 OS 能力 + 通道未实现，BLOCKED（data-sync.md Gotchas）；
    // App 无网络依赖，不改网络状态走完全程等价于离线。
    await shot(tester, 'journeys-15-offline-end-to-end');
  });
}
