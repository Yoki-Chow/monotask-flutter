import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../tokens.dart';

/// 任务行（01-行动 页：行首 18px 完成圈 @334，标题 14 foreground @366，
/// 说明 12 textFaint；行尾元信息 12 textSub：#标签 / 所属项目 / 循环 / 时间）。
/// 13-交互状态：Hover 底 surfaceLow；完成态文字 textFaint 不加删除线（UI-ACT-6）；
/// 多选模式行首切换为 18px 方形选择框（点击区域 ≥ 32）。
class TaskRow extends StatefulWidget {
  final String title;
  final String? subtitle;
  final List<Widget> trailing;
  final Widget? time;
  final bool completed;
  final bool selected;
  final bool selectionMode;
  final bool checked;
  final VoidCallback? onTap;
  final VoidCallback? onComplete;
  final ValueChanged<bool>? onChecked;
  final String? keyName;

  /// 行首完成圈的可访问名称（UI-ACT-6：撤销窗口内为「撤销完成」，默认「完成」）。
  final String leadingLabel;

  /// 搜索结果行无直接操作（search.md 判据 4）：隐藏行首完成圈。
  final bool showLeading;

  /// 弱化行（01-行动「以后」无日程条目、「等待中」组）：标题 textFaint，不加删除线。
  final bool dimmed;

  const TaskRow({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing = const [],
    this.time,
    this.completed = false,
    this.selected = false,
    this.selectionMode = false,
    this.checked = false,
    this.onTap,
    this.onComplete,
    this.onChecked,
    this.keyName,
    this.leadingLabel = '完成',
    this.showLeading = true,
    this.dimmed = false,
  });

  /// 行内左右留白：完成圈距列表左缘 16（334 - 318）。
  static const double horizontalPadding = 16;
  static const double leadingSize = AppTokens.rowLeadingSize;
  static const double minBodyHeight = 46;

  @override
  State<TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends State<TaskRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final bg = widget.selected
        ? colors.accent
        : (_hovered
              ? colors.custom['surfaceLow']
              : colors.background.withValues(alpha: 0));
    final titleColor = widget.completed || widget.dimmed
        ? colors.custom['textFaint']
        : colors.foreground;
    return Column(
      children: [
        MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          cursor: SystemMouseCursors.click,
          child: Semantics(
            button: true,
            label: widget.title,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap,
              child: Container(
                key: Key('task-row-${widget.keyName ?? widget.title}'),
                // 无说明行 54、带说明 62（13-交互状态：任务行高 54–58）。
                constraints: const BoxConstraints(minHeight: 54),
                color: bg,
                padding: const EdgeInsets.symmetric(
                  horizontal: TaskRow.horizontalPadding,
                  vertical: AppTokens.space3,
                ),
                child: Row(
                  children: [
                    if (widget.showLeading) ...[
                      _Leading(
                        selectionMode: widget.selectionMode,
                        checked: widget.selectionMode
                            ? widget.checked
                            : widget.completed,
                        label: widget.leadingLabel,
                        onTap: widget.selectionMode
                            ? () => widget.onChecked?.call(!widget.checked)
                            : widget.onComplete,
                      ),
                      const SizedBox(width: 14),
                    ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          // UI-ACT-6：完成态标题 textFaint，不加删除线。
                          style: theme.textTheme.p.copyWith(color: titleColor),
                        ),
                        if (widget.subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            widget.subtitle!,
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
                  ...widget.trailing,
                  if (widget.time != null) ...[
                    const SizedBox(width: AppTokens.space2),
                    widget.time!,
                  ],
                ],
              ),
            ),
          ),
        ),
        ),
        // 行分隔线：从完成圈起点（16）到距右缘 14（334→1430）。
        Padding(
          padding: const EdgeInsets.only(
            left: TaskRow.horizontalPadding,
            right: 14,
          ),
          child: Container(height: 1, color: colors.custom['divider']),
        ),
      ],
    );
  }
}

/// 行首控件：默认 18px 圆圈（stroke #C6C7CE 1.5，点击即完成；完成态 success 实底 +
/// 白勾，UI-ACT-6）；多选模式 18px 方框（选中 primary 实底 + 白勾）。命中区拉到 32。
class _Leading extends StatefulWidget {
  final bool selectionMode;
  final bool checked;
  final String label;
  final VoidCallback? onTap;

  const _Leading({
    required this.selectionMode,
    required this.checked,
    required this.label,
    required this.onTap,
  });

  @override
  State<_Leading> createState() => _LeadingState();
}

class _LeadingState extends State<_Leading> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final stroke = _hovered && !widget.checked
        ? colors.primary
        : const Color(0xFFC6C7CE);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: Semantics(
        toggled: widget.checked,
        label: widget.label,
        child: GestureDetector(
        // 完成圈的稳定 key（多选方框不挂，避免与行点击混淆）。
        key: widget.selectionMode ? null : const Key('completeDot'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: SizedBox(
          width: AppTokens.checkboxHitSize,
          height: AppTokens.checkboxHitSize,
          child: Center(
            child: Container(
              // 完成圈的稳定 key（UI 断言圈底色用；多选方框不挂）。
              key: widget.selectionMode ? null : const Key('completeDotCircle'),
              width: AppTokens.rowLeadingSize,
              height: AppTokens.rowLeadingSize,
              decoration: BoxDecoration(
                shape: widget.selectionMode
                    ? BoxShape.rectangle
                    : BoxShape.circle,
                borderRadius: widget.selectionMode
                    ? const BorderRadius.all(
                        Radius.circular(AppTokens.radiusControl),
                      )
                    : null,
                // UI-ACT-6：完成圈底 success 绿；多选选中方框保持 primary。
                color: widget.checked
                    ? (widget.selectionMode
                          ? colors.primary
                          : colors.custom['success'])
                    : null,
                border: widget.checked
                    ? null
                    : Border.all(color: stroke, width: 1.5),
              ),
              child: widget.checked
                  ? Icon(
                      LucideIcons.check,
                      size: 12,
                      color: colors.primaryForeground,
                    )
                  : null,
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// 行尾元信息 chip（01-行动：#工作 / 装修书房 / ⟳ 180 天 12 textSub；14:00 accent；
/// 已等 3 天 warning）。纯文字 + 可选图标，无底色。文字 200 宽封顶单行省略
///（audit B4：60 字项目名曾占 ~290px 挤压标题区）。
class MetaChip extends StatelessWidget {
  final String text;
  final IconData? icon;
  final Color? color;
  final String? keyName;

  const MetaChip(this.text, {super.key, this.icon, this.color, this.keyName});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Row(
      key: keyName == null ? null : Key('meta-$keyName'),
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon!, size: 12, color: color ?? colors.mutedForeground),
          const SizedBox(width: 4),
        ],
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 200),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.custom['caption']!.copyWith(
              color: color ?? colors.mutedForeground,
            ),
          ),
        ),
      ],
    );
  }
}

/// chip 间距：行内相邻 chip ≥ 8（审查 P2-1）。
const metaChipGap = SizedBox(width: AppTokens.space2);
