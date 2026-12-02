import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/transition.dart';
import '../shared/controls.dart';
import '../shared/format.dart';
import '../shared/page_header.dart';
import '../shared/search_field.dart';
import '../shared/states.dart';
import '../shell/app_router.dart';
import '../shell/shell_scope.dart';
import '../tokens.dart';

/// 沉淀盒分区。
enum _Box { someday, reference, archive, trash }

/// 沉淀视图（boxes.md view-toggle，持久化 local_meta.boxesView）。
enum _BoxesView { card, list }

/// 沉淀页（05-沉淀 / boxes.md）：头部分段控件 卡片/列表，四张分区卡
/// （未来可能会 / 参考资料 / 归档 / 回收站，大数字计数），下方选中盒详情
/// （条目行 + 回炉 / 升级为行动 / 恢复），底部 回顾 与 统计 入口条。
/// 回收站还有独立整页（route trash，08-回收站）。同步失败页无同步通道不落。
class BoxesPage extends StatefulWidget {
  final AppDatabase db;
  final void Function(String itemId) onOpenDetail;

  const BoxesPage({super.key, required this.db, required this.onOpenDetail});

  @override
  State<BoxesPage> createState() => _BoxesPageState();
}

class _BoxesPageState extends State<BoxesPage> {
  late final TransitionService _ts = TransitionService(widget.db);
  _Box _selected = _Box.someday; // 05 p00 默认选中未来可能会
  _BoxesView _view = _BoxesView.card;
  String _query = '';
  bool _showStats = false; // 判据 7：统计入口点击有响应（占位）

  /// 清理周期（settings.md trash-cleanup-cycle）：回收站行「N 天后清除」chip。
  int? _trashCycleDays;

  static const _viewMetaKey = 'boxesView';

  @override
  void initState() {
    super.initState();
    // 判据 3：视图切换跨会话保留。
    widget.db.metaGet(_viewMetaKey).then((v) {
      if (mounted && v == 'list') {
        setState(() => _view = _BoxesView.list);
      }
    });
    widget.db.metaGet('trashCycleDays').then((v) {
      final parsed = int.tryParse(v ?? '');
      if (mounted && parsed != null && parsed > 0) {
        setState(() => _trashCycleDays = parsed);
      }
    });
  }

  Future<void> _setView(_BoxesView view) async {
    setState(() => _view = view);
    await widget.db.metaSet(_viewMetaKey, view == _BoxesView.list ? 'list' : 'card');
  }

  void _select(_Box box) => setState(() {
    _selected = box;
    _showStats = false;
  });

  Future<void> _upgradeToAction(TaskItem item) async {
    await _ts.toInbox(item.id);
    await _ts.classify(item.id, const ToAction());
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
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
            title: '沉淀',
            trailing: [
              SearchBox(
                keyName: 'boxesSearch',
                placeholder: '搜索沉淀…',
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(width: AppTokens.space3),
              SegmentedControl<String>(
                keyPrefix: 'boxesView',
                segments: const [
                  ('card', '卡片'),
                  ('list', '列表'),
                ],
                value: _view == _BoxesView.card ? 'card' : 'list',
                onChanged: (v) => _setView(
                  v == 'list' ? _BoxesView.list : _BoxesView.card,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.space3),
          _summaryRow(theme),
          const SizedBox(height: AppTokens.space3),
          Expanded(
            child: _view == _BoxesView.card
                ? _detail(theme)
                : _listTable(theme),
          ),
          const SizedBox(height: AppTokens.space3),
          if (_showStats) ...[
            _statsPlaceholder(theme),
            const SizedBox(height: AppTokens.space3),
          ],
          _reviewStrip(theme),
          const SizedBox(height: AppTokens.pagePaddingHorizontal),
        ],
      ),
    );
  }

  /// 分区卡（05 各页 340..1424,184/248 162.5x56）：标签左、大数字右；
  /// 选中 = accentSoft 底 + accentBorder 描边（05 p02 回收站选中）。
  Widget _summaryRow(ShadThemeData theme) {
    return Row(
      children: [
        for (final (i, box) in _Box.values.indexed) ...[
          if (i > 0) const SizedBox(width: AppTokens.space4),
          Expanded(child: _summaryCard(theme, box)),
        ],
      ],
    );
  }

