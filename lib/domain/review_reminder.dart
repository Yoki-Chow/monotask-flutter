import 'dart:async';

import 'package:meta/meta.dart' show visibleForTesting;

import '../db/app_database.dart';
import 'app_clock.dart';
import 'review_cycle.dart';

/// 到期提醒通知（docs/features/review.md「到期提醒通知」、AC-REV-1 / AC-REV-3 /
/// AC-SET-3 / AC-SET-9、UI-REV-10）：
/// - 提醒开启且已到下次回顾时间就提醒一次；下次回顾时间 = 上次回顾日期 +
///   周期天数的 09:00（与回顾页「下次回顾」同一个值，物化在 `reviewNextAt`）。
/// - 到期后没完成回顾，之后每个自然日的 9:00 起再提醒一次，当天不重复。
/// - 到点时 App 没在运行，之后的首次启动补发（已发过则等到当天 9:00）。
/// - 完成回顾后按新的上次回顾时间重新计算；从未回顾与提醒关闭都不发。
/// 通知内容见 docs/ui/windows/review.md UI-REV-10：标题「该回顾了」，
/// 正文「上次回顾 N 天前 · 点击开始回顾」。
/// 通知点击后的壳层动作（窗口到前台并进入回顾整页，UX-REV-8）由 AppShell
/// 挂载时注入 [onReviewNotificationActivated]；壳层不在（测试装配）时为 null。
Future<void> Function()? onReviewNotificationActivated;

/// 通知通道抽象：测试装配读提交内容，生产走 Windows 通知插件。
abstract class ReviewNotificationChannel {
  Future<void> show({
    required String title,
    required String body,
    required void Function() onTap,
  });
}

/// 提醒是否该在 [now] 发出。纯函数（主机侧逐条覆盖触发规则）。
bool shouldRemindNow({
  required bool notifyOn,
  required int? lastReviewMillis,
  required int cycleDays,
  required DateTime now,
  required int? lastSentMillis,
}) {
  if (!notifyOn || lastReviewMillis == null) return false;
  final next = nextReviewAt(lastReviewMillis, cycleDays)!;
  if (now.isBefore(next)) return false; // 还没到下次回顾时间
  DateTime asDate(int millis) {
    final d = DateTime.fromMillisecondsSinceEpoch(millis);
    return DateTime(d.year, d.month, d.day);
  }

  final sentDate = lastSentMillis == null ? null : asDate(lastSentMillis);
  if (sentDate == null) return true; // 到期后从没发过：立即提醒（首发或补发）
  final today = DateTime(now.year, now.month, now.day);
  if (!sentDate.isBefore(today)) return false; // 当天已提醒过，不重复
  final nextDate = DateTime(next.year, next.month, next.day);
  if (sentDate.isBefore(nextDate)) return true; // 发过的都在到期日之前：到期后还没发过
  // 到期日当天发过：之后每个自然日 9:00 起再提醒一次
  return !now.isBefore(
    DateTime(today.year, today.month, today.day, reminderHour),
  );
}

/// 到期提醒调度：启动检查一次（main 里 await，保证补发先于首帧落定）+
/// 运行中每分钟检查一次（当天 9:00 到点）。每次检查都从 local_meta 重新读，
/// 无内存状态；同时把派生的下次回顾时间对齐进 `reviewNextAt`（设置里改周期
/// 后派生值会变，物化值跟着对齐，保证与回顾页显示同一个值）。
class ReviewReminder {
  ReviewReminder({
    required this.db,
    required this.channel,
    required this.log,
    DateTime Function()? now,
  }) : now = now ?? appNow;

  final AppDatabase db;
  final ReviewNotificationChannel channel;

  /// 诊断日志出口（轮询吞错前的记录）。组合根（main.dart）接运行日志
  /// （platform/app_log.dart 的 Logger），测试注入收集器；domain 层不依赖
  /// Flutter，自己不选输出通道。
  final void Function(String) log;
  final DateTime Function() now;

  Timer? _timer;

  static const _notifyKey = 'reviewNotify';
  static const _lastKey = 'reviewLastAt';
  static const _cycleKey = 'reviewCycleDays';
  static const _sentKey = 'reviewNotifyLastSentAt';
  static const _nextKey = 'reviewNextAt';

  /// 启动补发检查（AC-SET-9：到点没运行，首次启动补发）。
  Future<void> checkOnce() => _check();

  /// 运行中每分钟检查（当天 9:00 到点提醒）。App 生命周期内不停止。
  void startPolling() {
    _timer ??= Timer.periodic(const Duration(minutes: 1), (_) {
      unawaited(pollTick());
    });
  }

  void stopPolling() {
    _timer?.cancel();
    _timer = null;
  }

  /// 计时回调：与 [checkOnce] 同一条检查，但轮询语境下单次失败只吞掉不
  /// 中断（轮询在 App 生命周期内持续运行，一次失败不能停掉之后的提醒）。
  /// 吞之前先经 [log] 记录错误与时间（issue #96：吞错不得静默）。
  /// 标注 @visibleForTesting 是给测试一条直接触发吞错路径的接缝。
  @visibleForTesting
  Future<void> pollTick() {
    return _check().catchError((Object error) {
      log('${now()} [review-reminder] 轮询检查失败，已忽略并继续轮询: $error');
    });
  }

  Future<void> _check() async {
    final now = this.now();
    final notifyOn = await db.metaGet(_notifyKey) == '1';
    final last = int.tryParse(await db.metaGet(_lastKey) ?? '');
    final cycle =
        int.tryParse(await db.metaGet(_cycleKey) ?? '') ??
        defaultReviewCycleDays;
    final sent = int.tryParse(await db.metaGet(_sentKey) ?? '');
    final next = nextReviewAt(last, cycle);
    if (next != null) {
      final stored = int.tryParse(await db.metaGet(_nextKey) ?? '');
      if (stored != next.millisecondsSinceEpoch) {
        await db.metaSet(_nextKey, '${next.millisecondsSinceEpoch}');
      }
    }
    if (!shouldRemindNow(
      notifyOn: notifyOn,
      lastReviewMillis: last,
      cycleDays: cycle,
      now: now,
      lastSentMillis: sent,
    )) {
      return;
    }
    final days = daysSinceReview(last!, now);
    // 先盖戳再发送（issue #95）：发送与盖戳之间崩溃重启会同日重复弹一条。
    // 戳先落库，中断发生在哪一步，重启后的检查都收敛为当天最多一条
    // （make-operations-idempotent）。代价是盖戳后、发送前的中断会漏掉
    // 当天这一条，不破坏 AC-SET-9（同天重启不重复）。
    await db.metaSet(_sentKey, '${now.millisecondsSinceEpoch}');
    try {
      await channel.show(
        title: '该回顾了',
        body: '上次回顾 $days 天前 · 点击开始回顾',
        onTap: () => onReviewNotificationActivated?.call(),
      );
    } on Object {
      // 发送失败清戳：不留「已发」的假状态，下次检查重试；错误继续上抛，
      // 启动路径由 main 跳过并记录，轮询路径由 pollTick 记录后吞掉（#114）。
      await db.metaDelete(_sentKey);
      rethrow;
    }
  }
}
