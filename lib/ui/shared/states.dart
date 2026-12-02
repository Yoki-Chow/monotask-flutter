import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../tokens.dart';

/// 空态（01-行动-空列表：56x56 图标底 surfaceHigh + 32px 图标，标题 14，
/// 说明 12 textSub，主按钮 130x32 带图标；NN/g 三要素：状态说明 + 线索 + 下一步 CTA）。
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? description;
  final Widget? action;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: colors.custom['surfaceHigh'],
              borderRadius: const BorderRadius.all(
                Radius.circular(AppTokens.radiusContainer),
              ),
            ),
            child: Center(
              child: Icon(icon, size: 32, color: colors.mutedForeground),
            ),
          ),
          const SizedBox(height: AppTokens.space3),
          Text(
            key: const Key('state-title'),
            title,
            style: theme.textTheme.p.copyWith(
              color: colors.foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (description != null) ...[
            const SizedBox(height: AppTokens.space1),
            Text(
              key: const Key('state-description'),
              description!,
              textAlign: TextAlign.center,
              style: theme.textTheme.custom['caption']!.copyWith(
                color: colors.mutedForeground,
              ),
            ),
          ],
          if (action != null) ...[
            const SizedBox(height: AppTokens.space3),
            action!,
          ],
        ],
      ),
    );
  }
}

/// 错误态（01-行动-加载失败：56x56 图标底 dangerSoft + 32px 危险图标，标题 14，
/// 说明 12 textSub 可两行，主按钮「重试」140x34 + 描边按钮「打开日志目录」140x34，间距 20）。
class ErrorState extends StatelessWidget {
  final String title;
  final String description;
  final VoidCallback? onRetry;
  final VoidCallback? onOpenLogs;
  final String retryLabel;
  final String logsLabel;

