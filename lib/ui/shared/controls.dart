import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../tokens.dart';

/// 分段控件（01-行动 1170,104 153x32「列表 / 日程」；05-沉淀「卡片 / 列表」）：
/// 轨道 fill surfaceHigh、stroke #E7E7EC；选中项白底 + stroke #DDDEE4 + 轻投影，
/// 文字 14/600 foreground；未选 14/400 textSub。互斥。
class SegmentedControl<T> extends StatelessWidget {
  final List<(T value, String label)> segments;
  final T value;
  final ValueChanged<T> onChanged;
  final String keyPrefix;

  const SegmentedControl({
    super.key,
    required this.segments,
    required this.value,
    required this.onChanged,
    this.keyPrefix = 'segment',
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final stroke = colors.border.withValues(alpha: 1);
    return Container(
      key: Key('$keyPrefix-control'),
      height: AppTokens.topBarControlHeight,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: colors.custom['surfaceHigh'],
        border: Border.all(color: stroke),
        borderRadius: const BorderRadius.all(
          Radius.circular(AppTokens.radiusControl),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (segValue, segLabel) in segments)
            _Segment(
              key: Key('$keyPrefix-$segValue'),
              label: segLabel,
              selected: segValue == value,
              onTap: () => onChanged(segValue),
            ),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _Segment({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final fg = selected ? colors.foreground : colors.mutedForeground;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: AppTokens.topBarControlHeight - 4,
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? colors.background : null,
          border: selected
              ? Border.all(color: colors.custom['borderStrong']!)
              : Border.all(color: colors.background.withValues(alpha: 0)),
          borderRadius: const BorderRadius.all(
            Radius.circular(AppTokens.radiusControl - 1),
          ),
          boxShadow: selected
              ? const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 2,
                    offset: Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: theme.textTheme.small.copyWith(
            color: fg,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

/// 状态 tab / 筛选 chip（01-行动 316,180「行动 12」92x28、316,224「全部」46x28）：
/// 高 28；选中 fill accentSoft + stroke accentBorder + 文字 accent；
/// 未选 fill surfaceHigh + stroke #E5E5EA + 文字 textSub。可带图标 / 计数 / 下拉箭头。
class StatusTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final String? count;
  final bool dropdown;
  final String keyName;
  final bool accentCount;

  const StatusTab({
    super.key,
    required this.label,
    required this.selected,
    required this.keyName,
    this.onTap,
    this.icon,
    this.count,
    this.dropdown = false,
    this.accentCount = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final fg = selected ? colors.primary : colors.mutedForeground;
    final caption = theme.textTheme.custom['caption']!;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        key: Key('tab-$keyName'),
        height: AppTokens.filterRowHeight,
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
        decoration: BoxDecoration(
          color: selected ? colors.accent : colors.custom['surfaceHigh'],
          border: Border.all(
            color: selected
                ? colors.custom['accentBorder']!
                : const Color(0xFFE5E5EA),
          ),
          borderRadius: const BorderRadius.all(
            Radius.circular(AppTokens.radiusControl),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: fg),
              const SizedBox(width: AppTokens.space1 + 2),
            ],
            Text(
              label,
              style: theme.textTheme.small.copyWith(
                color: fg,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: AppTokens.space1 + 2),
              Text(
                count!,
                style: caption.copyWith(
                  color: selected || accentCount
                      ? colors.primary
                      : colors.custom['textFaint'],
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (dropdown) ...[
              const SizedBox(width: 2),
              Icon(LucideIcons.chevronDown, size: 13, color: fg),
            ],
          ],
        ),
      ),
    );
  }
}

/// 次级描边按钮（01-行动 488,224「保存为清单视图」132x28、628,224「多选」84x28；
/// 13-交互状态：Ghost / Danger 同规则，Pressed 加深 8%，Hover 边框加深）。
class OutlineAction extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final String keyName;
  final bool danger;

  const OutlineAction({
    super.key,
    required this.label,
    required this.keyName,
    this.onTap,
    this.icon,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final fg = danger ? colors.destructive : colors.foreground;
    final border = danger ? colors.destructive : colors.custom['borderStrong']!;
    return ShadButton.ghost(
      key: Key('outline-action-$keyName'),
      height: AppTokens.filterRowHeight,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
      backgroundColor: colors.background,
      hoverBackgroundColor: colors.custom['surfaceHigh'],
      pressedBackgroundColor: colors.custom['surfaceHigh'],
      foregroundColor: fg,
      hoverForegroundColor: fg,
      decoration: ShadDecoration(
        border: ShadBorder.all(
          color: border,
          width: 1,
          radius: const BorderRadius.all(
            Radius.circular(AppTokens.radiusControl),
          ),
        ),
        focusedBorder: ShadBorder.all(
          color: colors.primary,
          width: 1,
          radius: const BorderRadius.all(
            Radius.circular(AppTokens.radiusControl),
          ),
        ),
      ),
      leading: icon == null ? null : Icon(icon, size: 13),
      onPressed: onTap,
      child: Text(label, style: theme.textTheme.small),
    );
  }
}

/// 键位提示的圆形收起按钮（01-行动 1420,224 28x28「⌄」白底 stroke #DCDCE2）。
class IconSquareButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String keyName;
  final String? tooltip;

  const IconSquareButton({
    super.key,
    required this.icon,
    required this.keyName,
    this.onTap,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return ShadIconButton.ghost(
      key: Key('icon-button-$keyName'),
      width: AppTokens.filterRowHeight,
      height: AppTokens.filterRowHeight,
      padding: EdgeInsets.zero,
      backgroundColor: colors.background,
      hoverBackgroundColor: colors.custom['surfaceHigh'],
      foregroundColor: colors.mutedForeground,
      decoration: ShadDecoration(
        border: ShadBorder.all(
          color: colors.custom['borderStrong']!,
          width: 1,
          radius: const BorderRadius.all(
            Radius.circular(AppTokens.radiusControl),
          ),
        ),
      ),
      icon: Icon(icon, size: 14),
      onPressed: onTap,
    );
  }
}

/// 进度条（13-交互状态：轨道 #E9EAEE，填充 accent，全圆角）。
class AppProgressBar extends StatelessWidget {
  final double value;

  const AppProgressBar({super.key, required this.value});

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final radius = const BorderRadius.all(Radius.circular(2));
    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        children: [
          Container(
            height: 4,
            decoration: BoxDecoration(
              color: colors.border,
              borderRadius: radius,
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              height: 4,
              width: constraints.maxWidth * value.clamp(0, 1),
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: radius,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum TopBarButtonStyle { primary, outline, soft }

/// 顶栏 / 卡片按钮（02-收集 1100,104「快速入口」216x32 白底 #DCDCE2 描边、
/// 1330,104「开始判断」118x32 主色、1320,255「展开面板」112x30 accent 软底；
/// 03-判断 966,104「顺序 LIFO」激活态软底 / 1082,104「引导模式」未激活描边）：
/// 高 32（可改，描边样式含描边），文字 14/500，图标 15；主色按钮禁用时退为描边样式
/// （02-收集-收件箱空「开始判断 0」白底描边、文字 foreground）。
class TopBarButton extends StatelessWidget {
  final String label;
  final String keyName;
  final IconData? icon;
  final VoidCallback? onTap;
  final TopBarButtonStyle style;
  final double height;
  final double iconSize;

  const TopBarButton({
    super.key,
    required this.label,
    required this.keyName,
    this.icon,
    this.onTap,
    this.style = TopBarButtonStyle.outline,
    this.height = AppTokens.topBarControlHeight,
    this.iconSize = 15,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final disabled = onTap == null;
    final effective = disabled && style == TopBarButtonStyle.primary
        ? TopBarButtonStyle.outline
        : style;
    final (bg, hoverBg, fg) = switch (effective) {
      TopBarButtonStyle.primary => (
        colors.primary,
        colors.primary.withValues(alpha: 0.9),
        colors.primaryForeground,
      ),
      TopBarButtonStyle.soft => (colors.accent, colors.accent, colors.primary),
      TopBarButtonStyle.outline => (
        colors.background,
        colors.custom['surfaceHigh']!,
        colors.foreground,
      ),
    };
    final radius = const BorderRadius.all(
      Radius.circular(AppTokens.radiusControl),
    );
    final stroke = effective == TopBarButtonStyle.primary
        ? null
        : colors.custom['borderStrong']!;
    // 描边（ShadBorder width 1）由 ShadDecorator 画在内容约束之外：Container 按
    // BoxDecoration.padding 把 child 内缩，实际总高 = height + 上下描边。传给
    // ShadButton 的高度扣掉上下各 1px 描边，[height] 语义保持「渲染总高」
    //（UI-COL-1 顶栏控件统一 32，2026-12-06 已确认描边按钮 34 是缺陷）。
    final innerHeight = stroke == null ? height : height - 2;
    return ShadButton(
      key: Key(keyName),
      height: innerHeight,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space3),
      backgroundColor: bg,
      hoverBackgroundColor: hoverBg,
      pressedBackgroundColor: hoverBg,
      foregroundColor: fg,
      hoverForegroundColor: fg,
      decoration: ShadDecoration(
        border: stroke == null
            ? null
            : ShadBorder.all(color: stroke, width: 1, radius: radius),
        focusedBorder: ShadBorder.all(
          color: colors.primary,
          width: 1,
          radius: radius,
        ),
      ),
      leading: icon == null ? null : Icon(icon, size: iconSize),
      onPressed: onTap,
      child: Text(label, style: theme.textTheme.small),
    );
  }
}