  Widget _summaryCard(ShadThemeData theme, _Box box) {
    final colors = theme.colorScheme;
    final selected = _selected == box;
    final (label, accentColor) = switch (box) {
      _Box.someday => ('未来可能会', colors.custom['someday']),
      _Box.reference => ('参考资料', colors.custom['reference']),
      _Box.archive => ('归档', colors.mutedForeground),
      _Box.trash => ('回收站', colors.destructive),
    };
    return GestureDetector(
      key: Key(switch (box) {
        _Box.someday => 'boxSomeday',
        _Box.reference => 'boxReference',
        _Box.archive => 'boxArchive',
        _Box.trash => 'boxTrash',
      }),
      behavior: HitTestBehavior.opaque,
      onTap: () => _select(box),
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: selected ? colors.accent : colors.background,
          border: Border.all(
            color: selected
                ? colors.custom['accentBorder']!
                : colors.border,
          ),
          borderRadius: const BorderRadius.all(
            Radius.circular(AppTokens.radiusContainer),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.small.copyWith(
                  color: box == _Box.trash && !selected
                      ? colors.custom['dangerText']
                      : colors.foreground,
                ),
              ),
            ),
            const SizedBox(width: 8),
            StreamBuilder<List<TaskItem>>(
              stream: switch (box) {
                _Box.someday => widget.db.watchSomeday(),
                _Box.reference => widget.db.watchReference(),
                _Box.archive => widget.db.watchArchived(),
                _Box.trash => widget.db.watchTrashed(),
              },
              builder: (context, snap) {
                return Text(
                  '${(snap.data ?? const <TaskItem>[]).length}',
                  key: Key('box-count-${box.name}'),
                  style: theme.textTheme.h3.copyWith(
                    fontSize: 18,
                    color: accentColor,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  /// 卡片视图：选中盒的条目详情（05 p00「未来可能会 · 详情」）。
  Widget _detail(ShadThemeData theme) {
    return Container(
      key: const Key('boxes-detail'),
      decoration: _cardDecoration(theme),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      child: switch (_selected) {
        _Box.someday => _boxItemList(
          theme,
          stream: widget.db.watchSomeday(),
          listKey: 'somedayList',
          header: '未来可能会 · 详情',
          empty: '未来可能会是空的',
          upgrade: true,
        ),
        _Box.reference => _boxItemList(
          theme,
          stream: widget.db.watchReference(),
          listKey: 'referenceList',
          header: '参考资料 · 详情',
          empty: '参考资料是空的',
        ),
        _Box.archive => _archiveList(theme),
        _Box.trash => _trashInline(theme),
      },
    );
  }

  Widget _boxItemList(
    ShadThemeData theme, {
    required Stream<List<TaskItem>> stream,
    required String listKey,
    required String header,
    required String empty,
    bool upgrade = false,
  }) {
    return StreamBuilder<List<TaskItem>>(
      stream: stream,
      builder: (context, snap) {
        final items = snap.data ?? const <TaskItem>[];
        final filtered = items.where((i) => matchesQuery(i, _query)).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(header, style: theme.textTheme.p.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: EmptyState(
                        icon: LucideIcons.inbox,
                        title: empty,
                        description: _query.isEmpty ? null : '换个关键词试试',
                      ),
                    )
                  : StreamBuilder<Map<String, List<Tag>>>(
                      stream: widget.db.watchTagsByItem(),
                      builder: (context, tagsSnap) {
                        final tagsByItem =
                            tagsSnap.data ?? const <String, List<Tag>>{};
                        return ListView.separated(
                          key: Key(listKey),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 4),
                          itemBuilder: (context, index) {
                            final item = filtered[index];
                            return _BoxItemRow(
                              item: item,
                              tags: tagsByItem[item.id] ?? const <Tag>[],
                              upgrade: upgrade,
                              onOpen: () => widget.onOpenDetail(item.id),
                              onRecycle: () => _ts.toInbox(item.id),
                              onUpgrade: () => _upgradeToAction(item),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  /// 归档详情（沿旧实现：月分组 + 归档检索 + 恢复；PR9 换独立归档页时迁移）。
  Widget _archiveList(ShadThemeData theme) {
    return StreamBuilder<List<TaskItem>>(
      stream: widget.db.watchArchived(),
      builder: (context, snapshot) {
        final all = snapshot.data ?? const <TaskItem>[];
        final items = all.where((i) => matchesQuery(i, _query)).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  '归档 · 详情',
                  style: theme.textTheme.p.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 16),
                // 归档检索沿用旧 SearchField（search.md 判据 5：归档页暂不换 SearchBox）。
                SizedBox(
                  width: 220,
                  child: SearchField(
                    key: const Key('archiveSearch'),
                    placeholder: '搜索归档',
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                const Spacer(),
                Text(
                  '${all.length} 条',
                  style: theme.textTheme.custom['caption']!.copyWith(
                    color: theme.colorScheme.mutedForeground,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: EmptyState(
                        icon: LucideIcons.archive,
                        title: '归档是空的',
                        description: _query.isEmpty ? null : '换个关键词试试',
                      ),
                    )
                  : Builder(
                      builder: (context) {
                        final groups = <String, List<TaskItem>>{};
                        for (final item in items) {
                          groups
                              .putIfAbsent(monthLabel(item.updatedAt), () => [])
                              .add(item);
                        }
                        return ListView(
                          key: const Key('archiveList'),
                          children: [
                            for (final entry in groups.entries) ...[
                              Padding(
                                padding: const EdgeInsets.only(top: 4, bottom: 4),
                                child: Text(
                                  entry.key,
                                  style: theme.textTheme.custom['captionStrong']!
                                      .copyWith(
                                        color:
                                            theme.colorScheme.mutedForeground,
                                      ),
                                ),
                              ),
                              for (final item in entry.value)
                                _ArchiveRow(
                                  item: item,
                                  onOpen: () => widget.onOpenDetail(item.id),
                                  onRestore: () => _ts.restore(item.id),
                                ),
                            ],
                          ],
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  /// 回收站内联详情（05 p02）：标题 + 说明 + 「N 天后清除」chip + 恢复；
  /// 头部「打开回收站」进独立回收站页（route trash，08-回收站）。
  Widget _trashInline(ShadThemeData theme) {
    final colors = theme.colorScheme;
    return StreamBuilder<List<TaskItem>>(
      stream: widget.db.watchTrashed(),
      builder: (context, snap) {
        final items = snap.data ?? const <TaskItem>[];
        final filtered = items.where((i) => matchesQuery(i, _query)).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  '回收站 · 详情',
                  style: theme.textTheme.p.copyWith(fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                TopBarButton(
                  keyName: 'openTrashPage',
                  label: '打开回收站',
                  style: TopBarButtonStyle.outline,
                  onTap: () {
                    final scope = ShellScope.maybeOf(context);
                    if (scope != null) scope.router.push(AppRoute.trash);
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(
                      child: EmptyState(
                        icon: LucideIcons.trash,
                        title: '回收站是空的',
                        description: '删除路径仅两条：判断选「垃圾箱」/ 编辑详情删除',
                      ),
                    )
                  : ListView.separated(
                      key: const Key('trashList'),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 4),
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        return TrashRow(
                          item: item,
                          cycleDays: _trashCycleDays,
                          compact: true,
                          onOpen: () => widget.onOpenDetail(item.id),
                          onRestore: () => _ts.toInbox(item.id),
                        );
                      },
                    ),
            ),
            if (filtered.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '物理清除受同步门控：到达清理周期后，仍需所有配对设备已接收该记录变更才会真正删除',
                  style: theme.textTheme.custom['caption']!.copyWith(
                    color: colors.custom['textFaint'],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  /// 列表视图（05-列表视图）：分区 | 条数 | 最近条目 | 入口。
  Widget _listTable(ShadThemeData theme) {
    final colors = theme.colorScheme;
    final caption = theme.textTheme.custom['caption']!;
    return Container(
      key: const Key('boxes-table'),
      decoration: _cardDecoration(theme),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final h in ['分区', '条数', '最近条目'])
                Expanded(
                  child: Text(
                    h,
                    style: caption.copyWith(color: colors.mutedForeground),
                  ),
                ),
              SizedBox(
                width: 96,
                child: Text(
                  '入口',
                  textAlign: TextAlign.right,
                  style: caption.copyWith(color: colors.mutedForeground),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final box in _Box.values)
            _tableRow(theme, box),
        ],
      ),
    );
  }

  Widget _tableRow(ShadThemeData theme, _Box box) {
    final colors = theme.colorScheme;
    return StreamBuilder<List<TaskItem>>(
      stream: switch (box) {
        _Box.someday => widget.db.watchSomeday(),
        _Box.reference => widget.db.watchReference(),
        _Box.archive => widget.db.watchArchived(),
        _Box.trash => widget.db.watchTrashed(),
      },
      builder: (context, snap) {
        final items = snap.data ?? const <TaskItem>[];
        final latest = items.isEmpty ? null : items.first;
        final label = switch (box) {
          _Box.someday => '未来可能会',
          _Box.reference => '参考资料',
          _Box.archive => '归档',
          _Box.trash => '回收站',
        };
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.small.copyWith(
                    color: box == _Box.trash
                        ? colors.custom['dangerText']
                        : colors.foreground,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  '${items.length} 条',
                  style: theme.textTheme.custom['caption']!.copyWith(
                    color: colors.mutedForeground,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  latest == null ? '—' : latest.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.custom['caption']!.copyWith(
                    color: colors.custom['textFaint'],
                  ),
                ),
              ),
              SizedBox(
                width: 96,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TopBarButton(
                    keyName: 'open-box-${box.name}',
                    label: '查看',
                    onTap: () {
                      _select(box);
                      _setView(_BoxesView.card);
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _statsPlaceholder(ShadThemeData theme) {
    return Container(
      key: const Key('boxes-stats'),
      decoration: _cardDecoration(theme),
      padding: const EdgeInsets.all(16),
      child: Text(
        '统计入口为占位（boxes.md stats-entry），后续版本承载内容。',
        style: theme.textTheme.custom['caption']!.copyWith(
          color: theme.colorScheme.mutedForeground,
        ),
      ),
    );
  }

  /// 底部入口条（05 p00 372,840）：回顾 · 周期 + 开始回顾；统计入口按
  /// boxes.md 判据 7 保留（页稿未画）。
  Widget _reviewStrip(ShadThemeData theme) {
    final colors = theme.colorScheme;
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: colors.custom['surfaceLow'],
              border: Border.all(color: colors.border),
              borderRadius: const BorderRadius.all(
                Radius.circular(AppTokens.radiusContainer),
              ),
            ),
            child: Row(
              children: [
                Text('回顾 · 每周五 09:00', style: theme.textTheme.small),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '定期翻阅各盒子',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.custom['caption']!.copyWith(
                      color: colors.custom['textFaint'],
                    ),
                  ),
                ),
                GestureDetector(
                  key: const Key('startReview'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () =>
                      ShellScope.maybeOf(context)?.router.push(AppRoute.review),
                  child: Text(
                    '开始回顾',
                    style: theme.textTheme.small.copyWith(color: colors.primary),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: AppTokens.space4),
        Expanded(
          child: GestureDetector(
            key: const Key('boxStats'),
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _showStats = !_showStats),
            child: Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: colors.custom['surfaceLow'],
                border: Border.all(color: colors.border),
                borderRadius: const BorderRadius.all(
                  Radius.circular(AppTokens.radiusContainer),
                ),
              ),
              child: Row(
                children: [
                  Text('统计', style: theme.textTheme.small),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '整理中的数字（占位）',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.custom['caption']!.copyWith(
                        color: colors.custom['textFaint'],
                      ),
                    ),
                  ),
                  Icon(
                    LucideIcons.chartNoAxesColumn,
                    size: 14,
                    color: colors.mutedForeground,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  BoxDecoration _cardDecoration(ShadThemeData theme) {
    final colors = theme.colorScheme;
    return BoxDecoration(
      color: colors.background,
      border: Border.all(color: colors.border),
      borderRadius: const BorderRadius.all(
        Radius.circular(AppTokens.radiusOverlay),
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

/// 归档行（沿旧 ItemTile 语义：点击开详情 + 恢复）。
class _ArchiveRow extends StatelessWidget {
  final TaskItem item;
  final VoidCallback onOpen;
  final VoidCallback onRestore;

  const _ArchiveRow({
    required this.item,
    required this.onOpen,
    required this.onRestore,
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

/// 回收站行（05 p02 / 08 p00）：标题 + 说明 + 「N 天后清除」chip（≤7 天红）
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
    final elapsed = DateTime.now().millisecondsSinceEpoch - trashedAt;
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
