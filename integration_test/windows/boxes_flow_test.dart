// Windows 桌面端沉淀页取证（P6 删除确认工作包）。
// 覆盖判据：AC-BOX-4（回收站列表入口仅沉淀一处；每个条目的详情面板都有「移到回收站」）、
// UX-BOX-12（详情面板「移到回收站」出确认对话框，取消不变、确认进回收站）、
// UI-SHELL-6（归档行可打开详情面板）+ UI-SHELL-16（归档详情也有删除键）。
// 其余沉淀判据（分区卡、视图切换、恢复、清空等）的配方见地图 features/boxes.md，尚未落地。
// 运行：.trae\skills\verify-monotask-windows\scripts\verify.ps1 drive -Module boxes
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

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

  /// 回收站计数（box-count-trash）当前文本。
  String trashCount(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const Key('box-count-trash')))
      .data!;

  testWidgets('AC-BOX-4：回收站列表入口只在沉淀页，其余主导航页没有 boxTrash / openTrashPage', (
    tester,
  ) async {
    await launchApp(tester);
    for (var i = 0; i < 5; i++) {
      if (i == 3) continue; // 沉淀页本身
      await tapAndWait(tester, find.byKey(Key('nav-item-$i')));
      await settle(tester);
      expect(
        find.byKey(const Key('boxTrash')),
        findsNothing,
        reason: 'nav-item-$i 上没有回收站入口',
      );
      expect(
        find.byKey(const Key('openTrashPage')),
        findsNothing,
        reason: 'nav-item-$i 上没有回收站整页入口',
      );
    }
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    expect(
      find.byKey(const Key('boxTrash')),
      findsOneWidget,
      reason: '回收站入口只在沉淀页',
    );
    await tapAndWait(tester, find.byKey(const Key('boxTrash')));
    await settle(tester);
    expect(find.byKey(const Key('trashList')), findsOneWidget);
    expect(inList('trashList', '过期的餐厅优惠海报'), findsOneWidget);
    await shot(tester, 'boxes-01-trash-entry');
  });

  testWidgets('AC-BOX-4 + UX-BOX-12 + UI-SHELL-16：someday 详情「移到回收站」出确认对话框，取消不写库，确认进回收站并从原列表消失', (
    tester,
  ) async {
    await launchApp(tester);
    final id = await idOf('学吉他');
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxSomeday')));
    await settle(tester);
    expect(inList('somedayList', '学吉他'), findsOneWidget);
    await tapAndWait(tester, inList('somedayList', '学吉他'));
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    expect(
      find.byKey(const Key('detailDelete')),
      findsOneWidget,
      reason: 'UI-SHELL-16：someday 详情也有「移到回收站」',
    );

    // 取消：不写库（UX-BOX-12 取消则不变）。
    await tapAndWait(tester, find.byKey(const Key('detailDelete')));
    expect(find.byKey(const Key('detailDeleteConfirm-confirm')), findsOneWidget);
    expect(
      find.text('「学吉他」会进入回收站，可从沉淀的回收站恢复'),
      findsOneWidget,
      reason: 'UI-SHELL-16：说明文案',
    );
    await tapAndWait(tester, find.byKey(const Key('detailDeleteConfirm-cancel')));
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsOneWidget, reason: '取消后面板不动');
    expect(inList('somedayList', '学吉他'), findsOneWidget);
    final db1 = await openDb();
    final afterCancel = await db1.taskItemById(id);
    await db1.close();
    expect(afterCancel!.status.name, 'active', reason: '取消则条目不动');
    expect(afterCancel.trashedAt, isNull, reason: '点取消后库没有写入');

    // 确认：进回收站并从原列表消失（UX-BOX-12）。
    await tapAndWait(tester, find.byKey(const Key('detailDelete')));
    await tapAndWait(tester, find.byKey(const Key('detailDeleteConfirm-confirm')));
    await settle(tester);
    expect(inList('somedayList', '学吉他'), findsNothing);
    final db2 = await openDb();
    final afterConfirm = await db2.taskItemById(id);
    await db2.close();
    expect(afterConfirm!.status.name, 'trashed');
    expect(afterConfirm.trashedAt, isNotNull);
    expect(afterConfirm.statusBeforeTrash, 'active');

    // 回收站列表出现该条，计数 +1（种子回收站已有 1 条）。
    await tapAndWait(tester, find.byKey(const Key('boxTrash')));
    await settle(tester);
    expect(inList('trashList', '学吉他'), findsOneWidget);
    expect(trashCount(tester), '2');
    await shot(tester, 'boxes-02-someday-trashed');
  });

  testWidgets('UX-BOX-12：参考资料详情「移到回收站」确认后进回收站', (tester) async {
    await launchApp(tester);
    final id = await idOf('证件扫描件存档');
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxReference')));
    await settle(tester);
    expect(inList('referenceList', '证件扫描件存档'), findsOneWidget);
    await tapAndWait(tester, inList('referenceList', '证件扫描件存档'));
    await settle(tester);
    expect(
      find.byKey(const Key('detailDelete')),
      findsOneWidget,
      reason: 'UI-SHELL-16：reference 详情也有「移到回收站」',
    );
    await tapAndWait(tester, find.byKey(const Key('detailDelete')));
    await tapAndWait(tester, find.byKey(const Key('detailDeleteConfirm-confirm')));
    await settle(tester);
    expect(inList('referenceList', '证件扫描件存档'), findsNothing);
    final db = await openDb();
    final row = await db.taskItemById(id);
    await db.close();
    expect(row!.status.name, 'trashed');
    expect(trashCount(tester), '3');
  });

  testWidgets('UI-SHELL-6 + UI-SHELL-16：归档条目行打开详情面板，详情有「移到回收站」，确认进回收站', (
    tester,
  ) async {
    await launchApp(tester);
    final id = await idOf('续订域名');
    await tapAndWait(tester, find.byKey(const Key('nav-item-3')));
    await settle(tester);
    await tapAndWait(tester, find.byKey(const Key('boxArchive')));
    await settle(tester);
    expect(find.text('2 条已归档'), findsOneWidget);
    await tapAndWait(tester, find.byKey(const Key('openArchivePage')));
    await settle(tester);
    expect(find.byKey(const Key('route-archive')), findsOneWidget);

    // UI-SHELL-6：点归档条目行打开详情面板。
    await tapAndWait(tester, find.byKey(Key('archive-open-$id')));
    await settle(tester);
    expect(find.byKey(const Key('detail-panel')), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const Key('detail-panel')), matching: find.text('续订域名')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('detailDelete')),
      findsOneWidget,
      reason: 'UI-SHELL-16：归档详情也有「移到回收站」',
    );
    await shot(tester, 'boxes-03-archive-detail');

    await tapAndWait(tester, find.byKey(const Key('detailDelete')));
    await tapAndWait(tester, find.byKey(const Key('detailDeleteConfirm-confirm')));
    await settle(tester);
    expect(
      inRoute('archive', find.text('续订域名')),
      findsNothing,
      reason: '确认后从归档列表消失',
    );
    final db = await openDb();
    final row = await db.taskItemById(id);
    await db.close();
    expect(row!.status.name, 'trashed');
    expect(row.statusBeforeTrash, 'archived');

    // 回沉淀页核对回收站计数（归档页没有分区卡计数）。
    await tapAndWait(tester, find.byKey(const Key('page-back')));
    await settle(tester);
    expect(find.byKey(const Key('route-boxes')), findsOneWidget);
    expect(trashCount(tester), '4');
    await shot(tester, 'boxes-04-archive-trashed');
  });
}
