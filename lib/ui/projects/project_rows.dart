import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../shared/controls.dart';
import '../shared/format.dart';
import '../shared/tag_picker.dart';
import '../tokens.dart';

String shortDate(int millis) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  return '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// 项目行（04 p00 322,202 252x68）：标题 + N/M、进度条 184x4、预计 / 标签元信息；
/// 选中 = accentSoft 底、标题与计数 primary（04 p00 mp0_sel）。
class ProjectRow extends StatefulWidget {
  final TaskItem project;
  final bool selected;
  final int done;
  final int total;
  final List<Tag> tags;

  /// 全库标签（UI-TAG-5 全路径拼父名用）。
  final Map<String, Tag> tagsById;
  final VoidCallback onTap;

  const ProjectRow({
    super.key,
    required this.project,
    required this.selected,
    required this.done,
    required this.total,
    required this.tags,
    required this.tagsById,
    required this.onTap,
  });

  @override
  State<ProjectRow> createState() => _ProjectRowState();
}

class _ProjectRowState extends State<ProjectRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final emphasized = widget.selected || _hovered;
    final titleColor = widget.selected ? colors.primary : colors.foreground;
    final tag = widget.tags.isEmpty ? null : widget.tags.first;
    final meta = [
      widget.project.scheduledAt != null
          ? '预计 ${shortDate(widget.project.scheduledAt!)}'
          : '无期限',
      // UI-TAG-5：行内标签全路径记法（组内子标签 `#组名/标签名`）。
      if (tag != null) tagDisplayPath(tag, widget.tagsById),
    ].join(' · ');
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        key: Key('project-row-${widget.project.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          height: 68,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: emphasized ? colors.accent : null,
            borderRadius: const BorderRadius.all(
              Radius.circular(AppTokens.radiusControl),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.project.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.small.copyWith(
                        color: titleColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${widget.done}/${widget.total}',
                    style: theme.textTheme.custom['caption']!.copyWith(
                      color: widget.selected
                          ? colors.primary
                          : colors.mutedForeground,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              SizedBox(
                width: 184,
                child: AppProgressBar(
                  value: widget.total == 0
                      ? 0
                      : widget.done / widget.total,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.custom['caption']!.copyWith(
                  color: colors.custom['textFaint'],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 子行动行（04 p00 616,300 节距 40 / UI-PRJ-5）：完成圈 16、标题 14（已完成
/// 灰显）、日程 chip 今天 20:00 accent；完成走 complete-hold（撤销窗口内再点
/// 圈撤销，显示已完成开启时已结清行完成圈可点、点了反向撤销），点行开详情。
class ChildRow extends StatefulWidget {
  final TaskItem child;

  /// 视觉完成态：数据库已结清，或处于撤销窗口乐观完成（库仍是 active）。
  final bool completed;
  final VoidCallback onToggleComplete;
  final VoidCallback onOpen;

  const ChildRow({
    super.key,
    required this.child,
    required this.completed,
    required this.onToggleComplete,
    required this.onOpen,
  });

  @override
  State<ChildRow> createState() => _ChildRowState();
}

class _ChildRowState extends State<ChildRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final done = widget.completed;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onOpen,
        child: Container(
          height: 36,
          padding: const EdgeInsets.only(left: 2),
          child: Row(
            children: [
              GestureDetector(
                key: Key('complete-child-${widget.child.id}'),
                behavior: HitTestBehavior.opaque,
                onTap: widget.onToggleComplete,
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done ? colors.primary : null,
                    border: done
                        ? null
                        : Border.all(
                            color: _hovered
                                ? colors.primary
                                : colors.custom['borderStrong']!,
                          ),
                  ),
                  child: done
                      ? Icon(
                          LucideIcons.check,
                          size: 11,
                          color: colors.primaryForeground,
                        )
                      : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.child.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.small.copyWith(
                    color: done
                        ? colors.mutedForeground
                        : colors.foreground,
                  ),
                ),
              ),
              if (widget.child.scheduledAt != null && !done)
                Text(
                  _scheduleChipLabel(widget.child.scheduledAt!),
                  style: theme.textTheme.custom['caption']!.copyWith(
                    color: colors.primary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

String _scheduleChipLabel(int millis) {
  final dt = DateTime.fromMillisecondsSinceEpoch(millis);
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '${scheduleLabel(millis)} $hh:$mm';
}
