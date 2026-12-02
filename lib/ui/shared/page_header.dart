import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../tokens.dart';

/// 页面顶栏（13-交互状态 / P2-19 顶栏规范）：标题 28/600 左对齐（01-行动 318,100），
/// 右侧控件高 32、右缘对齐内容右缘、与标题垂直居中。
/// [trailing] 从左到右排列；[subtitle] 紧随标题（03-判断「第 3 张 · 共 6 张」12/400 textSub）。
class PageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> trailing;
  final VoidCallback? onBack;

  /// 标题占位宽（03-判断 318,100 120x34：「判断」只占 56，但副标题从 446 起），
  /// null = 按文字实际宽度排。
  final double? titleWidth;

  /// 紧随副标题的控件（03-判断 586,115 160x5 进度条），与标题垂直居中。
  final Widget? afterSubtitle;

  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing = const [],
    this.onBack,
    this.titleWidth,
    this.afterSubtitle,
  });

  /// 标题行高：28 号字 × 34 行高，顶栏控件以它为垂直中心。
  static const double height = AppTokens.titleHeight + 8;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return SizedBox(
      key: const Key('page-header'),
      height: height,
      child: Row(
        children: [
          if (onBack != null) ...[
            ShadIconButton.ghost(
              key: const Key('page-back'),
              width: 32,
              height: 32,
              padding: EdgeInsets.zero,
              icon: Icon(
                LucideIcons.chevronLeft,
                size: 18,
                color: colors.mutedForeground,
              ),
              onPressed: onBack,
            ),
            const SizedBox(width: AppTokens.space2),
          ],
          SizedBox(
            width: titleWidth,
            child: Text(
              title,
              key: const Key('page-title'),
              style: theme.textTheme.h1.copyWith(color: colors.foreground),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(width: AppTokens.space3),
            Text(
              subtitle!,
              style: theme.textTheme.custom['caption']!.copyWith(
                color: colors.mutedForeground,
              ),
            ),
          ],
          ?afterSubtitle,
          const Spacer(),
          ...trailing,
        ],
      ),
    );
  }
}

/// 键位提示（13-交互状态 kbd：42x18，fill surfaceLow，stroke #DFE0E6，12 textSub）。
class KbdHint extends StatelessWidget {
  final String label;

  const KbdHint(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Container(
      key: const Key('kbd-hint'),
      height: 18,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space1),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.custom['surfaceLow'],
        border: Border.all(color: const Color(0xFFDFE0E6)),
        borderRadius: const BorderRadius.all(
          Radius.circular(AppTokens.radiusControl),
        ),
      ),
      child: Text(
        label,
        style: theme.textTheme.custom['caption']!.copyWith(
          color: colors.mutedForeground,
        ),
      ),
    );
  }
}

/// 页内搜索框（13-交互状态：宽 260 高 32，fill surfaceHigh，stroke #E3E3E9；
/// 占位 12.5 → 14 textFaint；右侧 kbd 提示；聚焦 stroke accent）。
class SearchBox extends StatefulWidget {
  final String placeholder;
  final String? kbdLabel;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;
  final TextEditingController? controller;
  final String? keyName;
  final bool autofocus;

  const SearchBox({
    super.key,
    required this.placeholder,
    this.kbdLabel,
    this.onChanged,
    this.onSubmitted,
    this.controller,
    this.keyName,
    this.autofocus = false,
  });

  @override
  State<SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<SearchBox> {
  late final TextEditingController _controller =
      widget.controller ?? TextEditingController();
  final _focus = FocusNode();
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = _controller.text.isNotEmpty;
    _controller.addListener(_syncText);
    _focus.addListener(_syncFocus);
  }

  void _syncText() {
    final has = _controller.text.isNotEmpty;
    if (has != _hasText) setState(() => _hasText = has);
  }

  void _syncFocus() => setState(() {});

  @override
  void dispose() {
    _controller.removeListener(_syncText);
    _focus.removeListener(_syncFocus);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Container(
      key: Key('search-box-${widget.keyName ?? 'default'}'),
      width: AppTokens.searchFieldWidth,
      height: AppTokens.topBarControlHeight,
      decoration: BoxDecoration(
        color: colors.custom['surfaceHigh'],
        border: Border.all(
          color: _focus.hasFocus ? colors.primary : colors.input,
        ),
        borderRadius: const BorderRadius.all(
          Radius.circular(AppTokens.radiusControl),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
      child: Row(
        children: [
          Icon(
            LucideIcons.search,
            size: 14,
            color: _hasText
                ? colors.mutedForeground
                : colors.custom['textFaint'],
          ),
          const SizedBox(width: AppTokens.space2),
          Expanded(
            child: ShadInput(
              key: Key('search-input-${widget.keyName ?? 'default'}'),
              controller: _controller,
              focusNode: _focus,
              autofocus: widget.autofocus,
              placeholder: Text(widget.placeholder),
              placeholderStyle: theme.textTheme.p.copyWith(
                color: colors.custom['textFaint'],
              ),
              style: theme.textTheme.p,
              padding: EdgeInsets.zero,
              // 外框由本容器的 BoxDecoration 承担，输入框自身去边框去底色。
              decoration: ShadDecoration(
                border: ShadBorder.all(width: 0),
                focusedBorder: ShadBorder.all(width: 0),
                secondaryBorder: ShadBorder.all(width: 0),
                secondaryFocusedBorder: ShadBorder.all(width: 0),
                color: colors.background.withValues(alpha: 0),
                shadows: const [],
              ),
              onChanged: widget.onChanged,
              onSubmitted: (_) => widget.onSubmitted?.call(),
            ),
          ),
          // 有查询词时隐藏键位提示，避免与清除按钮重叠（审查 P2-7）。
          if (widget.kbdLabel != null && !_hasText) ...[
            const SizedBox(width: AppTokens.space1),
            KbdHint(widget.kbdLabel!),
          ],
          if (_hasText) ...[
            const SizedBox(width: AppTokens.space1),
            GestureDetector(
              onTap: () {
                _controller.clear();
                widget.onChanged?.call('');
              },
              child: Icon(
                LucideIcons.x,
                size: 14,
                color: colors.mutedForeground,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
