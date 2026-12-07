// Windows 桌面端判断页取证（P6 删除确认工作包 + P12 剩余规格缺口条目 5）。
// 覆盖判据：AC-JDG-7（普通模式归类「垃圾箱」先出确认对话框）、
// AC-JDG-10（引导终点「垃圾箱」先出确认对话框，取消不过审）、
// AC-JDG-3 / UI-JDG-11（已挂项目的条目归类不提供「未来可能会 / 垃圾箱 / 项目」）。
// 其余判断判据（五选分流、撤销、LIFO/FIFO、引导各分支等）的配方见地图 features/judge.md，尚未落地。
// 运行：.trae\skills\verify-monotask-windows\scripts\verify.ps1 drive -Module judge
import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:uuid/uuid.dart';

import 'harness.dart';

void main() {
  windowsBinding();

  testWidgets('AC-JDG-7：归类「垃圾箱」先出确认对话框，取消仍在待判断（不写库），确认过卡进回收站', (
    tester,
  ) async {
    await launchApp(tester);
    // 队列顺序不写死（种子同毫秒落库时按 id 兜底）：二开库取 inboxSnapshot 的第一张。
    final db0 = await openDb();
    final snapshot = await db0.inboxSnapshot();
    await db0.close();
    expect(snapshot, isNotEmpty, reason: '种子收件箱非空');
    final first = snapshot.first;

    await tapAndWait(tester, find.byKey(const Key('openJudge')));
    await settle(tester);
    expect(find.byKey(const Key('route-judge')), findsOneWidget);
    await waitFor(
      tester,
      find.byKey(const Key('judgeCard')),
      reason: '进入判断后首张判断卡出现',
    );
    await shot(tester, 'judge-01-card');

    // 选中不落库；确认先出对话框（UI-SHELL-15）。
    await tapAndWait(tester, find.byKey(const Key('judgeToTrash')));
    await tapAndWait(tester, find.byKey(const Key('judgeConfirm')));
    expect(
      find.byKey(const Key('judgeTrashConfirm-confirm')),
      findsOneWidget,
      reason: 'AC-JDG-7：归类选「垃圾箱」确认过卡前出确认对话框',
    );
    expect(
      find.text('「${first.title}」会进入回收站，可从沉淀的回收站恢复'),
      findsOneWidget,
      reason: '对话框说明带当前卡标题',
    );

    // 取消：不写库，条目仍在待判断，判断卡不推进。
    await tapAndWait(tester, find.byKey(const Key('judgeTrashConfirm-cancel')));
    await settle(tester);
    final db1 = await openDb();
    final afterCancel = await db1.taskItemById(first.id);
    await db1.close();
    expect(afterCancel!.status.name, 'inbox', reason: 'AC-JDG-7：点取消则条目仍在待判断');
    expect(afterCancel.trashedAt, isNull, reason: '点取消后库没有写入');
    expect(find.byKey(const Key('judgeCard')), findsOneWidget, reason: '取消后不推进');

    // 再确认：落库进回收站并过卡。
    await tapAndWait(tester, find.byKey(const Key('judgeConfirm')));
    await tapAndWait(tester, find.byKey(const Key('judgeTrashConfirm-confirm')));
    await settle(tester);
    final db2 = await openDb();
    final afterConfirm = await db2.taskItemById(first.id);
    await db2.close();
    expect(afterConfirm!.status.name, 'trashed');
    expect(afterConfirm.trashedAt, isNotNull);
    await shot(tester, 'judge-02-trash-confirmed');

    // 界面佐证：回收站里出现该条（回收站列表入口只在沉淀，AC-BOX-4）。
    await tapAndWait(tester, find.byKey(const Key('judgeExit')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxTrash')));
    await settle(tester);
    expect(inList('trashList', first.title), findsOneWidget);
  });

  testWidgets('AC-JDG-10：引导答「垃圾箱」先出确认对话框，取消不过审（不写库），确认过审进回收站', (
    tester,
  ) async {
    await launchApp(tester);
    // 上一条测试已送一张进回收站；此刻队列首张取剩余收件箱的 inboxSnapshot 第一张。
    final db0 = await openDb();
    final snapshot = await db0.inboxSnapshot();
    await db0.close();
    expect(snapshot, isNotEmpty, reason: '上一条只消费了一张，收件箱仍有种子');
    final first = snapshot.first;

    await tapAndWait(tester, find.byKey(const Key('openJudge')));
    await settle(tester);
    await waitFor(tester, find.byKey(const Key('judgeCard')));
    await tapAndWait(tester, find.byKey(const Key('choice-judgeMode-guide')));
    await settle(tester);
    expect(find.text('这是什么？需要采取行动吗？'), findsOneWidget);

    await tapAndWait(tester, find.byKey(const Key('guideQ1NoAction')));
    await settle(tester);
    expect(find.text('需要归入什么？'), findsOneWidget);

    // 引导终点「垃圾箱」：先出确认对话框；取消 = 不过审，停在当前问。
    await tapAndWait(tester, find.byKey(const Key('guideQ1bTrash')));
    expect(
      find.byKey(const Key('judgeTrashConfirm-confirm')),
      findsOneWidget,
      reason: 'AC-JDG-10：引导答垃圾箱先出确认对话框',
    );
    await tapAndWait(tester, find.byKey(const Key('judgeTrashConfirm-cancel')));
    await settle(tester);
    final db1 = await openDb();
    final afterCancel = await db1.taskItemById(first.id);
    await db1.close();
    expect(afterCancel!.status.name, 'inbox', reason: 'AC-JDG-10：取消则不过审');
    expect(afterCancel.trashedAt, isNull, reason: '点取消后库没有写入');
    expect(find.text('需要归入什么？'), findsOneWidget, reason: '取消后停在当前问');
    await shot(tester, 'judge-03-guide-trash-cancel');

    // 确认：进回收站并过审（进下一张）。
    await tapAndWait(tester, find.byKey(const Key('guideQ1bTrash')));
    await tapAndWait(tester, find.byKey(const Key('judgeTrashConfirm-confirm')));
    await settle(tester);
    final db2 = await openDb();
    final afterConfirm = await db2.taskItemById(first.id);
    final queueCount = (await db2.inboxSnapshot()).length;
    await db2.close();
    expect(afterConfirm!.status.name, 'trashed');
    expect(afterConfirm.trashedAt, isNotNull);
    expect(queueCount, snapshot.length - 1, reason: '确认后过审，队列推进一张');
    await shot(tester, 'judge-04-guide-trash-confirmed');
  });

  testWidgets('AC-JDG-3 + UI-JDG-11：已挂项目的条目归类不提供「未来可能会 / 垃圾箱 / 项目」三项，等待与行动仍可选', (
    tester,
  ) async {
    await launchApp(tester);
    // 前置直写（非用户路径）：Windows 上收件条目经用户路径不会带 parentID
    //（判断撤销 / 回炉都清挂载），AC-JDG-3 的前置状态只能直写制造。
    // 行为本身（五选按 parentID 收窄归类行）是真实 UI 路径。
    final db0 = await openDb();
    final project = (await db0.searchItems(
      '换新笔记本电脑',
    )).singleWhere((p) => p.kind == Kind.project);
    final id = const Uuid().v4();
    await db0
        .into(db0.taskItems)
        .insert(
          TaskItemsCompanion.insert(
            id: id,
            kind: Kind.inbox,
            title: '已挂项目的收件条目',
            status: Status.inbox,
            parentID: Value(project.id),
            hlc: db0.hlcClock.tick().value,
            // updatedAt 取当前时刻：LIFO 队列最新在前，这张排第一张。
            updatedAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
    await db0.close();

    await tapAndWait(tester, find.byKey(const Key('openJudge')));
    await settle(tester);
    await waitFor(
      tester,
      find.descendant(
        of: find.byKey(const Key('judgeCard')),
        matching: find.text('已挂项目的收件条目'),
      ),
      reason: '直写条目是队列首张',
    );

    // 互斥：三行不渲染（含「项目」展开的项目列表）。
    expect(find.byKey(const Key('judgeToSomeday')), findsNothing,
        reason: 'AC-JDG-3 不提供「未来可能会」');
    expect(find.byKey(const Key('judgeToTrash')), findsNothing,
        reason: 'AC-JDG-3 不提供「垃圾箱」');
    expect(find.byKey(const Key('judgePickProject')), findsNothing,
        reason: 'AC-JDG-3 不提供「项目」');
    expect(find.byKey(const Key('judgeNewProject')), findsNothing);
    // 行动与等待仍可选。
    expect(find.byKey(const Key('judgeToAction')), findsOneWidget);
    expect(find.byKey(const Key('judgeToWaiting')), findsOneWidget);
    await shot(tester, 'judge-05-mutex-locked');

    // 归类「行动」确认：落库保留原挂载（parentID 不变）。
    await tapAndWait(tester, find.byKey(const Key('judgeToAction')));
    await tester.pump();
    await tapAndWait(tester, find.byKey(const Key('judgeConfirm')));
    await settle(tester);
    final db1 = await openDb();
    final row = await db1.taskItemById(id);
    await db1.close();
    expect(row!.kind, Kind.action);
    expect(row.status, Status.active);
    expect(row.parentID, project.id, reason: '归类只改 kind/status，挂载不动');
    await shot(tester, 'judge-06-mutex-classified');
  });

  testWidgets('UI-JDG-4 + UX-JDG-8 + UX-SET-6：减压出口开关开启且宽布局才显示，点击退出判断且卡片不动', (
    tester,
  ) async {
    await launchApp(tester);
    // 设置「收集」分类打开「收件箱减压出口」开关。
    await tapAndWait(tester, find.byKey(const Key('nav-item-4')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('settings-category-collect')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('settings-reliefExit')));
    await settle(tester);
    final db0 = await openDb();
    expect(await db0.metaGet('reliefExit'), '1', reason: '开关即时持久化');
    await db0.close();

    // 回收集页进判断：宽布局（1440×900）下 judgeRelief 可见。
    await tapAndWait(tester, find.byKey(const Key('nav-item-2')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('openJudge')));
    await settle(tester);
    await waitFor(
      tester,
      find.byKey(const Key('judgeRelief')),
      reason: 'UI-JDG-4 设置开启且宽布局才显示',
    );

    // 点击：退出判断回收集页，当前卡不动（仍是 inbox）。
    // 前面的测试消耗过种子，收件箱剩余条数不写死，按当前卡标题断言。
    final cardTitle = textOf(tester, 'judgeTitleField');
    await tapAndWait(tester, find.byKey(const Key('judgeRelief')));
    await settle(tester);
    expect(find.byKey(const Key('route-collect')), findsOneWidget);
    final db1 = await openDb();
    final snapshot = await db1.inboxSnapshot();
    final flag = await db1.metaGet('reliefExit');
    await db1.close();
    expect(flag, '1');
    expect(
      snapshot.where((e) => e.title == cardTitle).length,
      1,
      reason: '减压出口只退出，当前卡仍是收件待判断',
    );
    await shot(tester, 'judge-07-relief-exit-wide');
  });
}
