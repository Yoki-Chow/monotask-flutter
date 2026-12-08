import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../shared/controls.dart';
import '../tokens.dart';

/// judge_page 拆出的展示组件：归类行、状态容器卡与完成页。

/// 归类行：Hover 底 surfaceLow；选中左缘 3px accent 竖条、图标与文字 accent（danger 行除外）。
class ChoiceRow extends StatefulWidget {
  final String keyName;
  final String label;
  final IconData? icon;
  final Color? iconColor;
  final bool selected;
  final bool danger;
  final bool first;
  final bool last;
  final bool indent;
  final String? trailing;
  final VoidCallback onTap;

  const ChoiceRow({
    super.key,
    required this.keyName,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.iconColor,
    this.danger = false,
    this.first = false,
    this.last = false,
    this.indent = false,
    this.trailing,
  });

  @override
  State<ChoiceRow> createState() => _ChoiceRowState();
}

class _ChoiceRowState extends State<ChoiceRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final accent = widget.selected && !widget.danger;
    final fg = widget.danger
        ? colors.destructive
        : accent
        ? colors.primary
        : colors.foreground;
    final iconColor = accent
        ? colors.primary
        : (widget.iconColor ?? colors.mutedForeground);
    return Column(
      children: [
        MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: Container(
              key: Key(widget.keyName),
              height: widget.first ? 64 : (widget.indent ? 40 : 52),
              padding: EdgeInsets.only(
                left: widget.indent ? 64 : 30,
                right: 24,
              ),
              decoration: BoxDecoration(
                color: _hovered && !widget.selected
                    ? colors.custom['surfaceLow']
                    : null,
                border: widget.selected
                    ? Border(left: BorderSide(color: colors.primary, width: 3))
                    : null,
              ),
              child: Row(
                children: [
                  if (widget.icon != null) ...[
                    Icon(widget.icon, size: 20, color: iconColor),
                    const SizedBox(width: 14),
                  ],
                  Text(
                    widget.label,
                    style: theme.textTheme.p.copyWith(color: fg),
                  ),
                  if (widget.trailing != null) ...[
                    const SizedBox(width: AppTokens.space3),
                    Text(
                      widget.trailing!,
                      style: theme.textTheme.custom['caption']!.copyWith(
                        color: colors.mutedForeground,
                      ),
                    ),
                  ],
                  const Spacer(),
                  Icon(
                    LucideIcons.chevronRight,
                    size: 14,
                    color: colors.custom['textFaint'],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (!widget.last)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.pagePaddingHorizontal,
            ),
            child: Container(height: 1, color: colors.custom['divider']),
          ),
      ],
    );
  }
}

/// 空态 / 错误态 / 完成页的容器卡（03-判断-加载失败 316,248 1132x720 白底 #E9EAEE 描边圆角 12，
/// 撑满内容区剩余高度，底部留白 32）。
Widget judgeStateContainer(BuildContext context, Widget child) {
  final colors = ShadTheme.of(context).colorScheme;
  return Padding(
    padding: const EdgeInsets.only(bottom: AppTokens.pagePaddingHorizontal),
    child: Container(
      key: const Key('judge-state-card'),
      decoration: BoxDecoration(
        color: colors.background,
        border: Border.all(color: colors.border),
        borderRadius: const BorderRadius.all(
          Radius.circular(AppTokens.radiusOverlay),
        ),
      ),
      child: child,
    ),
  );
}

/// 完成页统计单位（03-判断-收件箱已清空「3 条行动 · 1 个项目 · 2 条未来可能会」）。
const Map<String, String> _units = {
  '行动': '条行动',
  '项目': '个项目',
  '等待': '条等待',
  '未来可能会': '条未来可能会',
  '参考资料': '条参考资料',
  '垃圾箱': '条垃圾箱',
};

/// 完成页（03-判断-收件箱已清空）：successSoft 方块 + 勾、「判断完成」18/600、
/// 「N 张卡片已全部归类 …」12 textSub、底部居中「回到收集页」140x36。
Widget judgeDoneView(
  BuildContext context, {
  required Map<String, int> tally,
  required bool emptyAtEntry,
  required VoidCallback onExit,
}) {
  final theme = ShadTheme.of(context);
  final colors = theme.colorScheme;
  final total = tally.values.fold(0, (a, b) => a + b);
  final parts = [
    for (final e in tally.entries)
      if (e.value > 0) '${e.value} ${_units[e.key]}',
  ];
  return judgeStateContainer(
    context,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 36),
        Center(
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: colors.custom['successSoft'],
              borderRadius: const BorderRadius.all(
                Radius.circular(AppTokens.radiusContainer),
              ),
            ),
            child: Center(
              child: Icon(
                LucideIcons.check,
                size: 28,
                color: colors.custom['success'],
              ),
            ),
          ),
        ),
        const SizedBox(height: AppTokens.space4),
        Text(
          key: const Key('judge-done-title'),
          emptyAtEntry ? '收件箱已清空' : '判断完成',
          textAlign: TextAlign.center,
          style: theme.textTheme.h3.copyWith(color: colors.foreground),
        ),
        if (total > 0) ...[
          const SizedBox(height: 6),
          Text(
            key: const Key('judge-done-summary'),
            '$total 张卡片已全部归类 ${parts.join(' · ')}',
            textAlign: TextAlign.center,
            style: theme.textTheme.custom['caption']!.copyWith(
              color: colors.mutedForeground,
            ),
          ),
        ],
        const Spacer(),
        Center(
          child: TopBarButton(
            keyName: 'judgeBackToCollect',
            label: '回到收集页',
            style: TopBarButtonStyle.primary,
            height: 36,
            onTap: onExit,
          ),
        ),
        const SizedBox(height: AppTokens.space4 + 4),
      ],
    ),
  );
}
