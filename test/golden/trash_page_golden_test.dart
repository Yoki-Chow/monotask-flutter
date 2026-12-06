import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/transition.dart';
import 'package:monotask/ui/boxes/trash_page.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadTheme;

import 'golden_support.dart';

/// 回收站页浅色 golden，对照 design/pages/08-回收站 基础页（内容区 1196x860）：
/// 门控说明 + 待清除列表（N 天后清除 chip，≤7 天红）+ 恢复。
/// 清空确认与空态随 PR12 复核补齐。
/// 时钟注入 useGoldenClock：「N 天后清除」的倒计时锚定 goldenNow（基线
/// 生成日），不随运行日、运行时刻变化（运行时刻早于种子 09:00 时倒计时会多 1）。
void main() {
  testWidgets('回收站页 · 浅色', (tester) async {
    useGoldenClock(tester);
    final db = AppDatabase.memory();
    final ts = TransitionService(db);
    final now = goldenNow;
    int at(int dayOffset, int h, int m) => DateTime(
      now.year,
      now.month,
      now.day + dayOffset,
      h,
      m,
    ).millisecondsSinceEpoch;

    Future<void> seed(
      String title,
      String note, {
      required int trashedAt,
    }) async {
      final item = await db.createItem(kind: Kind.reference, title: title);
      await (db.update(db.taskItems)..where((t) => t.id.equals(item.id))).write(
        TaskItemsCompanion(
          note: Value(note),
          updatedAt: Value(trashedAt),
        ),
      );
      await ts.trash(item.id);
      // trash 用真实 now 打 trashedAt：拨回设计稿的删除时刻，清除倒计时才稳定。
      await (db.update(db.taskItems)..where((t) => t.id.equals(item.id))).write(
        TaskItemsCompanion(
          trashedAt: Value(trashedAt),
          updatedAt: Value(trashedAt),
        ),
      );
    }

    await db.metaSet('trashCycleDays', '30');
    await seed('旧版周报模板', '含 3 处过期数据的周报草稿', trashedAt: at(-28, 9, 0));
    await seed('无效的会议记录', '重复录入的评审会纪要', trashedAt: at(-25, 9, 0));
    await seed('测试条目 001', '联调产生的空记录', trashedAt: at(-22, 9, 0));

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
            child: TrashPage(db: db, onExit: () {}),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    await expectGolden(tester, 'goldens/trash_page.light.png');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    await db.close().catchError((_) {});
  });
}
