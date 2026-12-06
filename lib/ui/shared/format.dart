/// 展示层日期格式化：日程标签与归档月份分组用。
library;

import '../../domain/app_clock.dart';

String scheduleLabel(int millis) {
  final dt = DateTime.fromMillisecondsSinceEpoch(millis);
  final now = appNow();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(dt.year, dt.month, dt.day);
  final diff = day.difference(today).inDays;
  if (diff == 0) return '今天';
  if (diff == 1) return '明天';
  if (diff == -1) return '昨天';
  if (diff < 0) return '逾期 ${-diff} 天';
  if (day.year == today.year) return '${dt.month}月${dt.day}日';
  return '${dt.year}年${dt.month}月${dt.day}日';
}

String monthLabel(int millis) {
  final dt = DateTime.fromMillisecondsSinceEpoch(millis);
  return '${dt.year}年${dt.month}月';
}
