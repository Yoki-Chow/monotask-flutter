import 'dart:async';

import 'package:flutter/material.dart' show Tooltip;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

import '../../db/app_database.dart';
import '../../domain/app_clock.dart';
import '../../domain/enums.dart';
import '../../domain/transition.dart';
import '../../platform/app_log.dart';
import '../shared/controls.dart';
import '../shared/format.dart';
import '../shared/page_header.dart';
import '../shared/search_field.dart';
import '../shared/states.dart';
import '../tokens.dart';

/// 本页已处理的失败（issue #98）：只接可预期的两类——SqliteException（库锁、IO、约束）
/// 与 StateError（TransitionService 的契约错误、库已关闭）。其余类型不接，上抛给全局
/// 钩子（#124）记 SEVERE。两处都把条目列进「未能恢复」的结果提示，记 WARNING。
final _log = Logger('ui.archive');

/// 归档排序（archive.md sort，持久化 local_meta.archiveSort，判据 3）。
enum ArchiveSort { timeDesc, timeAsc, nameDesc, nameAsc }

/// 归档页（11-归档 3 页 / archive.md）：月度时间线 + 检索（SearchBox）+
/// 排序（名称 / 时间 × 正倒序，持久化）+ 多选批量原路恢复 + 归档统计。
/// 懒加载：每屏 50 条，滚近底部增量加载（archive.md 判据 5）。
class ArchivePage extends StatefulWidget {
  final AppDatabase db;
  final VoidCallback onExit;

  /// 点归档条目行打开右栏详情面板（UI-SHELL-6：归档行可开详情）。
  final void Function(String itemId)? onOpenDetail;

  const ArchivePage({
    super.key,
    required this.db,
    required this.onExit,
    this.onOpenDetail,
  });

  @override
  State<ArchivePage> createState() => _ArchivePageState();
}

class _ArchivePageState extends State<ArchivePage> {
  late final TransitionService _ts = TransitionService(widget.db);
  static const _sortMetaKey = 'archiveSort';
  static const _pageSize = 50;

