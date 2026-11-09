import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/enums.dart';
import 'format.dart';

/// 通用条目行：标题 + muted 描述 + 右侧状态徽章（日程 / 循环 / 估时 / 类型）。
/// active 行动可带完成按钮；整行点击打开右栏详情；盒子页可带行内操作。
class ItemTile extends StatelessWidget {
  final TaskItem item;
  final VoidCallback? onTap;
  final VoidCallback? onComplete;
  final VoidCallback? onRecycle;
  final Widget? trailingAction;
  final bool showKind;

  const ItemTile({
    super.key,
    required this.item,
    this.onTap,
    this.onComplete,
    this.onRecycle,
    this.trailingAction,
    this.showKind = false,
  });

  static const _kindLabels = {
    Kind.inbox: '收件',
    Kind.project: '项目',
    Kind.action: '行动',
    Kind.someday: '未来',
    Kind.waiting: '等待',
    Kind.reference: '资料',
  };

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final badges = <Widget>[
      if (showKind && item.kind != Kind.action)
        ShadBadge.outline(
          child: Text(_kindLabels[item.kind] ?? item.kind.name),
        ),
      if (item.scheduledAt != null)
        ShadBadge.outline(child: Text(scheduleLabel(item.scheduledAt!))),
      if (item.recurrenceDays != null)
        ShadBadge.secondary(child: Text('每${item.recurrenceDays}天')),
      if (item.estimatedMinutes != null)
        ShadBadge.secondary(child: Text('${item.estimatedMinutes}分钟')),
    ];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        key: Key('tile-${item.id}'),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            if (onComplete != null) ...[
              _CompleteDot(onComplete: onComplete!),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.title, style: theme.textTheme.list),
                  if (item.note != null && item.note!.isNotEmpty)
                    Text(item.note!, style: theme.textTheme.muted),
                ],
              ),
            ),
            if (badges.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Wrap(spacing: 4, runSpacing: 4, children: badges),
              ),
            if (onRecycle != null)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: ShadButton.ghost(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  onPressed: onRecycle,
                  child: const Text('回炉'),
                ),
              ),
            ?trailingAction,
          ],
        ),
      ),
    );
  }
}

class _CompleteDot extends StatelessWidget {
  final VoidCallback onComplete;

  const _CompleteDot({required this.onComplete});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return GestureDetector(
      key: const Key('completeDot'),
      behavior: HitTestBehavior.opaque,
      onTap: onComplete,
      child: Icon(
        LucideIcons.circle,
        size: 18,
        color: theme.colorScheme.mutedForeground,
      ),
    );
  }
}
