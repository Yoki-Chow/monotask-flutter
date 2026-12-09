import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/app_clock.dart';
import '../../domain/enums.dart';
import '../shared/action_row.dart';
import '../tokens.dart';

/// 日程视图（actions.md schedule-view）：月网格 + 下方当天行动列表，是行动 scheduledAt
/// 的投影视图。设计稿没有画日程页（00-总览 只有入口），几何与色值沿用行动页 token：
/// 网格 7 列 × 6 行，周标题 12 textFaint，格内日期 14；有行动的日期格底部一个 accent 圆点，
/// 今天日期 accent 粗体，选中格 accentSoft 底 + accentBorder 描边。
class ScheduleView extends StatefulWidget {
  final List<TaskItem> actions;
  final List<TaskItem> waiting;
  final Map<String, List<Tag>> tagsByItem;

  /// 全库标签（UI-TAG-5 行尾 chip 全路径拼父名用）。
  final Map<String, Tag> tagsById;
  final Map<String, String> projectTitles;
  final void Function(String itemId) onOpenDetail;
  final void Function(String id) onComplete;

  const ScheduleView({
    super.key,
    required this.actions,
    required this.waiting,
    required this.tagsByItem,
    this.tagsById = const {},
    required this.projectTitles,
    required this.onOpenDetail,
    required this.onComplete,
  });

  @override
  State<ScheduleView> createState() => _ScheduleViewState();
}

class _ScheduleViewState extends State<ScheduleView> {
  static const _weekdays = ['一', '二', '三', '四', '五', '六', '日'];

  late DateTime _month = _firstOfMonth(_today);
  late DateTime _selected = _today;

  DateTime get _today {
    final now = appNow();
    return DateTime(now.year, now.month, now.day);
  }

  static DateTime _firstOfMonth(DateTime d) => DateTime(d.year, d.month);

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final byDay = <DateTime, List<TaskItem>>{};
    for (final item in [...widget.actions, ...widget.waiting]) {
      final at = item.scheduledAt;
      if (at == null) continue;
      final d = DateTime.fromMillisecondsSinceEpoch(at);
      byDay.putIfAbsent(DateTime(d.year, d.month, d.day), () => []).add(item);
    }
    final dayItems = byDay[_selected] ?? const <TaskItem>[];

    // 网格从本月 1 号所在周的周一开始，固定 6 行 42 格。
    final first = _month;
    final gridStart = first.subtract(Duration(days: first.weekday - 1));
    final cells = [
      for (var i = 0; i < 42; i++) gridStart.add(Duration(days: i)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          key: const Key('calendar-nav'),
          children: [
            ShadIconButton.ghost(
              key: const Key('calendar-prev'),
              width: 28,
              height: 28,
              padding: EdgeInsets.zero,
              icon: Icon(
                LucideIcons.chevronLeft,
                size: 16,
                color: theme.colorScheme.mutedForeground,
              ),
              onPressed: () => setState(
                () => _month = DateTime(_month.year, _month.month - 1),
              ),
            ),
            const SizedBox(width: AppTokens.space2),
            Text(
              '${_month.year}年${_month.month}月',
              key: const Key('calendar-title'),
              style: theme.textTheme.h3,
            ),
            const SizedBox(width: AppTokens.space2),
            ShadIconButton.ghost(
              key: const Key('calendar-next'),
              width: 28,
              height: 28,
              padding: EdgeInsets.zero,
              icon: Icon(
                LucideIcons.chevronRight,
                size: 16,
                color: theme.colorScheme.mutedForeground,
              ),
              onPressed: () => setState(
                () => _month = DateTime(_month.year, _month.month + 1),
              ),
            ),
            const SizedBox(width: AppTokens.space3),
            ShadButton.ghost(
              key: const Key('calendar-today'),
              height: 28,
              onPressed: () => setState(() {
                _month = _firstOfMonth(_today);
                _selected = _today;
              }),
              child: const Text('今天'),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.space3),
        Row(
          children: [
            for (final w in _weekdays)
              Expanded(
                child: Center(
                  child: Text(
                    w,
                    style: theme.textTheme.custom['caption']!.copyWith(
                      color: theme.colorScheme.custom['textFaint'],
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppTokens.space1),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              // 6 行填满可用高度：格高 = (高 - 5 道间距) / 6，宽高比按格宽 / 格高给。
              const gap = 2.0;
              final cellH = (constraints.maxHeight - 5 * gap) / 6;
              final cellW = (constraints.maxWidth - 6 * gap) / 7;
              return GridView.count(
                key: const Key('calendar'),
                crossAxisCount: 7,
                childAspectRatio: cellW / cellH,
                mainAxisSpacing: gap,
                crossAxisSpacing: gap,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (final (i, day) in cells.indexed)
                    _DayCell(
                      key: Key('day-cell-$i'),
                      day: day,
                      inMonth:
                          day.month == _month.month && day.year == _month.year,
                      isToday: day == _today,
                      selected: day == _selected,
                      count: byDay[day]?.length ?? 0,
                      onTap: () => setState(() => _selected = day),
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: AppTokens.space3),
        Text(
          '${_selected.month}月${_selected.day}日 周${_weekdays[_selected.weekday - 1]}',
          key: const Key('calendar-day-title'),
          style: theme.textTheme.p.copyWith(fontWeight: FontWeight.w700),
        ),
        Expanded(
          child: dayItems.isEmpty
              ? Center(
                  child: Text(
                    '这天没有行动',
                    key: const Key('calendar-day-empty'),
                    style: theme.textTheme.muted,
                  ),
                )
              // 当天的行动随用户数据增长（一天可排任意多条）：ListView.builder
              // 按需构建行（build 纪律）。
              : ListView.builder(
                  key: const Key('calendar-day-list'),
                  itemCount: dayItems.length,
                  itemBuilder: (context, index) {
                    final item = dayItems[index];
                    return ActionRow(
                      item: item,
                      tags: widget.tagsByItem[item.id] ?? const [],
                      tagsById: widget.tagsById,
                      projectTitle: item.parentID == null
                          ? null
                          : widget.projectTitles[item.parentID!],
                      dimmed: item.kind == Kind.waiting,
                      onTap: () => widget.onOpenDetail(item.id),
                      onComplete: item.kind == Kind.action
                          ? () => widget.onComplete(item.id)
                          : null,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// 日期格：日期 14 居中；有行动时底部 accent 圆点；今天 accent 粗体；选中 accentSoft 底。
class _DayCell extends StatelessWidget {
  final DateTime day;
  final bool inMonth;
  final bool isToday;
  final bool selected;
  final int count;
  final VoidCallback onTap;

  const _DayCell({
    super.key,
    required this.day,
    required this.inMonth,
    required this.isToday,
    required this.selected,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final fg = isToday
        ? colors.primary
        : (inMonth ? colors.foreground : colors.custom['textFaint']);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.all(1),
        decoration: BoxDecoration(
          color: selected ? colors.accent : null,
          border: selected
              ? Border.all(color: colors.custom['accentBorder']!)
              : null,
          borderRadius: const BorderRadius.all(
            Radius.circular(AppTokens.radiusControl),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${day.day}',
              style: theme.textTheme.p.copyWith(
                color: fg,
                fontWeight: isToday || selected
                    ? FontWeight.w700
                    : FontWeight.w500,
              ),
            ),
            if (count > 0)
              Container(
                key: const Key('day-marker'),
                width: 4,
                height: 4,
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
