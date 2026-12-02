import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/tag_service.dart';
import 'package:monotask/domain/transition.dart';
import 'package:monotask/ui/boxes/boxes_page.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadTheme;

import 'golden_support.dart';

/// 沉淀页 golden，对照 design/pages/05-沉淀（浅色）与 12-深色主题-p04（深色）：
/// 头部分段控件 卡片/列表、四张分区卡（未来可能会选中）、未来可能会详情
/// （条目行 + 回炉 / 升级为行动）、底部 回顾 / 统计 入口条。
/// 列表视图 / 回收站选中 / 回收站空变体不再单独出图；同步失败无同步通道不落。
void main() {
  Future<void> shoot(WidgetTester tester, bool dark) async {
    final db = AppDatabase.memory();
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

    Future<TaskItem> seed(
      Kind kind,
      String title, {
      String? note,
      required int updatedAt,
    }) async {
      final item = await db.createItem(kind: kind, title: title, note: note);
      await (db.update(db.taskItems)..where((t) => t.id.equals(item.id))).write(
        TaskItemsCompanion(updatedAt: Value(updatedAt)),
      );
      return item;
    }

    final work = await tagSvc.createTag(name: '工作', isGroup: true);
    await tagSvc.createTag(name: '周末');
    await tagSvc.createTag(name: '精力充沛时');
    await tagSvc.createTag(name: '在家中');
    await tagSvc.createTag(name: '深排', parentID: work.id);
    await tagSvc.createTag(name: '复盘', parentID: work.id);

    await seed(
      Kind.someday,
      '学一遍 Figma 组件进阶用法',
      updatedAt: at(0, 10, 0),
    );
    await seed(
      Kind.someday,
      '用 NAS 跑 Home Assistant',
      updatedAt: at(0, 9, 30),
    );
    await seed(
      Kind.someday,
      '写一篇 GTD 工具对比文',
      updatedAt: at(0, 9, 0),
    );
    // 设计稿 someday 行画了 #工作 chip，但 tags.md 契约只有行动与项目可挂标签，
    // someday 行实际永远无标签 chip（DECISIONS 同日条目）。
    await seed(
      Kind.reference,
      'APPrise 管径对照表.pdf',
      updatedAt: at(0, 8, 30),
    );
    final t1 = await seed(
      Kind.reference,
      '过期的优惠券截图',
      note: '10 月到期的消费券图片',
      updatedAt: at(0, 8, 0),
    );
    await ts.trash(t1.id);
    await db.metaSet('trashCycleDays', '30');

    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(loadGoldenFonts);
    await tester.pumpWidget(
      goldenHarness(
        dark: dark,
        size: const Size(1196, 860),
        child: Builder(
          builder: (context) => ColoredBox(
            color: ShadTheme.of(context).colorScheme.background,
            child: BoxesPage(db: db, onOpenDetail: (_) {}),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    await expectGolden(
      tester,
      'goldens/boxes_page.${dark ? 'dark' : 'light'}.png',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    await db.close().catchError((_) {});
  }

  testWidgets('沉淀页 · 浅色', (tester) => shoot(tester, false));

  testWidgets('沉淀页 · 深色（12-深色主题-p04）', (tester) => shoot(tester, true));
}
