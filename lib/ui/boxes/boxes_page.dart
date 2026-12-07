import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/app_clock.dart';
import '../../domain/transition.dart';
import '../shared/page_header.dart';
import '../shared/search_field.dart';
import '../shared/states.dart';
import '../tokens.dart';

/// 盒子列表页（UI-BOX-1 / UI-BOX-3，2026-12-07 改版）：侧栏「沉淀」分区的
/// 未来可能会 / 参考资料 两个独立入口（push / back），页头 标题 + 搜索框 +
/// 返回，主体是条目列表；未来可能会的行内有「回炉」「升级为行动」纯文本
/// 操作，点行打开详情面板。旧沉淀汇总页（四张分区卡 / 表格视图 / 底部入口条）
/// 已随 2026-12-07 文档改版取消。
class SomedayPage extends StatelessWidget {
  final AppDatabase db;
  final VoidCallback onExit;
  final void Function(String itemId) onOpenDetail;

  const SomedayPage({
    super.key,
    required this.db,
    required this.onExit,
    required this.onOpenDetail,
  });

  @override
  Widget build(BuildContext context) {
    return _BoxListPage(
      db: db,
      title: '未来可能会',
      searchKeyName: 'somedaySearch',
      stream: db.watchSomeday(),
      listKey: 'somedayList',
      emptyTitle: '未来可能会是空的',
      upgrade: true,
      onExit: onExit,
      onOpenDetail: onOpenDetail,
    );
  }
}

class ReferencePage extends StatelessWidget {
  final AppDatabase db;
  final VoidCallback onExit;
  final void Function(String itemId) onOpenDetail;

  const ReferencePage({
    super.key,
    required this.db,
    required this.onExit,
    required this.onOpenDetail,
  });

  @override
  Widget build(BuildContext context) {
    return _BoxListPage(
      db: db,
      title: '参考资料',
      searchKeyName: 'referenceSearch',
      stream: db.watchReference(),
      listKey: 'referenceList',
      emptyTitle: '参考资料是空的',
      onExit: onExit,
      onOpenDetail: onOpenDetail,
    );
  }
}

class _BoxListPage extends StatefulWidget {
  final AppDatabase db;
  final String title;
  final String searchKeyName;
  final Stream<List<TaskItem>> stream;
  final String listKey;
  final String emptyTitle;
  final bool upgrade;
  final VoidCallback onExit;
  final void Function(String itemId) onOpenDetail;

  const _BoxListPage({
    required this.db,
    required this.title,
    required this.searchKeyName,
    required this.stream,
    required this.listKey,
    required this.emptyTitle,
    this.upgrade = false,
    required this.onExit,
    required this.onOpenDetail,
  });

  @override
  State<_BoxListPage> createState() => _BoxListPageState();
}

class _BoxListPageState extends State<_BoxListPage> {
  late final TransitionService _ts = TransitionService(widget.db);
  String _query = '';

