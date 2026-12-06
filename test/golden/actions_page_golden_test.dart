import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/domain/tag_service.dart';
import 'package:monotask/ui/actions/actions_page.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadTheme;

import '../ui_test_support.dart' show pinItemOrder;
import 'golden_support.dart';

/// 行动页 golden，对照 design/pages/01-行动（浅色）与 12-深色主题-p00（深色，
/// 布局同浅色、色板反转）。数据按设计稿造同构的 8 条：
/// 今天 3（含说明 / 项目 / 循环 / 时间 chip）、明天 1、以后 2、等待中 2。
/// 多选 / 空态等变体不再单独出图（shared_components 已覆盖状态组件）。
/// 时钟注入 useGoldenClock：数据与页面渲染都锚定 goldenNow（基线生成日），
/// 「今天 · M月d日 周X」等日期文案不再随运行日变化。
void main() {
  Future<void> seed(AppDatabase db) async {
    final tags = TagService(db);
    final work = await tags.createTag(name: '工作', isGroup: true);
    final energy = await tags.createTag(name: '精力充沛时');
    final out = await tags.createTag(name: '外出');
    final home = await tags.createTag(name: '在家中');
    final project = await db.createItem(kind: Kind.project, title: '装修书房');

    final now = goldenNow;
    final today = DateTime(now.year, now.month, now.day);
    DateTime at(int dayOffset, int h, int m) =>
        DateTime(today.year, today.month, today.day + dayOffset, h, m);

    Future<TaskItem> action(
      String title, {
      String? note,
      int? scheduledAt,
      int? recurrenceDays,
      String? parentID,
      List<String> tagIDs = const [],
    }) async {
      final item = await db.createItem(
        kind: Kind.action,
        title: title,
        note: note,
        scheduledAt: scheduledAt,
        recurrenceDays: recurrenceDays,
        parentID: parentID,
      );
      if (tagIDs.isNotEmpty) await tags.attachTags(item.id, tagIDs);
      return item;
    }

    await action(
      '回复李工的管道标高确认邮件',
      note: '附上 3 号楼的最新剖面图',
      scheduledAt: at(0, 14, 0).millisecondsSinceEpoch,
      tagIDs: [work.id],
    );
    await action(
      '预约牙医复诊',
      scheduledAt: at(0, 17, 30).millisecondsSinceEpoch,
      recurrenceDays: 180,
      parentID: project.id,
      tagIDs: [out.id],
    );
    // 只定日期（00:00）：留在「今天」组但不画时间 chip（设计稿「整理季度支出发票」行）。
    await action(
      '整理季度支出发票',
      scheduledAt: at(0, 0, 0).millisecondsSinceEpoch,
      tagIDs: [energy.id, work.id],
    );
    await action(
      '把风管底图核对结果发到群里',
      scheduledAt: at(1, 9, 0).millisecondsSinceEpoch,
      parentID: project.id,
      tagIDs: [work.id],
    );
    await action('研究 drift 迁移方案', tagIDs: [work.id]);
    await action('买雪松香薰替换芯', tagIDs: [home.id]);
    // 两条「以后」行动连续创建可能落在同一毫秒，updatedAt 平局时行序不稳定；回写固定顺序。
    await pinItemOrder(db, [
      '研究 drift 迁移方案',
      '买雪松香薰替换芯',
      '把风管底图核对结果发到群里',
      '整理季度支出发票',
      '回复李工的管道标高确认邮件',
      '预约牙医复诊',
    ]);

    final w1 = await db.createItem(kind: Kind.waiting, title: '等物业回复停车位申请');
    await (db.update(db.taskItems)..where((t) => t.id.equals(w1.id))).write(
      TaskItemsCompanion(updatedAt: Value(at(-3, 9, 0).millisecondsSinceEpoch)),
    );
    await db.createItem(
      kind: Kind.waiting,
      title: '等王工确认 3 号楼标高',
      scheduledAt: at(0, 9, 0).millisecondsSinceEpoch,
    );
  }

  Future<void> shoot(WidgetTester tester, bool dark) async {
    useGoldenClock(tester);
    final db = AppDatabase.memory();
    await seed(db);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(loadGoldenFonts);
    await tester.pumpWidget(
      goldenHarness(
        dark: dark,
        size: const Size(1196, 860),
        // 页面本身不画底色（壳层负责），截图时垫一层主题背景，PNG 才不是透明底。
        child: Builder(
          builder: (context) => ColoredBox(
            color: ShadTheme.of(context).colorScheme.background,
            child: ActionsPage(db: db, onOpenDetail: (_) {}),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await expectGolden(
      tester,
      'goldens/actions_page.${dark ? 'dark' : 'light'}.png',
    );
    // 与 closeTestDb 同规则：先卸载、推过 drift 的缓存计时器再关库；
    // 不能在 runAsync 里 close——drift 的 Timer.run 挂在 fake 时钟上，真实异步区永远等不到。
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(days: 1));
    await tester.pump();
    await db.close().catchError((_) {});
  }

  testWidgets('行动页 · 浅色', (tester) => shoot(tester, false));

  testWidgets('行动页 · 深色（12-深色主题-p00）', (tester) => shoot(tester, true));
}
