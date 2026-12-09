// 到期提醒通知的触发规则与调度接线（docs/features/review.md「到期提醒通知」、
// docs/features/settings.md AC-SET-3 / AC-SET-9）。
// shouldRemindNow 是纯函数，用显式 now 逐条覆盖触发规则；
// ReviewReminder 用内存库 + 假通道，覆盖启动检查、提交内容、同天去重、
// reviewNextAt 物化与点击回调接线（UI-REV-10 / UX-REV-8 的主机侧半程）。
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/db/app_database.dart';
import 'package:monotask/domain/review_cycle.dart';
import 'package:monotask/domain/review_reminder.dart';

class _FakeChannel implements ReviewNotificationChannel {
  int calls = 0;
  String? lastTitle;
  String? lastBody;
  void Function()? lastOnTap;

  @override
  Future<void> show({
    required String title,
    required String body,
    required void Function() onTap,
  }) async {
    calls++;
    lastTitle = title;
    lastBody = body;
    lastOnTap = onTap;
  }
}

class _ThrowingChannel implements ReviewNotificationChannel {
  _ThrowingChannel(this.error);

  final Object error;

  @override
  Future<void> show({
    required String title,
    required String body,
    required void Function() onTap,
  }) async => throw error;
}

/// 盖戳（reviewNotifyLastSentAt）第一次写就失败：模拟发送与盖戳之间中断
/// 后的状态（issue #95 接缝，思路同 #114 给测试留接缝）。
class _StampFailsOnceDb extends AppDatabase {
  _StampFailsOnceDb() : super.memory();

  int stampWrites = 0;

  @override
  Future<void> metaSet(String key, String value) async {
    if (key == 'reviewNotifyLastSentAt' && ++stampWrites == 1) {
      throw StateError('盖戳中断');
    }
    return super.metaSet(key, value);
  }
}