  const ErrorState({
    super.key,
    required this.title,
    required this.description,
    this.onRetry,
    this.onOpenLogs,
    this.retryLabel = '重试',
    this.logsLabel = '打开日志目录',
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: colors.custom['dangerSoft'],
              borderRadius: const BorderRadius.all(
                Radius.circular(AppTokens.radiusContainer),
              ),
            ),
            child: Center(
              child: Icon(
                LucideIcons.circleAlert,
                size: 32,
                color: colors.destructive,
              ),
            ),
          ),
          const SizedBox(height: AppTokens.space3),
          Text(
            key: const Key('state-title'),
            title,
            style: theme.textTheme.p.copyWith(
              color: colors.foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppTokens.space1),
          Text(
            key: const Key('state-description'),
            description,
            textAlign: TextAlign.center,
            style: theme.textTheme.custom['caption']!.copyWith(
              color: colors.mutedForeground,
            ),
          ),
          if (onRetry != null || onOpenLogs != null) ...[
            const SizedBox(height: AppTokens.space3),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (onRetry != null)
                  ShadButton(
                    key: const Key('state-retry'),
                    height: 34,
                    onPressed: onRetry,
                    leading: const Icon(LucideIcons.rotateCw, size: 14),
                    child: Text(retryLabel),
                  ),
                if (onRetry != null && onOpenLogs != null)
                  const SizedBox(width: AppTokens.space4 + 4),
                if (onOpenLogs != null)
                  ShadButton.ghost(
                    key: const Key('state-open-logs'),
                    height: 34,
                    backgroundColor: colors.background,
                    foregroundColor: colors.foreground,
                    hoverBackgroundColor: colors.custom['surfaceHigh'],
                    decoration: ShadDecoration(
                      border: ShadBorder.all(
                        color: colors.custom['borderStrong']!,
                        width: 1,
                        radius: const BorderRadius.all(
                          Radius.circular(AppTokens.radiusControl),
                        ),
                      ),
                    ),
                    onPressed: onOpenLogs,
                    child: Text(logsLabel),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// 骨架行（01-行动-加载中：18px 圆 fill border，标题条 14 高 fill border，
/// 元信息条 120x10 fill surfaceHigh，分隔线 surfaceHigh，节距 54）。
class SkeletonRow extends StatelessWidget {
  const SkeletonRow({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final bar = BoxDecoration(
      color: colors.border,
      borderRadius: const BorderRadius.all(
        Radius.circular(AppTokens.radiusControl),
      ),
    );
    return Column(
      children: [
        SizedBox(
          height: 54,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Container(
                  width: 18,
                  height: 18,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFFE9EAEE),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(width: 672, height: 14, decoration: bar),
                  ),
                ),
                Container(
                  width: 120,
                  height: 10,
                  decoration: BoxDecoration(
                    color: colors.custom['surfaceHigh'],
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 16, right: 14),
          child: Container(height: 1, color: colors.custom['surfaceHigh']),
        ),
      ],
    );
  }
}

class SkeletonList extends StatelessWidget {
  final int rows;
  const SkeletonList({super.key, this.rows = 6});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [for (var i = 0; i < rows; i++) const SkeletonRow()],
    );
  }
}

/// 浮动提示（01-行动-保存失败：360x64 白底，边框按级别着色；
/// 20px 图标 + 标题 14 + 说明 12 textFaint + 「重试」软底小按钮 + 关闭 ×；
/// 右下角浮于列表之上，允许覆盖列表尾部）。
class AppToast extends StatelessWidget {
  final String title;
  final String? description;
  final VoidCallback? onRetry;
  final VoidCallback? onClose;
  final bool danger;
  final String keyName;

  const AppToast({
    super.key,
    required this.title,
    required this.keyName,
    this.description,
    this.onRetry,
    this.onClose,
    this.danger = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final accent = danger ? colors.destructive : colors.primary;
    return Container(
      key: Key('toast-$keyName'),
      width: 360,
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: AppTokens.space4),
      decoration: BoxDecoration(
        color: colors.background,
        border: Border.all(color: accent),
        borderRadius: const BorderRadius.all(
          Radius.circular(AppTokens.radiusContainer),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 8,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(
            danger ? LucideIcons.circleAlert : LucideIcons.circleCheck,
            size: 20,
            color: accent,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.small.copyWith(
                    color: colors.foreground,
                  ),
                ),
                if (description != null)
                  Text(
                    description!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.custom['caption']!.copyWith(
                      color: colors.custom['textFaint'],
                    ),
                  ),
              ],
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(width: AppTokens.space2),
            GestureDetector(
              onTap: onRetry,
              child: Container(
                key: const Key('toast-retry'),
                height: 22,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space2,
                ),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.accent,
                  border: Border.all(color: colors.custom['borderStrong']!),
                  borderRadius: const BorderRadius.all(
                    Radius.circular(AppTokens.radiusControl),
                  ),
                ),
                child: Text(
                  '重试',
                  style: theme.textTheme.custom['caption']!.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
          if (onClose != null) ...[
            const SizedBox(width: AppTokens.space1),
            GestureDetector(
              onTap: onClose,
              child: Icon(
                LucideIcons.x,
                size: 12,
                color: colors.mutedForeground,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 判断卡上的标签 chip（03-判断 350,286「#工作」44x24：accent 文字 11.5 → 12，软底 accentSoft）
/// 与「+ 添加标签」虚线 chip（416,286 92x24，textFaint）。
class SoftChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool dashed;
  final VoidCallback? onTap;
  final String? keyName;
  final bool accent;

  const SoftChip(
    this.label, {
    super.key,
    this.icon,
    this.dashed = false,
    this.onTap,
    this.keyName,
    this.accent = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final fg = accent && !dashed ? colors.primary : colors.mutedForeground;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        key: keyName == null ? null : Key('chip-$keyName'),
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
        decoration: BoxDecoration(
          color: dashed ? null : colors.accent,
          border: dashed ? Border.all(color: colors.input, width: 1) : null,
          borderRadius: const BorderRadius.all(
            Radius.circular(AppTokens.radiusControl),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon!, size: 12, color: fg),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: theme.textTheme.custom['caption']!.copyWith(color: fg),
            ),
          ],
        ),
      ),
    );
  }
}
