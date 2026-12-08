import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../tokens.dart';

/// 选项条目：两问的大卡（icon）与三分支的 tile 卡（tileColorKey + tileIcon）共用。
typedef GuideOption = ({
  Key key,
  IconData icon,
  String? tileColorKey,
  String label,
  String desc,
  bool danger,
  VoidCallback onTap,
});

/// 两问大选项卡（07 第一问 / 第二问 535x104）：白底 stroke #E3E3E9，
/// hover = accentSoft 底 + accentBorder 描边（设计稿蓝色卡为 hover / 选中展示态）。
class BigOptionCard extends StatefulWidget {
  final GuideOption option;

  const BigOptionCard({super.key, required this.option});

  @override
  State<BigOptionCard> createState() => _BigOptionCardState();
}

class _BigOptionCardState extends State<BigOptionCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final o = widget.option;
    final fg = o.danger ? colors.destructive : colors.foreground;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        key: o.key,
        behavior: HitTestBehavior.opaque,
        onTap: o.onTap,
        child: Container(
          height: 104,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _hovered ? colors.accent : colors.background,
            border: Border.all(
              color: _hovered
                  ? colors.custom['accentBorder']!
                  : colors.input,
            ),
            borderRadius: const BorderRadius.all(
              Radius.circular(AppTokens.radiusContainer),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    o.icon,
                    size: 18,
                    color: o.danger
                        ? colors.destructive
                        : (_hovered ? colors.primary : colors.mutedForeground),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    o.label,
                    style: theme.textTheme.small.copyWith(color: fg),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                o.desc,
                maxLines: 2,
                style: theme.textTheme.custom['caption']!.copyWith(
                  color: colors.mutedForeground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 三分支 tile 卡（07 不需要行动 / 延迟页项目区 352x120）：
/// tile 36x36 分区色 + 图标 18、标题 14、说明 12；selected = accentSoft + accentBorder。
class TileOption extends StatefulWidget {
  final GuideOption option;
  final bool selected;

  const TileOption({super.key, required this.option, this.selected = false});

  @override
  State<TileOption> createState() => _TileOptionState();
}

class _TileOptionState extends State<TileOption> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final o = widget.option;
    final emphasized = widget.selected || _hovered;
    final fg = o.danger ? colors.destructive : colors.foreground;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        key: o.key,
        behavior: HitTestBehavior.opaque,
        onTap: o.onTap,
        child: Container(
          width: 352,
          height: 120,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: emphasized ? colors.accent : colors.background,
            border: Border.all(
              color: emphasized
                  ? colors.custom['accentBorder']!
                  : colors.input,
            ),
            borderRadius: const BorderRadius.all(
              Radius.circular(AppTokens.radiusContainer),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.custom[o.tileColorKey!],
                  borderRadius: const BorderRadius.all(
                    Radius.circular(AppTokens.radiusContainer),
                  ),
                ),
                child: Icon(
                  o.icon,
                  size: 18,
                  color: o.danger ? colors.destructive : colors.mutedForeground,
                ),
              ),
              const Spacer(),
              Text(o.label, style: theme.textTheme.small.copyWith(color: fg)),
              const SizedBox(height: 4),
              Text(
                o.desc,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.custom['caption']!.copyWith(
                  color: colors.mutedForeground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 第三问整行选项（07-第三问 1084x56）：tile 32x32 分区色 + 标题 14.5 + 说明 12。
class RowOption extends StatefulWidget {
  final GuideOption option;

  const RowOption({super.key, required this.option});

  @override
  State<RowOption> createState() => _RowOptionState();
}

class _RowOptionState extends State<RowOption> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final o = widget.option;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        key: o.key,
        behavior: HitTestBehavior.opaque,
        onTap: o.onTap,
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: _hovered ? colors.custom['surfaceLow'] : colors.background,
            border: Border.all(color: colors.input),
            borderRadius: const BorderRadius.all(
              Radius.circular(AppTokens.radiusContainer),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.custom[o.tileColorKey!],
                  borderRadius: const BorderRadius.all(
                    Radius.circular(AppTokens.radiusControl),
                  ),
                ),
                child: Icon(o.icon, size: 16, color: colors.mutedForeground),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      o.label,
                      style: theme.textTheme.small.copyWith(
                        color: o.danger ? colors.destructive : colors.foreground,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      o.desc,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.custom['caption']!.copyWith(
                        color: colors.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 选中态 chip（07-立即执行 项目关联 300x36 / 延迟页日期框 220x36）。
class SelectChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const SelectChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? colors.accent : colors.custom['surfaceHigh'],
          border: Border.all(
            color: selected
                ? colors.custom['accentBorder']!
                : colors.input,
          ),
          borderRadius: const BorderRadius.all(
            Radius.circular(AppTokens.radiusContainer),
          ),
        ),
        child: Text(
          label,
          style: theme.textTheme.small.copyWith(
            color: selected ? colors.primary : colors.foreground,
          ),
        ),
      ),
    );
  }
}