void main() {
  final base = DateTime.now();
  // 以真实「今天」为基准推算，避免与零点相关的脆弱断言。
  int at(int daysAgoFromToday, int hour, [int minute = 0]) => DateTime(
    base.year,
    base.month,
    base.day - daysAgoFromToday,
    hour,
    minute,
  ).millisecondsSinceEpoch;
  DateTime todayAt(int hour, [int minute = 0]) =>
      DateTime(base.year, base.month, base.day, hour, minute);

  bool remind({
    required int? lastReviewMillis,
    required int cycleDays,
    required DateTime now,
    int? lastSentMillis,
    bool notifyOn = true,
  }) => shouldRemindNow(
    notifyOn: notifyOn,
    lastReviewMillis: lastReviewMillis,
    cycleDays: cycleDays,
    now: now,
    lastSentMillis: lastSentMillis,
  );

  group('shouldRemindNow 触发规则（review.md「到期提醒通知」）', () {
    test('提醒关闭时不发', () {
      expect(
        remind(
          lastReviewMillis: at(8, 10),
          cycleDays: 7,
          now: todayAt(10),
          notifyOn: false,
        ),
        isFalse,
      );
    });

    test('从未回顾时不发（下次回顾时间始终在今天之后）', () {
      expect(
        remind(lastReviewMillis: null, cycleDays: 7, now: todayAt(10)),
        isFalse,
      );
    });

    test('还没到下次回顾时间（到期当天 09:00 前）不发', () {
      // 上次回顾 7 天前 → 下次回顾是今天 09:00。
      expect(
        remind(lastReviewMillis: at(7, 10), cycleDays: 7, now: todayAt(8, 59)),
        isFalse,
      );
    });

    test('每周周期到期当天 09:00 起提醒一次', () {
      expect(
        remind(lastReviewMillis: at(7, 10), cycleDays: 7, now: todayAt(9)),
        isTrue,
      );
      expect(
        remind(lastReviewMillis: at(7, 10), cycleDays: 7, now: todayAt(9, 1)),
        isTrue,
      );
    });

    test('每天 / 每 3 天 / 每月周期到期同样提醒', () {
      expect(
        remind(lastReviewMillis: at(1, 10), cycleDays: 1, now: todayAt(9)),
        isTrue,
      );
      expect(
        remind(lastReviewMillis: at(3, 10), cycleDays: 3, now: todayAt(9)),
        isTrue,
      );
      expect(
        remind(lastReviewMillis: at(30, 10), cycleDays: 30, now: todayAt(9)),
        isTrue,
      );
    });

    test('到点时没在运行：之后的首次启动补发（哪怕在当天 09:00 前）', () {
      // 上次回顾 10 天前 → 下次回顾 3 天前 09:00，之后一直没启动。
      expect(
        remind(lastReviewMillis: at(10, 10), cycleDays: 7, now: todayAt(8)),
        isTrue,
        reason: 'AC-SET-9 首次启动补发',
      );
    });

    test('同一天再次启动不重复（AC-REV-3 / AC-SET-9）', () {
      final sent = todayAt(9, 5).millisecondsSinceEpoch;
      expect(
        remind(
          lastReviewMillis: at(7, 10),
          cycleDays: 7,
          now: todayAt(16),
          lastSentMillis: sent,
        ),
        isFalse,
      );
    });

    test('到期后没完成回顾：之后每个自然日 9:00 起再提醒一次', () {
      final sentDay0 = todayAt(9, 5).millisecondsSinceEpoch;
      // 次日 08:59 还不发（当天的提醒从 9:00 起）。
      expect(
        remind(
          lastReviewMillis: at(7, 10),
          cycleDays: 7,
          now: DateTime(base.year, base.month, base.day + 1, 8, 59),
          lastSentMillis: sentDay0,
        ),
        isFalse,
      );
      // 次日 09:00 起再提醒。
      expect(
        remind(
          lastReviewMillis: at(7, 10),
          cycleDays: 7,
          now: DateTime(base.year, base.month, base.day + 1, 9),
          lastSentMillis: sentDay0,
        ),
        isTrue,
      );
    });

    test('上一周期发过的标记不阻塞新周期的首发', () {
      // 上次回顾 10 天前 → 下次回顾 3 天前；上一次发送在 4 天前（更早周期）。
      expect(
        remind(
          lastReviewMillis: at(10, 10),
          cycleDays: 7,
          now: todayAt(10),
          lastSentMillis: at(4, 12),
        ),
        isTrue,
        reason: '到期后这个周期一次都没发过，立即补发',
      );
    });

    test('完成回顾后按新的上次回顾时间重新计算，不再提醒', () {
      // 刚完成回顾（今天）→ 下次回顾 7 天后。
      expect(
        remind(lastReviewMillis: at(0, 10), cycleDays: 7, now: todayAt(11)),
        isFalse,
      );
    });
  });

  group('review_cycle 口径（UI-REV-2 / UI-REV-10）', () {
    test('周期文案四种', () {
      expect(reviewCadenceLabel(1), '每天 09:00');
      expect(reviewCadenceLabel(3), '每 3 天 09:00');
      expect(reviewCadenceLabel(30), '每月 09:00');
      expect(reviewCadenceLabel(7), '每周五 09:00');
    });

    test('下次回顾时间 = 上次回顾日期 + 周期天数的 09:00', () {
      final last = DateTime(2026, 12, 1, 14, 30);
      expect(
        nextReviewAt(last.millisecondsSinceEpoch, 7),
        DateTime(2026, 12, 8, 9),
      );
      expect(
        nextReviewAt(last.millisecondsSinceEpoch, 30),
        DateTime(2026, 12, 31, 9),
      );
      expect(nextReviewAt(null, 7), isNull);
    });

    test('上次回顾距今按自然日数（同一天 0 天前）', () {
      final now = DateTime(2026, 12, 7, 15);
      expect(
        daysSinceReview(DateTime(2026, 12, 7, 8).millisecondsSinceEpoch, now),
        0,
      );
      expect(
        daysSinceReview(DateTime(2026, 12, 4, 23).millisecondsSinceEpoch, now),
        3,
      );
    });
  });

  group('ReviewReminder 接线', () {
    late AppDatabase db;
    late _FakeChannel channel;
    late ReviewReminder reminder;
    // 注入的诊断日志出口：收集 ReviewReminder 经 log sink 写出的每一行。
    final logs = <String>[];
    DateTime now = DateTime.now();

    setUp(() {
      logs.clear();
      db = AppDatabase.memory();
      channel = _FakeChannel();
      reminder = ReviewReminder(
        db: db,
        channel: channel,
        log: logs.add,
        now: () => now,
      );
    });

    tearDown(() async {
      reminder.stopPolling();
      await db.close().catchError((_) {});
    });

    test('到期首次启动：按 UI-REV-10 文案提交通知并落发送标记', () async {
      await db.metaSet('reviewNotify', '1');
      await db.metaSet('reviewLastAt', '${at(8, 10)}');
      now = todayAt(10);
      await reminder.checkOnce();

      expect(channel.calls, 1);
      expect(channel.lastTitle, '该回顾了');
      expect(channel.lastBody, '上次回顾 8 天前 · 点击开始回顾');
      expect(await db.metaGet('reviewNotifyLastSentAt'), isNotNull);
      // 下次回顾时间与回顾页显示的「下次回顾」同一个值，物化进 local_meta。
      expect(
        await db.metaGet('reviewNextAt'),
        '${nextReviewAt(at(8, 10), 7)!.millisecondsSinceEpoch}',
      );

      // 同一天再查不重复发。
      await reminder.checkOnce();
      expect(channel.calls, 1, reason: 'AC-SET-9 同一天不重复');
    });

    test('提醒关闭与从未回顾都不发', () async {
      await reminder.checkOnce();
      expect(channel.calls, 0, reason: '从未回顾');

      await db.metaSet('reviewNotify', '1');
      await db.metaSet('reviewLastAt', '${at(8, 10)}');
      await db.metaSet('reviewNotify', '0');
      now = todayAt(10);
      await reminder.checkOnce();
      expect(channel.calls, 0, reason: '提醒关闭时不发');
    });

    test('改周期后 reviewNextAt 跟着派生值对齐', () async {
      await db.metaSet('reviewNotify', '1');
      await db.metaSet('reviewLastAt', '${at(8, 10)}');
      now = todayAt(10);
      await reminder.checkOnce();
      final before = await db.metaGet('reviewNextAt');

      await db.metaSet('reviewCycleDays', '1');
      await reminder.checkOnce();
      final after = await db.metaGet('reviewNextAt');
      expect(after, isNot(before));
      expect(after, '${nextReviewAt(at(8, 10), 1)!.millisecondsSinceEpoch}');
    });

    test('通知点击回调接到壳层动作（UX-REV-8 接线半程）', () async {
      await db.metaSet('reviewNotify', '1');
      await db.metaSet('reviewLastAt', '${at(8, 10)}');
      now = todayAt(10);
      var activated = 0;
      onReviewNotificationActivated = () async => activated++;
      addTearDown(() => onReviewNotificationActivated = null);
      await reminder.checkOnce();
      channel.lastOnTap!();
      expect(activated, 1);
    });

    test('轮询单次失败：先记录错误再吞掉，轮询不中断（issue #96）', () async {
      await db.metaSet('reviewNotify', '1');
      await db.metaSet('reviewLastAt', '${at(8, 10)}');
      now = todayAt(10);
      final broken = ReviewReminder(
        db: db,
        channel: _ThrowingChannel(StateError('通知通道故障')),
        log: logs.add,
        now: () => now,
      );

      // 吞掉语义保持：单次失败不向上抛，轮询继续跑。
      await broken.pollTick();

      // issue #96：吞之前必须先记录（带错误与时间），不得静默。
      expect(logs, hasLength(1), reason: '吞掉前必须先记录错误（issue #96）');
      expect(logs.single, contains('通知通道故障'));
      // 期望的年份取注入时钟（issue #117）：不写死，跨年不假红。
      expect(logs.single, contains('${now.year}-'), reason: '日志要带时间');
    });

    test('发送与盖戳之间中断：重跑检查同日不重发（issue #95）', () async {
      final stampy = _StampFailsOnceDb();
      addTearDown(() => stampy.close().catchError((_) {}));
      await stampy.metaSet('reviewNotify', '1');
      await stampy.metaSet('reviewLastAt', '${at(8, 10)}');
      now = todayAt(10);
      final interrupted = ReviewReminder(
        db: stampy,
        channel: channel,
        log: logs.add,
        now: () => now,
      );

      // 第一次检查在发送与盖戳之间中断（盖戳写失败）。
      await expectLater(interrupted.checkOnce(), throwsA(anything));

      // 中断后重启重跑检查：同一天最多发一条（AC-SET-9 同天不重复）。
      await interrupted.checkOnce();
      await interrupted.checkOnce();
      expect(channel.calls, 1, reason: 'issue #95：中断重启后不得同日重复弹');
    });

    test('发送失败：盖戳不生效，下次检查重试发送（issue #95）', () async {
      await db.metaSet('reviewNotify', '1');
      await db.metaSet('reviewLastAt', '${at(8, 10)}');
      now = todayAt(10);
      final broken = ReviewReminder(
        db: db,
        channel: _ThrowingChannel(StateError('通知通道故障')),
        log: logs.add,
        now: () => now,
      );
      await expectLater(broken.checkOnce(), throwsA(anything));
      expect(
        await db.metaGet('reviewNotifyLastSentAt'),
        isNull,
        reason: '发送失败不得留下「已发」的戳',
      );

      // 通道恢复后的下次检查重试发送并盖戳。
      final healed = ReviewReminder(
        db: db,
        channel: channel,
        log: logs.add,
        now: () => now,
      );
      await healed.checkOnce();
      expect(channel.calls, 1, reason: '发送失败后下次检查要重试');
      expect(await db.metaGet('reviewNotifyLastSentAt'), isNotNull);
    });
  });
}
