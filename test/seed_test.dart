import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/db/seed.dart';
import 'package:monotask/domain/transition.dart';

/// 在第 2 次 complete 抛 StateError，模拟种子跑到一半崩溃（前半已落库）。
class _CrashOnSecondComplete extends TransitionService {
  _CrashOnSecondComplete(super.db);

  int completeCalls = 0;

  @override
  Future<TaskItem> complete(String id) async {
    completeCalls++;
    if (completeCalls == 2) {
      throw StateError('simulated crash: 2nd complete failed');
    }
    return super.complete(id);
  }
}

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.memory();
  });

  tearDown(() async {
    await db.close();
  });

  test('seedIfEmpty 崩在中途时整体回滚，不留半截种子', () async {
    final crashing = _CrashOnSecondComplete(db);

    await expectLater(
      seedIfEmpty(db, transitionService: crashing),
      throwsA(isA<StateError>()),
    );

    final items = await db.select(db.taskItems).get();
    expect(items, isEmpty, reason: '半截种子残留会让重启后全量重放翻倍');
    expect(await db.metaGet('seeded'), isNull);
  });

  test('seedIfEmpty 跑两次条目数收敛到种子集，无重复', () async {
    await seedIfEmpty(db);
    final afterFirst = await db.select(db.taskItems).get();
    // 种子集 20 条：3 收件箱 + 4 笔记本项目族 + 3 旅行项目族 + 3 独立行动
    // + 4 等待/可能会/参考资料 + 2 归档演示 + 1 回收站演示。
    expect(afterFirst.length, 20);

    await seedIfEmpty(db);
    final afterSecond = await db.select(db.taskItems).get();

    expect(afterSecond.length, afterFirst.length);
    expect(afterSecond.map((i) => i.id).toSet().length, afterSecond.length);
    expect(await db.metaGet('seeded'), '1');
  });
}
