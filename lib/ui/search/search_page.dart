import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/enums.dart';
import '../../domain/tag_service.dart';
import '../shared/action_row.dart' show ActionRow;
import '../shared/controls.dart';
import '../shared/page_header.dart';
import '../shared/states.dart';
import '../shared/tag_picker.dart';
import '../shell/shell_scope.dart';
import '../tokens.dart';

/// 结果分组（10-搜索：行动 / 项目 / 收件 / 沉淀 / 归档；垃圾箱排除）。
enum _SearchGroup { inbox, action, project, sediments, archive }

/// 全局搜索页（10-搜索 3 页 / search.md）：标题 + 正文、大小写不敏感，
/// 含归档、不含垃圾箱；类型 chip + 标签筛选；结果行点击进详情、无直接操作。
/// 初始态给 最近搜索（local_meta.recentSearches）与热门标签。
class SearchPage extends StatefulWidget {
  final AppDatabase db;
  final void Function(String itemId) onOpenDetail;

  const SearchPage({super.key, required this.db, required this.onOpenDetail});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final TagService _tagSvc = TagService(widget.db);
  static const _recentKey = 'recentSearches';
  static const _recentLimit = 5;

  String _query = '';
  String _submitted = '';
  String? _typeFilter; // null = 全部；否则 _SearchGroup.name
  String? _tagFilterID;
  Set<String>? _resolvedTagIDs;
  List<String> _recent = [];

  @override
  void initState() {
    super.initState();
    widget.db.metaGet(_recentKey).then((v) {
      if (!mounted || v == null || v.isEmpty) return;
      setState(() => _recent = (jsonDecode(v) as List).cast<String>());
    });
  }

  Future<void> _remember(String q) async {
    final next = [
      q,
      ..._recent.where((r) => r != q),
    ].take(_recentLimit).toList();
    setState(() => _recent = next);
    await widget.db.metaSet(_recentKey, jsonEncode(next));
  }

  Future<void> _submit(String q) async {
    setState(() {
      _query = q;
      _submitted = q;
    });
    if (q.isNotEmpty) await _remember(q);
  }

