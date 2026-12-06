import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/app_clock.dart';
import '../tokens.dart';

/// 收件箱行（02-收集 316,384 1132x50）：行首 6px accent 圆点 @340，标题 14 @364，
/// 说明 12 textFaint；行尾采集时间 12 textFaint 右对齐（距内容右缘 18）。
/// Hover 底 surfaceLow 圆角 8（13-交互状态 任务行）；分隔线 #F2F2F6 从标题起点到内容右缘，
/// 行节距 52，末行不画线。点行进详情。
class InboxRow extends StatefulWidget {
  final TaskItem item;
  final VoidCallback? onTap;
  final bool showSeparator;
  final bool dimmed;

  const InboxRow({
    super.key,
    required this.item,
    this.onTap,
    this.showSeparator = true,
    this.dimmed = false,
  });

  @override
  State<InboxRow> createState() => _InboxRowState();
}

class _InboxRowState extends State<InboxRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final item = widget.item;
    final bg = _hovered ? colors.custom['surfaceLow'] : null;
    return Column(
      children: [
        MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          cursor: SystemMouseCursors.click,
          child: Semantics(
            button: true,
            label: item.title,
            child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: Container(
              key: Key('inbox-item-${item.id}'),
              height: 50,
              padding: const EdgeInsets.only(right: 18),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: const BorderRadius.all(
                  Radius.circular(AppTokens.radiusContainer),
                ),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 24),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.custom['accentBorder'],
                    ),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.p.copyWith(
                            color: widget.dimmed
                                ? colors.custom['textFaint']
                                : colors.foreground,
                          ),
                        ),
                        if (item.note != null && item.note!.isNotEmpty) ...[
                          Text(
                            item.note!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.custom['caption']!.copyWith(
                              color: colors.custom['textFaint'],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: AppTokens.space4),
                  Text(
                    captureTimeLabel(item.updatedAt),
                    key: const Key('inbox-time'),
                    style: theme.textTheme.custom['caption']!.copyWith(
                      color: colors.custom['textFaint'],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ),
        // 行节距 52 = 行 50 + 分隔线 1 + 空隙 1；末行无分隔线。
        SizedBox(
          height: 2,
          child: widget.showSeparator
              ? Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 48),
                    child: Container(
                      height: 1,
                      color: colors.custom['divider'],
                    ),
                  ),
                )
              : null,
        ),
      ],
    );
  }
}

const _weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

/// 采集时间文案（02-收集 1358,400：今天「10:24」、昨天「昨天」、本周内「周一」，
/// 更早「M月d日」）。[millis] 是 updatedAt。
String captureTimeLabel(int millis, {DateTime? now}) {
  final n = now ?? appNow();
  final t = DateTime.fromMillisecondsSinceEpoch(millis);
  final today = DateTime(n.year, n.month, n.day);
  final days = today.difference(DateTime(t.year, t.month, t.day)).inDays;
  if (days <= 0) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}';
  }
  if (days == 1) return '昨天';
  if (days < 7) return _weekdays[t.weekday - 1];
  return '${t.month}月${t.day}日';
}