  Future<void> _upgradeToAction(TaskItem item) async {
    await _ts.toInbox(item.id);
    await _ts.classify(item.id, const ToAction());
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.pagePaddingHorizontal,
        AppTokens.pagePaddingTop,
        AppTokens.pagePaddingHorizontal,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: widget.title,
            onBack: widget.onExit,
            trailing: [
              SearchBox(
                keyName: widget.searchKeyName,
                placeholder: '搜索${widget.title}…',
                onChanged: (v) => setState(() => _query = v),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.space3),
          Expanded(
            child: StreamBuilder<List<TaskItem>>(
              stream: widget.stream,
              builder: (context, snap) {
                final items = snap.data ?? const <TaskItem>[];
                final filtered = items
                    .where((i) => matchesQuery(i, _query))
                    .toList();
                if (filtered.isEmpty) {
                  return Center(
                    child: EmptyState(
                      icon: LucideIcons.inbox,
                      title: widget.emptyTitle,
                      description: _query.isEmpty ? null : '换个关键词试试',
                    ),
                  );
                }
                return StreamBuilder<Map<String, List<Tag>>>(
                  stream: widget.db.watchTagsByItem(),
                  builder: (context, tagsSnap) {
                    final tagsByItem =
                        tagsSnap.data ?? const <String, List<Tag>>{};
                    return ListView.separated(
                      key: Key(widget.listKey),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 4),
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        return _BoxItemRow(
                          item: item,
                          tags: tagsByItem[item.id] ?? const <Tag>[],
                          upgrade: widget.upgrade,
                          onOpen: () => widget.onOpenDetail(item.id),
                          onRecycle: () => _ts.toInbox(item.id),
                          onUpgrade: () => _upgradeToAction(item),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
          const SizedBox(height: AppTokens.pagePaddingHorizontal),
        ],
      ),
    );
  }
}

/// 盒内条目行（05 p00 340,320）：标题 14 + 标签 chip + 行尾 回炉 / 升级为行动。
class _BoxItemRow extends StatelessWidget {
  final TaskItem item;
  final List<Tag> tags;
  final bool upgrade;
  final VoidCallback onOpen;
  final VoidCallback onRecycle;
  final VoidCallback onUpgrade;

  const _BoxItemRow({
    required this.item,
    required this.tags,
    required this.upgrade,
    required this.onOpen,
    required this.onRecycle,
    required this.onUpgrade,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onOpen,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.all(
            Radius.circular(AppTokens.radiusControl),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.small.copyWith(color: colors.foreground),
              ),
            ),
            for (final t in tags) ...[
              const SizedBox(width: 8),
              Text(
                '#${t.name}',
                style: theme.textTheme.custom['caption']!.copyWith(
                  color: colors.custom['textFaint'],
                ),
              ),
            ],
            const SizedBox(width: 12),
            GestureDetector(
              key: Key('recycle-${item.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: onRecycle,
              child: Text(
                '回炉',
                style: theme.textTheme.custom['caption']!.copyWith(
                  color: colors.mutedForeground,
                ),
              ),
            ),
            if (upgrade) ...[
              const SizedBox(width: 12),
              GestureDetector(
                key: Key('upgrade-${item.id}'),
                behavior: HitTestBehavior.opaque,
                onTap: onUpgrade,
                child: Text(
                  '升级为行动',
                  style: theme.textTheme.small.copyWith(color: colors.primary),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 回收站行（08 p00）：标题 + 说明 + 「N 天后清除」chip（≤7 天红）
/// + 恢复；[cycleDays] 为空时读不到周期，chip 显示「已进回收站」。
class TrashRow extends StatelessWidget {
  final TaskItem item;
  final int? cycleDays;
  final bool compact;
  final bool confirming;
  final VoidCallback onOpen;
  final VoidCallback onRestore;

  const TrashRow({
    super.key,
    required this.item,
    required this.onOpen,
    required this.onRestore,
    this.cycleDays,
    this.compact = false,
    this.confirming = false,
  });

  String? get _clearLabel {
    if (confirming) return '即将清除';
    if (cycleDays == null) return null;
    final trashedAt = item.trashedAt;
    if (trashedAt == null) return null;
    final elapsed = appNow().millisecondsSinceEpoch - trashedAt;
    final remaining = cycleDays! - (elapsed / 86400000).floor();
    if (remaining <= 0) return '待清除';
    return '$remaining 天后清除';
  }

  /// ≤7 天或已到期 = 红（08 各页 2/5 天红、8/20/26 天灰）。
  bool _isUrgent(String label) {
    final days =
        int.tryParse(RegExp(r'^(\d+)').firstMatch(label)?.group(1) ?? '');
    return label == '待清除' || (days != null && days <= 7);
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final label = _clearLabel;
    final isUrgent = label != null && _isUrgent(label);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onOpen,
      child: Container(
        height: compact ? 52 : 60,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.small.copyWith(
                      color: colors.foreground,
                    ),
                  ),
                  if (item.note != null && item.note!.isNotEmpty)
                    Text(
                      item.note!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.custom['caption']!.copyWith(
                        color: colors.mutedForeground,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (label != null)
              Container(
                key: Key('trash-clear-${item.id}'),
                height: 22,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: confirming
                      ? colors.destructive
                      : (isUrgent ? colors.custom['dangerSoft'] : null),
                  borderRadius: const BorderRadius.all(
                    Radius.circular(AppTokens.radiusControl),
                  ),
                ),
                child: Text(
                  label,
                  style: theme.textTheme.custom['caption']!.copyWith(
                    color: confirming
                        ? colors.destructiveForeground
                        : (isUrgent
                              ? colors.custom['dangerText']
                              : colors.mutedForeground),
                  ),
                ),
              ),
            const SizedBox(width: 16),
            GestureDetector(
              key: Key('restore-${item.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: onRestore,
              child: Text(
                '恢复',
                style: theme.textTheme.small.copyWith(color: colors.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