  Future<void> _pickTag(String? id) async {
    if (id == null) {
      setState(() {
        _tagFilterID = null;
        _resolvedTagIDs = null;
      });
      return;
    }
    final resolved = await _tagSvc.filterTagIDs(id);
    if (!mounted) return;
    setState(() {
      _tagFilterID = id;
      _resolvedTagIDs = resolved;
    });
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
            title: '搜索',
            onBack: ShellScope.maybeOf(context)?.router.back,
            trailing: [
              TopBarButton(
                keyName: 'searchExit',
                label: '关闭',
                onTap: ShellScope.maybeOf(context)?.router.back,
              ),
            ],
          ),
          const SizedBox(height: AppTokens.space4),
          Expanded(child: _body(theme)),
          const SizedBox(height: AppTokens.pagePaddingHorizontal),
        ],
      ),
    );
  }

  Widget _body(ShadThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 10 p00/p01：结果视图与初始态共享同一输入框（p00 356,180 带当前关键词）
        SearchBox(
          keyName: 'globalSearch',
          placeholder: '搜索行动、项目、归档…',
          autofocus: true,
          onChanged: (v) => setState(() => _query = v),
          onSubmitted: () => _submit(_query.trim()),
        ),
        const SizedBox(height: AppTokens.space4),
        Expanded(
          child: _submitted.isEmpty
              ? _initialTail(theme)
              : FutureBuilder<List<TaskItem>>(
                  key: ValueKey(
                    '$_submitted|$_typeFilter|${_resolvedTagIDs?.join(',')}',
                  ),
                  future: widget.db.searchItems(
                    _submitted,
                    tagIDs: _resolvedTagIDs,
                  ),
                  builder: (context, snapshot) {
                    final items = snapshot.data;
                    if (items == null) {
                      return const Center(
                        child: SizedBox(
                          width: 260,
                          child: SkeletonList(key: Key('state-loading')),
                        ),
                      );
                    }
                    return _results(theme, items);
                  },
                ),
        ),
      ],
    );
  }

  /// 初始态余部（10 p01）：最近搜索 + 热门标签。
  Widget _initialTail(ShadThemeData theme) {
    final colors = theme.colorScheme;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_recent.isNotEmpty) ...[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '最近搜索',
                      style: theme.textTheme.custom['captionStrong']!.copyWith(
                        color: colors.mutedForeground,
                      ),
                    ),
                    const SizedBox(height: AppTokens.space2),
                    for (final r in _recent)
                      GestureDetector(
                        key: Key('recent-search-$r'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _submit(r),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            r,
                            style: theme.textTheme.small.copyWith(
                              color: colors.foreground,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 120),
              ],
              Expanded(
                child: StreamBuilder<List<Tag>>(
                  stream: widget.db.watchTags(),
                  builder: (context, snap) {
                    final tags = (snap.data ?? const <Tag>[])
                        .where((t) => !t.deleted && !t.isGroup)
                        .take(6)
                        .toList();
                    if (tags.isEmpty) return const SizedBox.shrink();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '热门标签',
                          style: theme.textTheme.custom['captionStrong']!
                              .copyWith(color: colors.mutedForeground),
                        ),
                        const SizedBox(height: AppTokens.space2),
                        Wrap(
                          spacing: AppTokens.space2,
                          runSpacing: AppTokens.space2,
                          children: [
                            for (final t in tags)
                              GestureDetector(
                                key: Key('hot-tag-${t.id}'),
                                behavior: HitTestBehavior.opaque,
                                onTap: () async {
                                  await _pickTag(t.id);
                                  if (_query.isNotEmpty) unawaited(_submit(_query));
                                },
                                child: Container(
                                  height: 24,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppTokens.space2,
                                  ),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: colors.custom['surfaceHigh'],
                                    border: Border.all(color: colors.input),
                                    borderRadius: const BorderRadius.all(
                                      Radius.circular(AppTokens.radiusControl),
                                    ),
                                  ),
                                  child: Text(
                                    '#${t.name}',
                                    style: theme.textTheme.custom['caption']!
                                        .copyWith(
                                          color: colors.mutedForeground,
                                        ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 结果区（10 p00）：类型 chip 行 + 标签筛选行 + 分组结果。
  Widget _results(ShadThemeData theme, List<TaskItem> items) {
    final colors = theme.colorScheme;
    final groups = _grouped(items);
    final Map<_SearchGroup, List<TaskItem>> filtered;
    if (_typeFilter == null) {
      filtered = groups;
    } else {
      filtered = {
        for (final e in groups.entries)
          if (e.key.name == _typeFilter) e.key: e.value,
      };
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Text(
                '类型',
                style: theme.textTheme.custom['caption']!.copyWith(
                  color: colors.mutedForeground,
                ),
              ),
              const SizedBox(width: AppTokens.space2),
              _typeChip(theme, null, '全部'),
              for (final g in _SearchGroup.values) _typeChip(theme, g, g.label),
              const SizedBox(width: AppTokens.space4),
              // 标签筛选（search.md filters）：组展开同行动页（TagFilterRow）。
              TagFilterRow(
                db: widget.db,
                keyPrefix: 'searchTagFilter',
                selectedTagID: _tagFilterID,
                onPick: _pickTag,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppTokens.space3),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        key: const Key('state-title'),
                        '没有找到「$_submitted」的相关内容',
                        style: theme.textTheme.p.copyWith(
                          color: colors.foreground,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        key: const Key('state-description'),
                        '搜索范围：行动 / 项目 / 收件 / 沉淀 / 归档（不含垃圾箱）',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.custom['caption']!.copyWith(
                          color: colors.mutedForeground,
                        ),
                      ),
                    ],
                  ),
                )
              : _resultsList(theme, filtered),
        ),
      ],
    );
  }

  /// 分组结果列表（10 p00）：条目收集为构造闭包，由 ListView.builder 按需
  /// 构建（build 纪律：结果可无限增长）；顺序为每组先组头后行。
  Widget _resultsList(
    ShadThemeData theme,
    Map<_SearchGroup, List<TaskItem>> filtered,
  ) {
    final entries = <Widget Function()>[];
    for (final entry in filtered.entries) {
      entries.add(() => _groupHeader(theme, entry.value, entry.key));
      for (final item in entry.value) {
        entries.add(
          () => _ResultRow(
            item: item,
            meta: _metaLine(theme, item),
            onOpen: () => widget.onOpenDetail(item.id),
          ),
        );
      }
    }
    if (filtered.isEmpty) {
      entries.add(
        () => Center(child: Text('该类型下没有命中', style: theme.textTheme.muted)),
      );
    }
    return ListView.builder(
      key: const Key('searchResults'),
      itemCount: entries.length,
      itemBuilder: (context, index) => entries[index](),
    );
  }

  Map<_SearchGroup, List<TaskItem>> _grouped(List<TaskItem> items) {
    final groups = <_SearchGroup, List<TaskItem>>{};
    for (final item in items) {
      final group = switch (item) {
        TaskItem(status: Status.archived) => _SearchGroup.archive,
        TaskItem(kind: Kind.inbox) => _SearchGroup.inbox,
        TaskItem(kind: Kind.action) => _SearchGroup.action,
        TaskItem(kind: Kind.project) => _SearchGroup.project,
        _ => _SearchGroup.sediments,
      };
      groups.putIfAbsent(group, () => []).add(item);
    }
    return groups;
  }

  Widget _typeChip(ShadThemeData theme, _SearchGroup? value, String label) {
    final colors = theme.colorScheme;
    final selected = value?.name == _typeFilter;
    return GestureDetector(
      key: Key('search-type-${value?.name ?? 'all'}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _typeFilter = value?.name),
      child: Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.space2),
        alignment: Alignment.center,
        child: Text(
          label,
          style: theme.textTheme.custom['caption']!.copyWith(
            color: selected ? colors.primary : colors.mutedForeground,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _groupHeader(
    ShadThemeData theme,
    List<TaskItem> items,
    _SearchGroup group,
  ) {
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Row(
        children: [
          Text(
            group.label,
            style: theme.textTheme.custom['captionStrong']!.copyWith(
              color: switch (group) {
                _SearchGroup.action => colors.primary,
                _SearchGroup.project => colors.custom['success'],
                _SearchGroup.archive => colors.mutedForeground,
                _SearchGroup.inbox ||
                _SearchGroup.sediments => colors.mutedForeground,
              },
            ),
          ),
          const Spacer(),
          Text(
            '${items.length}',
            style: theme.textTheme.custom['caption']!.copyWith(
              color: colors.custom['textFaint'],
            ),
          ),
        ],
      ),
    );
  }

  /// 行元信息（10 p00 340,333）：行动 = 日程时间 · 标签；项目 = N/M 已完成 · 预计；
  /// 归档 = 完成了 MM-dd · 可原路恢复；收件 / 沉淀 = 说明。
  String _metaLine(ShadThemeData theme, TaskItem item) {
    final parts = <String>[];
    switch (item) {
      case TaskItem(kind: Kind.action, status: Status.active)
          when item.scheduledAt != null:
        parts.add(ActionRow.timeLabel(item.scheduledAt!));
      case TaskItem(status: Status.archived):
        final d = DateTime.fromMillisecondsSinceEpoch(item.updatedAt);
        parts.add('完成了 ${d.month}-${d.day.toString().padLeft(2, '0')}');
        parts.add('可原路恢复');
      case TaskItem(kind: Kind.project):
      case TaskItem(kind: Kind.inbox):
      case TaskItem(kind: Kind.someday):
      case TaskItem(kind: Kind.reference):
      case TaskItem(kind: Kind.waiting):
      case TaskItem():
    }
    if (item.note != null &&
        item.note!.isNotEmpty &&
        item.status != Status.archived &&
        item.kind != Kind.action) {
      parts.add(item.note!);
    }
    return parts.join(' · ');
  }
}

extension on _SearchGroup {
  String get label => switch (this) {
    _SearchGroup.inbox => '收件',
    _SearchGroup.action => '行动',
    _SearchGroup.project => '项目',
    _SearchGroup.sediments => '沉淀',
    _SearchGroup.archive => '归档',
  };
}

/// 结果行（10 p00 340,313）：标题 13.5 + 元信息 12 muted；点击进详情，
/// 结果上无直接操作（search.md open-detail）。
class _ResultRow extends StatelessWidget {
  final TaskItem item;
  final String meta;
  final VoidCallback onOpen;

  const _ResultRow({
    required this.item,
    required this.meta,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return GestureDetector(
      key: Key('search-result-${item.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppTokens.space3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.small.copyWith(color: colors.foreground),
            ),
            if (meta.isNotEmpty)
              Text(
                meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.custom['caption']!.copyWith(
                  color: colors.mutedForeground,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
