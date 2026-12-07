import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/tag_service.dart';
import 'package:monotask/ui/boxes/boxes_page.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadTheme;

import 'golden_support.dart';

/// 未来可能会页 golden。2026-12-07 文档改版（UI-SHELL-2 / boxes.md）取消沉淀
/// 汇总页后，本文件改渲染新的「未来可能会」独立页面（侧栏「沉淀」分区入口）。
/// 注意：goldens/boxes_page.{light,dark}.png 基线画的是已取消的旧汇总页，
/// 页面按文档改动后这里预期 FAIL（.failed.png 落源码树与证据目录）；
/// 重录基线由审核工人按 docs/ui/windows/boxes.md 截图验证通过后手动执行。
void main() {
  Future<void> shoot(WidgetTester tester, bool dark) async {
    final db = AppDatabase.memory();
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
            child: SomedayPage(db: db, onExit: () {}, onOpenDetail: (_) {}),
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

  testWidgets('未来可能会页 · 浅色', (tester) => shoot(tester, false));

  testWidgets('未来可能会页 · 深色（12-深色主题）', (tester) => shoot(tester, true));
}
