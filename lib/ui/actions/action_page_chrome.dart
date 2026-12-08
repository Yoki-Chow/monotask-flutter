import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../tokens.dart';

/// 分组标题（01-行动 318,274 1072x26：「今天 · 11月21日 周六」14/600，高 26）。
class GroupHeader extends StatelessWidget {
  final String title;
  const GroupHeader({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return SizedBox(
      height: 26,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          title,
          style: theme.textTheme.p.copyWith(
            color: theme.colorScheme.foreground,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

/// 今日清空横幅（01-行动-今日清空 370,482 1032x36：通栏 successSoft 底，勾图标 + 12 字居中）。
/// 不叫 Banner：flutter/widgets.dart 已有同名 widget。
class ActionsBanner extends StatelessWidget {
  final String text;
  const ActionsBanner(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final fg = theme.colorScheme.custom['success']!;
    return Container(
      key: const Key('banner-today'),
      height: 36,
      decoration: BoxDecoration(
        color: theme.colorScheme.custom['successSoft'],
        borderRadius: const BorderRadius.all(
          Radius.circular(AppTokens.radiusControl),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(LucideIcons.check, size: 14, color: fg),
          const SizedBox(width: AppTokens.space2),
          Text(
            text,
            style: theme.textTheme.custom['caption']!.copyWith(color: fg),
          ),
        ],
      ),
    );
  }
}
