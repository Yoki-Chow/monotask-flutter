// Windows 桌面端归档页取证（P10 循环序列工作包）。
// 覆盖判据：AC-ARC-7（循环旧实例恢复的序列规则：序列末端可恢复、更早实例被拒、
// 批量跳过并在结果里点名）、UX-ARC-7、UI-ARC-4（恢复控件禁用态 + 提示「已有后续实例」）、
// UI-ARC-8（结果提示点名）。二开库断言后继实例 spawnedFromID 与回收站回滚。
// 其余归档判据（检索、排序、懒加载等）的配方见地图 features/archive.md，尚未落地。
// 运行：.trae\skills\verify-monotask-windows\scripts\verify.ps1 drive -Module archive
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart' show Tooltip;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/domain/enums.dart';

import 'harness.dart';

void main() {
  windowsBinding();

  Future<String> idOf(String title) async {
    final db = await openDb();
    final rows = await db.searchItems(title);
    await db.close();
    expect(rows, hasLength(1), reason: '种子唯一性：$title');
    return rows.single.id;
  }

  Future<void> goActions(WidgetTester tester) async {
    await tapAndWait(tester, find.byKey(const Key('nav-item-0')));
    await settle(tester);
    expect(find.byKey(const Key('route-actions')), findsOneWidget);
  }

  /// 种子归档入口序列（地图 archive.md：沉淀页 → 归档卡 → 打开归档）。
  Future<void> openArchive(WidgetTester tester) async {
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxArchive')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('openArchivePage')));
    await settle(tester);
    expect(find.byKey(const Key('route-archive')), findsOneWidget);
  }

  /// 完成一条行动并真实时钟过撤销窗口（提交点），循环实例随后继物化。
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

  /// 库里「每周复盘」全部实例（唯一种子循环行动，title 各实例相同）。
  Future<List<({String id, String status, String? spawnedFromID})>>
      weeklyRows() async {
    final db = await openDb();
    final rows = await db.customSelect(
      "SELECT id, status, spawnedFromID FROM task_items "
      "WHERE title = '每周复盘'",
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

  testWidgets('AC-ARC-7 + UI-ARC-8：批量恢复跳过不可恢复的更早实例并在结果里点名，序列末端恢复时后继软删进回收站', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);

    // 造链条 i1 → i2 → i3：连完两次，i1、i2 进归档，i3 活跃。
    final i1 = (await weeklyRows())
        .singleWhere((r) => r.status == 'active')
        .id;
    await completeRow(tester, i1);
    final i2 =
        (await weeklyRows()).singleWhere((r) => r.spawnedFromID == i1).id;
    // P10 验收：二开库断言后继实例的 spawnedFromID 指向旧实例。
    expect(i2, isNot(i1), reason: 'AC-ACT-4 新实例新 UUID');
    await completeRow(tester, i2);
    final rows = await weeklyRows();
    final i3 = rows.singleWhere((r) => r.spawnedFromID == i2).id;
    expect(rows.singleWhere((r) => r.id == i3).status, 'active');
    expect(
      rows.singleWhere((r) => r.id == i2).spawnedFromID,
      i1,
      reason: '前驱指针逐环落库',
    );

    // 归档里同时勾选 i1（更早，不可恢复）与 i2（序列末端），批量恢复。
    await openArchive(tester);
    await tester.ensureVisible(find.byKey(Key('archive-select-$i1')));
    await tapAndWait(tester, find.byKey(Key('archive-select-$i1')));
    await settle(tester);
    await tester.ensureVisible(find.byKey(Key('archive-select-$i2')));
    await tapAndWait(tester, find.byKey(Key('archive-select-$i2')));
    await settle(tester);
    expect(find.text('批量恢复 2'), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('bulkRestore')));
    // 恢复要写库（写库时延偶发 >300ms），可见终态用有界等待。
    await waitFor(
      tester,
      find.text('已恢复 1 条，1 条未能恢复'),
      reason: 'UI-ARC-8 批量结果提示含跳过数',
    );
    expect(find.text('不可恢复：每周复盘'), findsOneWidget,
        reason: 'UI-ARC-8 不可恢复条目在结果里点名');
    await waitUntilGone(
      tester,
      find.byKey(Key('archive-restore-$i2')),
      reason: '序列末端恢复后离开归档',
    );
    expect(find.byKey(Key('archive-restore-$i1')), findsOneWidget,
        reason: '更早实例不可恢复，留在归档');
    await shot(tester, 'archive-01-batch-restore-skip-named');

    final db2 = await openDb();
    final r1 = await db2.taskItemById(i1);
    final r2 = await db2.taskItemById(i2);
    final r3 = await db2.taskItemById(i3);
    await db2.close();
    expect(r1!.status, Status.archived, reason: 'AC-ARC-7 更早实例保持归档');
    expect(r2!.status, Status.active, reason: 'AC-ARC-7 恢复实例 2 回活跃');
    expect(r2.archivedAt, isNull, reason: '恢复清归档时间');
    expect(r3!.status, Status.trashed, reason: 'AC-ARC-7 恢复时后继进回收站');
    expect(r3.statusBeforeTrash, 'active', reason: '系统回滚：回收站内可恢复');
    expect(r3.spawnedFromID, i2, reason: '回滚的后继实例前驱指针不变');
  });

  testWidgets('AC-ARC-7 + UX-ARC-7 + UI-ARC-4：序列末端「原路恢复」可用，更早实例置灰禁用并提示「已有后续实例」', (
    tester,
  ) async {
    await launchApp(tester);
    await goActions(tester);

    // 上条测试后 i2 已回活跃；再完成它 → i2 归档、i4 物化。此时归档里
    // i1（更早，后继 i2 archived → 拒绝）与 i2（序列末端，后继 i4 active → 可恢复）。
    final i2 = (await weeklyRows())
        .singleWhere((r) => r.status == 'active')
        .id;
    await completeRow(tester, i2);
    final rows = await weeklyRows();
    final i1 = rows
        .singleWhere((r) => r.status == 'archived' && r.spawnedFromID == null)
        .id;
    final i4 = rows
        .singleWhere((r) => r.status == 'active' && r.spawnedFromID == i2)
        .id;

    await openArchive(tester);

    // 更早实例 i1：恢复控件置灰禁用 + tooltip「已有后续实例」（UI-ARC-4）。
    final colors = routeColors(tester, 'archive');
    final blocked = find.byKey(Key('archive-restore-$i1'));
    expect(
      tester.widget<GestureDetector>(blocked).onTap,
      isNull,
      reason: 'UI-ARC-4 更早实例恢复控件禁用',
    );
    expect(
      tester
          .widget<Text>(
            find.descendant(of: blocked, matching: find.text('原路恢复')),
          )
          .style
          ?.color,
      colors.custom['textFaint'],
      reason: 'UI-ARC-4 禁用态置灰',
    );
    expect(
      find.ancestor(
        of: blocked,
        matching: find.byWidgetPredicate(
          (w) => w is Tooltip && w.message == '已有后续实例',
        ),
      ),
      findsOneWidget,
      reason: 'UI-ARC-4 禁用态挂「已有后续实例」提示',
    );
    final hover = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await hover.addPointer(location: tester.getCenter(blocked));
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await settle(tester);
    expect(find.text('已有后续实例'), findsOneWidget, reason: '悬停出提示');
    await hover.removePointer();
    await shot(tester, 'archive-02-restore-disabled-tooltip');

    // 序列末端 i2：控件可用；恢复后 i2 回活跃，后继 i4 进回收站。
    // 后继计数流就绪前该控件短暂呈禁用态（计数缺省按 0 判），先有界等它转可用。
    Finder endControl() => find.byKey(Key('archive-restore-$i2'));
    var endOnTap = tester.widget<GestureDetector>(endControl()).onTap;
    for (var i = 0; i < 25 && endOnTap == null; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      endOnTap = tester.widget<GestureDetector>(endControl()).onTap;
    }
    expect(endOnTap, isNotNull, reason: 'UI-ARC-4 序列末端恢复可用');
    await tester.ensureVisible(endControl());
    await tapAndWait(tester, endControl());
    await waitFor(
      tester,
      find.text('已恢复到「行动」'),
      reason: 'UI-ARC-8 单条恢复 toast',
    );
    expect(find.text('每周复盘 · 原路恢复'), findsOneWidget);
    await waitUntilGone(tester, endControl());
    expect(find.byKey(Key('archive-restore-$i1')), findsOneWidget,
        reason: '被拒实例不受影响');

    final db2 = await openDb();
    final r1 = await db2.taskItemById(i1);
    final r2 = await db2.taskItemById(i2);
    final r4 = await db2.taskItemById(i4);
    await db2.close();
    expect(r1!.status, Status.archived);
    expect(r2!.status, Status.active, reason: 'AC-ARC-7 撤销 2 回活跃');
    expect(r2.archivedAt, isNull);
    expect(r4!.status, Status.trashed, reason: 'AC-ARC-7 后继软删进回收站');
    expect(r4.statusBeforeTrash, 'active');

    // 回收站可见被回滚的后继（系统路径，不经用户确认）。
    await tapAndWait(tester, find.byKey(const Key('page-back')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxTrash')));
    await waitFor(tester, inList('trashList', '每周复盘'),
        reason: '后继实例软删进回收站');
    await shot(tester, 'archive-03-end-restored-successor-trashed');
  });

  testWidgets('UI-ARC-3 + UI-ARC-9：归档行呈现类型字、标题、「完成了 MM-dd」与原路恢复控件', (
    tester,
  ) async {
    await launchApp(tester);
    await openArchive(tester);

    // 种子归档两条：行内「完成了 MM-dd」都是两位月两位日的格式（补零逻辑的
    // 单位数月份证明在主机侧 test/review_archive_test.dart，真实时钟在 12 月
    // 造不出个位月）。
    final archiveCard = find.byKey(const Key('archiveCard'));
    expect(inList('archiveCard', '预约年度体检'), findsOneWidget);
    expect(inList('archiveCard', '续订域名'), findsOneWidget);
    expect(find.descendant(of: archiveCard, matching: find.text('行动')), findsWidgets);
    final labels = tester
        .widgetList<Text>(
          find.descendant(of: archiveCard, matching: find.textContaining('完成了 ')),
        )
        .toList();
    expect(
      labels.length,
      greaterThanOrEqualTo(2),
      reason: '种子两条 + 前面测试可能新增的归档，各有「完成了 MM-dd」',
    );
    for (final t in labels) {
      expect(
        RegExp(r'^完成了 \d{2}-\d{2}$').hasMatch(t.data ?? ''),
        isTrue,
        reason: 'UI-ARC-9「完成了 MM-dd」两位月两位日（实际值 ${t.data}）',
      );
    }
    final checkupId = await idOf('预约年度体检');
    expect(find.byKey(Key('archive-restore-$checkupId')), findsOneWidget,
        reason: 'UI-ARC-3 行尾「原路恢复」');
    await shot(tester, 'archive-04-row-mmdd');
  });
}
