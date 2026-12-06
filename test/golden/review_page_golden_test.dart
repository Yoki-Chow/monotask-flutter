import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/transition.dart';
import 'package:monotask/ui/boxes/review_page.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadTheme;

import 'golden_support.dart';

/// 回顾页浅色 golden，对照 design/pages/09-回顾 基础页（内容区 1196x860）：
/// 周期行、全部盒子/自定义分段、完成回顾按钮、四节翻阅（今日行动 / 等待中 /
/// 项目进度 / 未来可能会 · 一键升级）。
/// 完成页与无内容页随 PR12 复核补齐；自定义范围为占位（review.md）。
/// 时钟注入 useGoldenClock：种子数据的「今天 / 已等 N 天」锚定 goldenNow，
/// 不随运行日变化。
void main() {
  testWidgets('回顾页 · 浅色', (tester) async {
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

    Future<TaskItem> seed(
      Kind kind,
      String title, {
      int? scheduledAt,
      required int updatedAt,
    }) async {
      final item = await db.createItem(
        kind: kind,
        title: title,
        scheduledAt: scheduledAt,
      );
      await (db.update(db.taskItems)..where((t) => t.id.equals(item.id))).write(
        TaskItemsCompanion(updatedAt: Value(updatedAt)),
      );
      return item;
    }

    await seed(Kind.action, '回复李工的管道标高确认邮件',
        scheduledAt: at(0, 14, 0), updatedAt: at(0, 8, 0));
    await seed(Kind.action, '预约牙医复诊',
        scheduledAt: at(0, 17, 30), updatedAt: at(0, 8, 5));
    await seed(Kind.waiting, '等物业回复停车位申请', updatedAt: at(-3, 9, 0));
    await seed(Kind.waiting, '等王工确认 3 号楼标高', updatedAt: at(0, 8, 30));
    final project = await seed(Kind.project, '装修书房', updatedAt: at(-1, 10, 0));
    final child = await db.createItem(
      kind: Kind.action,
      title: '订书架（宜家毕利）',
      parentID: project.id,
    );
    await ts.complete(child.id);
    await seed(Kind.project, '季度税务申报', updatedAt: at(-2, 10, 0));
    await seed(Kind.someday, '学一遍 Figma 组件进阶用法', updatedAt: at(0, 7, 0));
    await seed(Kind.someday, '用 NAS 跑 Home Assistant', updatedAt: at(-1, 7, 0));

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
            child: ReviewPage(db: db, onExit: () {}),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    await expectGolden(tester, 'goldens/review_page.light.png');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    await db.close().catchError((_) {});
  });
}
