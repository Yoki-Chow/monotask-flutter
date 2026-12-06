import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/transition.dart';
import 'package:monotask/ui/boxes/archive_page.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadTheme;

import 'golden_support.dart';

/// 归档页浅色 golden，对照 design/pages/11-归档 基础页（内容区 1196x860）：
/// 归档内检索（SearchBox）、时间 倒序、批量恢复、月度时间线（行 = 多选圈 +
/// 类型 + 标题 + 完成了 MM-dd + 原路恢复）、右侧归档统计（本月 / 上月 / 全部）。
/// 时钟注入 useGoldenClock：「完成了 M-dd」与本月 / 上月计数锚定 goldenNow
/// （基线生成日），不随运行日变化。
void main() {
  testWidgets('归档页 · 浅色', (tester) async {
    useGoldenClock(tester);
    final db = AppDatabase.memory();
    final ts = TransitionService(db);
    final now = goldenNow;
    final lastMonth = DateTime(now.year, now.month - 1, 15, 9);
    int at(int dayOffset, int h, int m) => DateTime(
      now.year,
      now.month,
      now.day + dayOffset,
      h,
      m,
    ).millisecondsSinceEpoch;

    Future<void> seed(
      Kind kind,
      String title, {
      required int updatedAt,
    }) async {
      final item = await db.createItem(kind: kind, title: title);
      await ts.complete(item.id);
      await ts.archive(item.id);
      await (db.update(db.taskItems)..where((t) => t.id.equals(item.id))).write(
        TaskItemsCompanion(updatedAt: Value(updatedAt)),
      );
    }

    await seed(Kind.action, '修复同步冲突日志', updatedAt: at(0, 9, 0));
    await seed(Kind.action, '整理周报模板 v3', updatedAt: at(-1, 9, 0));
    await seed(Kind.project, '搭建 RSS 订阅流', updatedAt: at(-2, 9, 0));
    await seed(Kind.action, '采购显示器支架单', updatedAt: lastMonth.millisecondsSinceEpoch);
    await seed(Kind.action, '设计评审会议纪要', updatedAt: lastMonth.millisecondsSinceEpoch);

    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(loadGoldenFonts);
    await tester.pumpWidget(
      goldenHarness(
        dark: false,
        size: const Size(1196, 860),
        child: Builder(
          builder: (context) => ColoredBox(
            color: ShadTheme.of(context).colorScheme.background,
            child: ArchivePage(db: db, onExit: () {}),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    await expectGolden(tester, 'goldens/archive_page.light.png');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    await db.close().catchError((_) {});
  });
}