  final _scroll = ScrollController();
  String _query = '';
  ArchiveSort _sort = ArchiveSort.timeDesc;
  bool _sortLoaded = false;
  final _selected = <String>{};
  int _visibleCount = _pageSize;
  String? _toastTitle;
  String? _toastDesc;
  Timer? _toastTimer;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    widget.db.metaGet(_sortMetaKey).then((v) {
      if (!mounted) return;
      ArchiveSort? sort;
      for (final s in ArchiveSort.values) {
        if (s.name == v) sort = s;
      }
      setState(() {
        if (sort != null) _sort = sort;
        _sortLoaded = true;
      });
    });
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _toastTimer?.cancel();
    super.dispose();
  }

  /// 懒加载：滚到 90% 触发增量（archive.md 判据 5）。
  void _onScroll() {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    if (pos.pixels >= pos.maxScrollExtent * 0.9 &&
        _visibleCount < _allItems.length) {
      setState(() => _visibleCount += _pageSize);
    }
  }

  void _cycleSort() {
    final order = ArchiveSort.values;
    final next = order[(order.indexOf(_sort) + 1) % order.length];
    setState(() => _sort = next);
    widget.db.metaSet(_sortMetaKey, next.name);
  }

  String get _sortLabel => switch (_sort) {
        ArchiveSort.timeDesc => '时间 倒序',
        ArchiveSort.timeAsc => '时间 正序',
        ArchiveSort.nameDesc => '名称 倒序',
        ArchiveSort.nameAsc => '名称 正序',
      };

  /// 全量归档（快照缓存供懒加载判断）。
  List<TaskItem> _allItems = const <TaskItem>[];

  /// 原路恢复。循环旧实例按序列规则恢复（AC-ARC-7）：序列末端成功，更早
  /// 实例被拒 → 跳过并在结果提示里点名（UX-ARC-7 / UI-ARC-8）。
  /// 批量先按选中时点的状态统一判定可恢复性再逐条执行：若恢复完末端再判
  /// 更早实例，末端回活跃会让更早实例「变成」序列末端，整链被逐环回卷，
  /// 与判据「1 被跳过且结果里点名」不符（2026-12-07 实机复现过该回卷）。
  Future<void> _restore(List<TaskItem> items) async {
    final skipped = <String>[];
    final restoreables = <TaskItem>[];
    for (final item in items) {
      try {
        if (await _ts.recurringRestoreBlocked(item.id)) {
          skipped.add(item.title);
          continue;
        }
      } on SqliteException catch (e, s) {
        skipped.add(item.title);
        _log.warning('判断条目能否恢复时读库失败，按不可恢复跳过：${item.title}', e, s);
        continue;
      } on StateError catch (e, s) {
        skipped.add(item.title);
        _log.warning('判断条目能否恢复时读库失败，按不可恢复跳过：${item.title}', e, s);
        continue;
      }
      restoreables.add(item);
    }
    var restored = 0;
    for (final item in restoreables) {
      try {
        await _ts.restore(item.id);
        restored++;
      } on SqliteException catch (e, s) {
        skipped.add(item.title);
        _log.warning('恢复条目失败，已在结果里点名：${item.title}', e, s);
      } on StateError catch (e, s) {
        skipped.add(item.title);
        _log.warning('恢复条目失败，已在结果里点名：${item.title}', e, s);
      }
    }
    if (!mounted) return;
    setState(() {
      _selected.clear();
      if (skipped.isEmpty && items.length == 1) {
        final item = items.first;
        _toastTitle = '已恢复到「${_kindLabel(item.kind)}」';
        _toastDesc = '${item.title} · 原路恢复';
      } else if (skipped.isEmpty) {
        _toastTitle = '已恢复 ${items.length} 条';
        _toastDesc = '批量原路恢复';
      } else {
        _toastTitle = '已恢复 $restored 条，${skipped.length} 条未能恢复';
        _toastDesc = '不可恢复：${skipped.join('、')}';
      }
    });
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _toastTitle = null);
    });
  }

  /// 循环旧实例且不是序列末端（spawnedFromID 指向它的 active 后继不是恰一条）
  /// → 恢复被序列规则拒绝，恢复控件置灰禁用（UI-ARC-4）。
  bool _restoreBlocked(TaskItem item, Map<String, int> successorCounts) =>
      item.recurrenceDays != null && (successorCounts[item.id] ?? 0) != 1;

  String _kindLabel(Kind kind) => switch (kind) {
        Kind.action => '行动',
        Kind.project => '项目',
        Kind.someday => '未来可能会',
        Kind.waiting => '等待',
        Kind.reference => '参考资料',
        Kind.inbox => '收件',
      };

  Color? _kindColor(ShadColorScheme colors, Kind kind) => switch (kind) {
        Kind.action => colors.primary,
        Kind.project => colors.custom['reference'],
        _ => colors.mutedForeground,
      };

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
            title: '归档',
            onBack: widget.onExit,
            trailing: [
              SearchBox(
                keyName: 'archiveSearch',
                placeholder: '归档内检索…',
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(width: AppTokens.space3),
              if (_sortLoaded)
                TopBarButton(
                  keyName: 'archiveSort',
                  label: _sortLabel,
                  style: TopBarButtonStyle.soft,
                  onTap: _cycleSort,
                ),
              const SizedBox(width: AppTokens.space3),
              TopBarButton(
                keyName: 'bulkRestore',
                label: '批量恢复${_selected.isEmpty ? '' : ' ${_selected.length}'}',
                style: TopBarButtonStyle.primary,
                onTap: _selected.isEmpty
                    ? null
                    : () => _restore(
                          _allItems
                              .where((i) => _selected.contains(i.id))
                              .toList(),
                        ),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.space3),
          Expanded(
            child: StreamBuilder<List<TaskItem>>(
              stream: widget.db.watchArchived(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return _stateCard(
                    theme,
                    ErrorState(
                      key: const Key('state-error'),
                      title: '数据加载失败',
                      description: '数据库可能被占用或文件损坏 · 数据不会丢失，可放心重试',
                    ),
                  );
                }
                final all = snapshot.data;
                if (all == null) {
                  return _stateCard(
                    theme,
                    const SingleChildScrollView(
                      child: SkeletonList(key: Key('state-loading')),
                    ),
                  );
                }
                _allItems = all
                    .where((i) => matchesQuery(i, _query))
                    .toList()
                  ..sort(_comparator);
                final visible = _allItems.take(_visibleCount).toList();
                return Stack(
                  children: [
                    StreamBuilder<Map<String, int>>(
                      stream: widget.db.watchActiveSuccessorCounts(),
                      builder: (context, counts) {
                        final successorCounts =
                            counts.data ?? const <String, int>{};
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: _listCard(theme, visible, successorCounts),
                            ),
                            const SizedBox(width: AppTokens.space4),
                            _statsCard(theme, all),
                          ],
                        );
                      },
                    ),
                    if (_toastTitle != null)
                      Positioned(
                        right: 0,
                        bottom: AppTokens.space4,
                        child: AppToast(
                          keyName: 'archiveRestoreToast',
                          title: _toastTitle!,
                          description: _toastDesc,
                          danger: false,
                          onClose: () =>
                              setState(() => _toastTitle = null),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: AppTokens.pagePaddingHorizontal),
        ],
      ),
    );
  }

  int _comparator(TaskItem a, TaskItem b) => switch (_sort) {
        ArchiveSort.timeDesc => b.updatedAt.compareTo(a.updatedAt),
        ArchiveSort.timeAsc => a.updatedAt.compareTo(b.updatedAt),
        ArchiveSort.nameDesc => b.title.compareTo(a.title),
        ArchiveSort.nameAsc => a.title.compareTo(b.title),
      };

  Widget _listCard(
    ShadThemeData theme,
    List<TaskItem> visible,
    Map<String, int> successorCounts,
  ) {
    final colors = theme.colorScheme;
    return Container(
      key: const Key('archiveCard'),
      decoration: _cardDecoration(theme),
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
      child: visible.isEmpty
          ? Center(
              child: EmptyState(
                icon: LucideIcons.archive,
                title: _query.isEmpty ? '还没有归档条目' : '没有匹配的归档条目',
                description: _query.isEmpty
                    ? '完成即自动归档模式下，完成的行动 / 项目会出现在这里'
                    : '换个关键词试试',
              ),
            )
          : NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n is ScrollUpdateNotification) _onScroll();
                return false;
              },
              child: SingleChildScrollView(
                controller: _scroll,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_query.isEmpty)
                      for (final entry in _groupMonths(visible).entries) ...[
                        _groupHeader(theme, entry.key, entry.value.length),
                        for (final item in entry.value)
                          _ArchiveRow(
                            item: item,
                            selected: _selected.contains(item.id),
                            kindColor: _kindColor(colors, item.kind),
                            kindLabel: _kindLabel(item.kind),
                            restoreBlocked: _restoreBlocked(
                              item,
                              successorCounts,
                            ),
                            onToggle: () => setState(() {
                              _selected.contains(item.id)
                                  ? _selected.remove(item.id)
                                  : _selected.add(item.id);
                            }),
                            onRestore: () => _restore([item]),
                            onOpenDetail: widget.onOpenDetail,
                          ),
                      ]
                    else ...[
                      for (final entry in _groupKinds(visible).entries) ...[
                        _groupHeader(theme, entry.key, entry.value.length),
                        for (final item in entry.value)
                          _ArchiveRow(
                            item: item,
                            selected: _selected.contains(item.id),
                            kindColor: _kindColor(colors, item.kind),
                            kindLabel: _kindLabel(item.kind),
                            restoreBlocked: _restoreBlocked(
                              item,
                              successorCounts,
                            ),
                            onToggle: () => setState(() {
                              _selected.contains(item.id)
                                  ? _selected.remove(item.id)
                                  : _selected.add(item.id);
                            }),
                            onRestore: () => _restore([item]),
                            onOpenDetail: widget.onOpenDetail,
                          ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
    );
  }

  /// 月度时间线（archive.md monthly-timeline：分组头 = 年 + 月，倒序）。
  Map<String, List<TaskItem>> _groupMonths(List<TaskItem> items) {
    final groups = <String, List<TaskItem>>{};
    for (final item in items) {
      groups.putIfAbsent(monthLabel(item.updatedAt), () => []).add(item);
    }
    return groups;
  }

  /// 检索结果按事务类型分组（archive.md 判据 2）。
  Map<String, List<TaskItem>> _groupKinds(List<TaskItem> items) {
    final groups = <String, List<TaskItem>>{};
    for (final item in items) {
      groups.putIfAbsent(_kindLabel(item.kind), () => []).add(item);
    }
    return groups;
  }

  Widget _groupHeader(ShadThemeData theme, String label, int count) {
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Row(
        children: [
          Text(
            label,
            style: theme.textTheme.custom['captionStrong']!.copyWith(
              color: colors.mutedForeground,
            ),
          ),
          const Spacer(),
          Text(
            '$count',
            style: theme.textTheme.custom['caption']!.copyWith(
              color: colors.custom['textFaint'],
            ),
          ),
        ],
      ),
    );
  }

  /// 归档统计（11 p00 1232,208）：本月 / 上月 / 全部。
  Widget _statsCard(ShadThemeData theme, List<TaskItem> all) {
    final colors = theme.colorScheme;
    final now = appNow();
    int inMonth(int monthsAgo) {
      final start = DateTime(now.year, now.month - monthsAgo);
      final end = DateTime(now.year, now.month - monthsAgo + 1);
      return all
          .where(
            (i) =>
                i.updatedAt >= start.millisecondsSinceEpoch &&
                i.updatedAt < end.millisecondsSinceEpoch,
          )
          .length;
    }

    return Container(
      key: const Key('archive-stats'),
      width: 240,
      decoration: _cardDecoration(theme),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '归档统计',
            style: theme.textTheme.small.copyWith(
              color: colors.mutedForeground,
            ),
          ),
          const SizedBox(height: AppTokens.space3),
          _statRow(theme, '本月', inMonth(0), colors.foreground),
          _statRow(theme, '上月', inMonth(1), colors.foreground),
          _statRow(theme, '全部', all.length, colors.primary),
        ],
      ),
    );
  }

  Widget _statRow(ShadThemeData theme, String label, int count, Color color) {
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.space3),
      child: Row(
        children: [
          Text(
            label,
            style: theme.textTheme.custom['caption']!.copyWith(
              color: colors.mutedForeground,
            ),
          ),
          const Spacer(),
          Text(
            '$count',
            style: theme.textTheme.h3.copyWith(fontSize: 18, color: color),
          ),
        ],
      ),
    );
  }

  Widget _stateCard(ShadThemeData theme, Widget child) {
    return Container(
      decoration: _cardDecoration(theme),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(AppTokens.space4),
      child: child,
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

/// 归档行（11 p00 366,248）：多选圈 + 类型 + 标题 + 完成了 MM-dd + 原路恢复。
/// 点标题打开详情面板（UI-SHELL-6）；选择圈与「原路恢复」不触发。
/// 循环旧实例的恢复控件按序列规则置灰禁用并挂「已有后续实例」提示
///（UI-ARC-4，AC-ARC-7）；序列末端的控件可用。
class _ArchiveRow extends StatelessWidget {
  final TaskItem item;
  final bool selected;
  final Color? kindColor;
  final String kindLabel;
  final bool restoreBlocked;
  final VoidCallback onToggle;
  final VoidCallback onRestore;
  final void Function(String itemId)? onOpenDetail;

  const _ArchiveRow({
    required this.item,
    required this.selected,
    required this.kindColor,
    required this.kindLabel,
    required this.restoreBlocked,
    required this.onToggle,
    required this.onRestore,
    this.onOpenDetail,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final d = DateTime.fromMillisecondsSinceEpoch(item.updatedAt);
    // UI-ARC-3 / UI-ARC-9：MM-dd 两位月份补零（P12-7 前 1-9 月少一位）。
    final doneAt =
        '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    // UI-ARC-4：循环旧实例非序列末端时恢复控件置灰禁用 + tooltip「已有后续实例」。
    final restoreControl = GestureDetector(
      key: Key('archive-restore-${item.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: restoreBlocked ? null : onRestore,
      child: Text(
        '原路恢复',
        style: theme.textTheme.small.copyWith(
          color: restoreBlocked
              ? colors.custom['textFaint']
              : colors.mutedForeground,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          GestureDetector(
            key: Key('archive-select-${item.id}'),
            behavior: HitTestBehavior.opaque,
            onTap: onToggle,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? colors.primary : null,
                border: selected
                    ? null
                    : Border.all(color: colors.custom['borderStrong']!),
              ),
              child: selected
                  ? Icon(
                      LucideIcons.check,
                      size: 11,
                      color: colors.primaryForeground,
                    )
                  : null,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            kindLabel,
            style: theme.textTheme.custom['caption']!.copyWith(
              color: kindColor,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: GestureDetector(
              key: Key('archive-open-${item.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: onOpenDetail == null
                  ? null
                  : () => onOpenDetail!(item.id),
              child: Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.small.copyWith(color: colors.foreground),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '完成了 $doneAt',
            style: theme.textTheme.custom['caption']!.copyWith(
              color: colors.mutedForeground,
            ),
          ),
          const SizedBox(width: 20),
          if (restoreBlocked)
            Tooltip(
              message: '已有后续实例',
              waitDuration: const Duration(milliseconds: 300),
              child: restoreControl,
            )
          else
            restoreControl,
        ],
      ),
    );
  }
}
