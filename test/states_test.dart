import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/enums.dart';
import 'package:monotask/ui/actions/actions_page.dart';
import 'package:monotask/ui/collect/judge_page.dart';
import 'package:monotask/ui/theme.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'ui_test_support.dart';

/// 加载失败态注入（01-行动-加载失败 / 03-判断-加载失败，HANDOFF PR12）：
/// ErrorState UI 在 PR2 已落，但没有触发通道；本 PR 给行动页与判断页各加
/// 注入点（watchActionsOverride / inboxSnapshotOverride），测试注入报错假件。
/// 收集页「同步失败」没有同步通道，不落（DECISIONS 2026-12-02 壳层条目决策 4）。
void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.memory();
  });

  tearDown(() async {
    db.close().catchError((_) {}).ignore();
  });

  Future<void> closeDb(WidgetTester tester) => closeTestDb(tester, db);

  /// 设计稿基准视口 1440x900：判断卡顶栏 42 高固定行需要 ≥900 宽才不溢出。
  void setSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  /// 无壳层直泵单页（与 golden 同法）：ShellScope.maybeOf 为 null，
  /// 页面按 wide 布局渲染。
  Widget harness(Widget child) => ShadApp(
    theme: appThemeLight,
    materialThemeBuilder: (_, theme) => applyAppFont(theme),
    home: ColoredBox(color: appThemeLight.colorScheme.background, child: child),
  );

  testWidgets('行动页加载失败：注入报错流触发 ErrorState，重试换好流后列表恢复', (
    tester,
  ) async {
    await db.createItem(kind: Kind.action, title: '恢复后的行动');
    var fail = true;
    setSurface(tester);
    await tester.pumpWidget(
      harness(
        ActionsPage(
          db: db,
          onOpenDetail: (_) {},
          watchActionsOverride: () => fail
              ? Stream<List<TaskItem>>.error(StateError('db locked'))
              : db.watchActions(),
        ),
      ),
    );
    await settle(tester);
    expect(find.byKey(const Key('state-error')), findsOneWidget);
    expect(find.text('数据加载失败'), findsOneWidget);
    expect(
      find.text('数据库可能被占用或文件损坏 · 数据不会丢失，可放心重试'),
      findsOneWidget,
    );

    fail = false;
    await tester.tap(find.byKey(const Key('state-retry')));
    await settle(tester);
    expect(
      find.byKey(const Key('state-error')),
      findsNothing,
      reason: '重试后主列表流换回真库流',
    );
    expect(find.text('恢复后的行动'), findsOneWidget);
    await closeDb(tester);
  });

  testWidgets('判断页加载失败：注入抛错的快照假件触发 ErrorState，重试后卡片显示', (
    tester,
  ) async {
    await db.captureInboxItem(title: '恢复后的卡');
    var fail = true;
    setSurface(tester);
    await tester.pumpWidget(
      harness(
        JudgePage(
          db: db,
          onExit: () {},
          inboxSnapshotOverride: () async {
            if (fail) throw StateError('db locked');
            return db.inboxSnapshot();
          },
        ),
      ),
    );
    await settle(tester);
    expect(find.byKey(const Key('state-error')), findsOneWidget);
    expect(find.text('数据加载失败'), findsOneWidget);

    fail = false;
    await tester.tap(find.byKey(const Key('state-retry')));
    await settle(tester);
    expect(find.byKey(const Key('state-error')), findsNothing);
    expect(find.text('恢复后的卡'), findsOneWidget);
    expect(find.text('第 1 张 · 共 1 张'), findsOneWidget);
    await closeDb(tester);
  });
}
