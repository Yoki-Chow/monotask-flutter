/// 回顾周期口径（docs/features/review.md「到期提醒通知」、docs/ui/windows/review.md
/// UI-REV-2 / UI-BOX-5）：下次回顾时间 = 上次回顾日期 + 周期天数，当天 09:00，
/// 与回顾页显示的「下次回顾」是同一个值。
/// meta 键：`reviewCycleDays`（1 / 3 / 7 / 30）、`reviewLastAt`、`reviewNextAt`。
const defaultReviewCycleDays = 7;

const reminderHour = 9;

/// UI-REV-2 周期行与 UI-BOX-5 入口条共用的周期文案（跟随设置，不写死）。
String reviewCadenceLabel(int cycleDays) => switch (cycleDays) {
  1 => '每天 09:00',
  3 => '每 3 天 09:00',
  30 => '每月 09:00',
  _ => '每周五 09:00',
};

/// 下次回顾时间：上次回顾日期 + [cycleDays] 天的 09:00。
/// 从未回顾返回 null（下次回顾时间始终在今天之后，不提醒）。
DateTime? nextReviewAt(int? lastReviewMillis, int cycleDays) {
  if (lastReviewMillis == null) return null;
  final last = DateTime.fromMillisecondsSinceEpoch(lastReviewMillis);
  return DateTime(last.year, last.month, last.day + cycleDays, reminderHour);
}

/// 上次回顾距今的自然日数（UI-REV-2「上次 N 天前」与 UI-REV-10 通知正文的 N
/// 是同一个算法）；同一天回顾算 0 天前。
int daysSinceReview(int lastReviewMillis, DateTime now) {
  final last = DateTime.fromMillisecondsSinceEpoch(lastReviewMillis);
  return DateTime(now.year, now.month, now.day)
      .difference(DateTime(last.year, last.month, last.day))
      .inDays;
}
