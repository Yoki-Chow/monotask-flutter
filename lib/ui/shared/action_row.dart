import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/app_clock.dart';
import '../../domain/enums.dart';
import '../shared/tag_picker.dart';
import '../shared/task_row.dart';

/// 行动页的一行（01-行动 页）：完成圈 + 标题 14 + 说明 12 textFaint，
/// 行尾依次 #标签（可多个，组内子标签显示 `#组名/标签名` 全路径，UI-TAG-5）/
/// 所属项目 / 循环天数 / 时间 chip（accent）；
/// 等待中条目行尾为琥珀色「已等 N 天」或「HH:mm 提醒」。
/// 「以后」组里无日程的条目与「等待中」组标题灰字（dimmed）。
class ActionRow extends StatelessWidget {
  final TaskItem item;
  final List<Tag> tags;

  /// 全库标签（UI-TAG-5 全路径拼父名用）；缺省只写 `#名`。
  final Map<String, Tag> tagsById;
  final String? projectTitle;
  final bool selectionMode;
  final bool checked;
  final bool selected;
  final bool dimmed;
  final bool completed;

  /// 搜索结果行无完成圈（search.md 判据 4）。
  final bool showLeading;
  final VoidCallback? onTap;
  final VoidCallback? onComplete;
  final ValueChanged<bool>? onChecked;

  /// 完成圈可访问名称（UI-ACT-6：撤销窗口内「撤销完成」）。
  final String leadingLabel;

  const ActionRow({
    super.key,
    required this.item,
    this.tags = const [],
    this.tagsById = const {},
    this.projectTitle,
    this.selectionMode = false,
    this.checked = false,
    this.selected = false,
    this.dimmed = false,
    this.completed = false,
    this.showLeading = true,
    this.onTap,
    this.onComplete,
    this.onChecked,
    this.leadingLabel = '完成',
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final isWaiting = item.kind == Kind.waiting;
    final trailing = <Widget>[
      for (final tag in tags) ...[
        MetaChip(
          tagDisplayPath(tag, tagsById),
          icon: LucideIcons.tag,
          keyName: 'tag-${tag.id}',
        ),
        metaChipGap,
      ],
      if (projectTitle != null) ...[
        MetaChip(projectTitle!, icon: LucideIcons.folder),
        metaChipGap,
      ],
      if (item.recurrenceDays != null) ...[
        MetaChip('${item.recurrenceDays} 天', icon: LucideIcons.repeat),
        metaChipGap,
      ],
    ];
    Widget? time;
    if (isWaiting) {
      time = MetaChip(
        waitingLabel(item),
        icon: LucideIcons.hourglass,
        color: colors.custom['warning'],
      );
    } else if (item.scheduledAt != null) {
      // 只定日期（00:00）且在今天 / 明天组里不画时间 chip（设计稿「整理季度支出发票」行）。
      final label = timeLabel(item.scheduledAt!);
      if (label.isNotEmpty) {
        time = MetaChip(
          label,
          icon: LucideIcons.calendar,
          color: colors.primary,
          keyName: 'time',
        );
      }
    }
    final note = item.note;
    return TaskRow(
      keyName: item.id,
      title: item.title,
      subtitle: note == null || note.isEmpty ? null : note,
      trailing: trailing,
      time: time,
      completed: completed,
      selected: selected,
      selectionMode: selectionMode,
      checked: checked,
      dimmed: dimmed,
      showLeading: showLeading,
      leadingLabel: leadingLabel,
      onTap: onTap,
      onComplete: onComplete,
      onChecked: onChecked,
    );
  }

  /// 等待中条目的行尾：有日程显示「HH:mm 提醒」（只定日期写「今天 / 明天 / M月D日 提醒」），
  /// 否则按 updatedAt 推「已等 N 天」（UI-ACT-16：当天转入即「已等 0 天」）。
  /// updatedAt 是条目最近一次写入时刻（转入等待时打的时间），之后再编辑会重新计时。
  static String waitingLabel(TaskItem item, {DateTime? now}) {
    if (item.scheduledAt != null) {
      return '${_dayTime(item.scheduledAt!, now)} 提醒';
    }
    final current = now ?? appNow();
    final since = DateTime.fromMillisecondsSinceEpoch(item.updatedAt);
    final days = DateTime(
      current.year,
      current.month,
      current.day,
    ).difference(DateTime(since.year, since.month, since.day)).inDays;
    final n = days < 0 ? 0 : days;
    return '已等 $n 天';
  }

  /// 时间 chip：今天 / 明天只写 HH:mm；更晚的日期带日期；只定日期（00:00）在今天 / 明天
  /// 返回空串（设计稿「整理季度支出发票」行无时间 chip），更晚只写日期。
  static String timeLabel(int millis, {DateTime? now}) {
    final d = DateTime.fromMillisecondsSinceEpoch(millis);
    if (d.hour == 0 && d.minute == 0) {
      final current = now ?? appNow();
      final day = DateTime(d.year, d.month, d.day);
      final diff = day
          .difference(DateTime(current.year, current.month, current.day))
          .inDays;
      return diff == 0 || diff == 1 ? '' : '${d.month}月${d.day}日';
    }
    return _dayTime(millis, now);
  }

  static String _dayTime(int millis, DateTime? now) {
    final current = now ?? appNow();
    final today = DateTime(current.year, current.month, current.day);
    final d = DateTime.fromMillisecondsSinceEpoch(millis);
    final day = DateTime(d.year, d.month, d.day);
    final diff = day.difference(today).inDays;
    final hm = _hm(millis);
    if (diff == 0 || diff == 1) return hm;
    return '${d.month}月${d.day}日 $hm';
  }

  static String _hm(int millis) {
    final d = DateTime.fromMillisecondsSinceEpoch(millis);
    final h = d.hour.toString().padLeft(2, '0');
    final m = d.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}
