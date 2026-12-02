import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/tag_service.dart';
import 'package:monotask/domain/transition.dart';
import 'package:monotask/main.dart';

import 'golden_support.dart';

/// 项目页 golden，对照 design/pages/04-项目（浅色整窗 1440x900）与
/// 12-深色主题-p03（深色）。项目卡列表（选中行 accentSoft）+ 子行动卡
/// （完成圈 / 今天 20:00）+ 右栏详情。预计日期用固定远期 2027-03-01
/// （scheduleLabel 渲染「2027年3月1日」，不随运行日漂移）。
void main() {
  Future<void> shoot(WidgetTester tester, bool dark) async {
    final db = AppDatabase.memory();
    await db.metaSet('archiveMode', 'manual');
    final ts = TransitionService(db);
    final tagSvc = TagService(db);
    final now = DateTime.now();
    int at(int dayOffset, int h, int m) => DateTime(
      now.year,
      now.month,
      now.day + dayOffset,
      h,
      m,
    ).millisecondsSinceEpoch;
    int farDate() => DateTime(2027, 3, 1, 9).millisecondsSinceEpoch;

    Future<void> child(
      String projectID,
      String title, {
      bool done = false,
      int? scheduledAt,
      required int updatedAt,
    }) async {
      final c = await db.createItem(
        kind: Kind.action,
        title: title,
        parentID: projectID,
        scheduledAt: scheduledAt,
      );
      if (done) {
        await ts.complete(c.id);
      }
      await (db.update(db.taskItems)..where((t) => t.id.equals(c.id))).write(
        TaskItemsCompanion(updatedAt: Value(updatedAt)),
      );
    }

    final p1 = await db.createItem(
      kind: Kind.project,
      title: '装修书房',
      scheduledAt: farDate(),
    );
    await (db.update(db.taskItems)..where((t) => t.id.equals(p1.id))).write(
      TaskItemsCompanion(updatedAt: Value(at(0, 10, 0))),
    );
    final home = await tagSvc.createTag(name: '在家中');
    await tagSvc.attachTags(p1.id, [home.id]);
    await child(p1.id, '确定书桌位置与尺寸', done: true, updatedAt: at(0, 9, 0));
    await child(p1.id, '订书架（宜家毕利）', done: true, updatedAt: at(0, 9, 1));
    await child(p1.id, '预约电工加装插座', done: true, updatedAt: at(0, 9, 2));
    await child(p1.id, '墙面刷新选色卡', done: true, updatedAt: at(0, 9, 3));
    await child(p1.id, '清理旧书捐赠', done: true, updatedAt: at(0, 9, 4));
    await child(
      p1.id,
      '采购显示器支架',
      scheduledAt: at(0, 20, 0),
      updatedAt: at(0, 8, 30),
    );
    await child(p1.id, '布线：网线 + 电源', updatedAt: at(0, 8, 20));
    await child(p1.id, '安装暖白灯带', updatedAt: at(0, 8, 10));
    await child(p1.id, '软装：绿植 + 挂画', updatedAt: at(0, 8, 0));

    final p2 = await db.createItem(
      kind: Kind.project,
      title: '季度税务申报',
      scheduledAt: farDate(),
    );
    await (db.update(db.taskItems)..where((t) => t.id.equals(p2.id))).write(
      TaskItemsCompanion(updatedAt: Value(at(-1, 14, 0))),
    );
    final work = await tagSvc.createTag(name: '工作');
    await tagSvc.attachTags(p2.id, [work.id]);
    await child(p2.id, '整理进项发票', done: true, updatedAt: at(-1, 10, 0));

    final p3 = await db.createItem(kind: Kind.project, title: '搭建家庭 NAS');
    await (db.update(db.taskItems)..where((t) => t.id.equals(p3.id))).write(
      TaskItemsCompanion(updatedAt: Value(at(-2, 9, 0))),
    );

    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(loadGoldenFonts);
    await tester.pumpWidget(
      goldenHarness(
        dark: dark,
        child: MonotaskApp(
          db: db,
          themeMode: ValueNotifier(dark ? ThemeMode.dark : ThemeMode.light),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav-item-1')));
    await tester.pumpAndSettle();
    // 选中首个项目并打开右栏详情（04 p00 三栏状态）。
    await tester.tap(find.byKey(Key('project-row-${p1.id}')));
    await tester.pumpAndSettle();
    await expectGolden(
      tester,
      'goldens/projects_page.${dark ? 'dark' : 'light'}.png',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    await db.close().catchError((_) {});
  }

  testWidgets('项目页 · 浅色', (tester) => shoot(tester, false));

  testWidgets('项目页 · 深色（12-深色主题-p03）', (tester) => shoot(tester, true));
}
