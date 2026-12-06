// Windows 桌面端判断页取证（P6 删除确认工作包）。
// 覆盖判据：AC-JDG-7（普通模式归类「垃圾箱」先出确认对话框）、
// AC-JDG-10（引导终点「垃圾箱」先出确认对话框，取消不过审）。
// 其余判断判据（五选分流、撤销、LIFO/FIFO、引导各分支等）的配方见地图 features/judge.md，尚未落地。
// 运行：.trae\skills\verify-monotask-windows\scripts\verify.ps1 drive -Module judge
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
