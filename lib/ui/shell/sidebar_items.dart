import 'package:flutter/material.dart' show Tooltip;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../tokens.dart';

/// sidebar.dart 拆出的行组件：可点击行 SidebarHoverTile、导航项 SidebarItem。

/// 侧栏项：一级 38 高（节距 42），二级 32 高（节距 34）；选中底 accentSoft、
/// 文字与图标 accent；计数 12 号 textFaint（选中时 accent）。
class SidebarItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool collapsed;
  final bool sub;
  final Widget? count;
  final VoidCallback onTap;

  const SidebarItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.collapsed,
    required this.onTap,
    this.sub = false,
    this.count,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final fg = selected ? colors.primary : colors.foreground;
    final iconColor = selected ? colors.primary : colors.mutedForeground;
    if (collapsed) {
      // 01-行动-p01：块 44x44、圆角 12；计数药丸贴块右上并外扩 4（rail 内 x 36..58）。
      return SizedBox(
        height: 44,
        child: Tooltip(
          message: label,
          waitDuration: const Duration(milliseconds: 300),
          child: SidebarHoverTile(
            selected: selected,
            radius: 12,
            onTap: onTap,
            semanticsLabel: label,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                Icon(icon, size: 20, color: iconColor),
                if (count != null) Positioned(top: 2, right: -4, child: count!),
              ],
            ),
          ),
        ),
      );
    }
    return SizedBox(
      height: sub
          ? AppTokens.sidebarSubItemHeight
          : AppTokens.sidebarItemHeight,
      child: SidebarHoverTile(
        selected: selected,
        onTap: onTap,
        semanticsLabel: label,
        child: Padding(
          padding: EdgeInsets.only(
            left: sub ? 12 : AppTokens.space3,
            right: AppTokens.space3,
          ),
          child: Row(
            children: [
              Icon(icon, size: sub ? 14 : 16, color: iconColor),
              const SizedBox(width: AppTokens.space2),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.p.copyWith(
                    color: fg,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              ?count,
            ],
          ),
        ),
      ),
    );
  }
}

/// 侧栏可点击行：选中底 accentSoft，悬停底 surfaceHigh，圆角 4（折叠态 12）。
/// 语义为 button + selected + 名称（audit C2：UIA 树里原是裸 text 节点）。
/// 不用 InkWell：壳层树里没有 Material 祖先。
class SidebarHoverTile extends StatefulWidget {
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final double? radius;
  final String? semanticsLabel;

  const SidebarHoverTile({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
    this.radius,
    this.semanticsLabel,
  });

  @override
  State<SidebarHoverTile> createState() => _SidebarHoverTileState();
}

class _SidebarHoverTileState extends State<SidebarHoverTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final bg = widget.selected
        ? colors.accent
        : (_hovered
              ? colors.custom['surfaceHigh']
              : colors.background.withValues(alpha: 0));
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.semanticsLabel,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.all(
                Radius.circular(widget.radius ?? AppTokens.radiusControl),
              ),
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
