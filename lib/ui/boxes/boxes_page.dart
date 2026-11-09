import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/transition.dart';
import '../shared/format.dart';
import '../shared/item_tile.dart';
import '../shared/search_field.dart';

enum _Section { home, someday, reference, archive, trash, review, stats }

/// 沉淀页：盒子汇总卡 + someday/reference + 全局唯一回收站 + 归档 + 回顾/统计入口。
/// 行动、项目、日程不在本页（boxes.md）。
class BoxesPage extends StatefulWidget {
  final AppDatabase db;
  final void Function(String itemId) onOpenDetail;

  const BoxesPage({super.key, required this.db, required this.onOpenDetail});

  @override
  State<BoxesPage> createState() => _BoxesPageState();
}

class _BoxesPageState extends State<BoxesPage> {
  late final TransitionService _ts = TransitionService(widget.db);
  _Section _section = _Section.home;

  /// 归档检索（archive.md / search.md 组件统一）：与全局搜索同一组件与匹配规则。
  String _archiveQuery = '';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: _section == _Section.home
              ? Text('沉淀', style: ShadTheme.of(context).textTheme.h2)
              : ShadButton.ghost(
                  key: const Key('backToBoxes'),
                  leading: const Icon(LucideIcons.arrowLeft, size: 16),
                  onPressed: () => setState(() => _section = _Section.home),
                  child: const Text('返回沉淀'),
                ),
        ),
        Expanded(child: _body(context)),
      ],
    );
  }

  Widget _body(BuildContext context) {
    return switch (_section) {
      _Section.home => _home(context),
      _Section.someday => _boxList(
          stream: widget.db.watchSomeday(),
          listKey: 'somedayList',
          empty: '未来可能会是空的',
          extraActions: (item) => ShadButton.outline(
            onPressed: () async {
              await _ts.toInbox(item.id);
              await _ts.classify(item.id, const ToAction());
            },
            child: const Text('升级为行动'),
          ),
        ),
      _Section.reference => _boxList(
          stream: widget.db.watchReference(),
          listKey: 'referenceList',
          empty: '参考资料是空的',
        ),
      _Section.archive => _archive(context),
      _Section.trash => _trash(context),
      _Section.review => _review(context),
      _Section.stats => _stats(context),
    };
  }

  Widget _home(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _SummaryCard(
              key: const Key('boxSomeday'),
              label: '未来可能会',
              stream: widget.db.watchSomeday(),
              onTap: () => setState(() => _section = _Section.someday),
            ),
            _SummaryCard(
              key: const Key('boxReference'),
              label: '参考资料',
              stream: widget.db.watchReference(),
              onTap: () => setState(() => _section = _Section.reference),
            ),
            _SummaryCard(
              key: const Key('boxArchive'),
              label: '归档',
              stream: widget.db.watchArchived(),
              onTap: () => setState(() => _section = _Section.archive),
            ),
            _SummaryCard(
              key: const Key('boxTrash'),
              label: '回收站',
              stream: widget.db.watchTrashed(),
              onTap: () => setState(() => _section = _Section.trash),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _EntryCard(
              key: const Key('boxReview'),
              label: '回顾',
              hint: '定期翻阅各盒子',
              icon: LucideIcons.calendarCheck,
              onTap: () => setState(() => _section = _Section.review),
            ),
            _EntryCard(
              key: const Key('boxStats'),
              label: '统计',
              hint: '整理中的数字',
              icon: LucideIcons.chartNoAxesColumn,
              onTap: () => setState(() => _section = _Section.stats),
            ),
          ],
        ),
      ],
    );
  }

  Widget _boxList({
    required Stream<List<TaskItem>> stream,
    required String listKey,
    required String empty,
    Widget Function(TaskItem)? extraActions,
  }) {
    final theme = ShadTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(switch (_section) {
            _Section.someday => '未来可能会',
            _Section.reference => '参考资料',
            _ => '',
          }, style: theme.textTheme.h3),
        ),
        Expanded(
          child: StreamBuilder<List<TaskItem>>(
            stream: stream,
            builder: (context, snapshot) {
              final items = snapshot.data ?? const <TaskItem>[];
              if (items.isEmpty) {
                return Center(child: Text(empty, style: theme.textTheme.muted));
              }
              return ListView.separated(
                key: Key(listKey),
                itemCount: items.length,
                separatorBuilder: (_, _) => ShadSeparator.horizontal(
                  color: theme.colorScheme.border,
                ),
                itemBuilder: (context, index) {
                  final item = items[index];
                  return ItemTile(
                    item: item,
                    onTap: () => widget.onOpenDetail(item.id),
                    trailingAction: extraActions?.call(item),
                    onRecycle: () => _ts.toInbox(item.id),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _archive(BuildContext context) {
    final theme = ShadTheme.of(context);
    return StreamBuilder<List<TaskItem>>(
      stream: widget.db.watchArchived(),
      builder: (context, snapshot) {
        final all = snapshot.data ?? const <TaskItem>[];
        final items = all
            .where((i) => matchesQuery(i, _archiveQuery))
            .toList();
        if (items.isEmpty) {
          return Center(child: Text('归档是空的', style: theme.textTheme.muted));
        }
        final groups = <String, List<TaskItem>>{};
        for (final item in items) {
          groups.putIfAbsent(monthLabel(item.updatedAt), () => []).add(item);
        }
        return ListView(
          key: const Key('archiveList'),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: SizedBox(
                width: 220,
                child: SearchField(
                  key: const Key('archiveSearch'),
                  placeholder: '搜索归档',
                  onChanged: (v) => setState(() => _archiveQuery = v),
                ),
              ),
            ),
            for (final entry in groups.entries)
              ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(entry.key, style: theme.textTheme.h4),
                ),
                for (final item in entry.value)
                  ItemTile(
                    item: item,
                    showKind: true,
                    onTap: () => widget.onOpenDetail(item.id),
                    trailingAction: ShadButton.outline(
                      onPressed: () => _ts.restore(item.id),
                      child: const Text('恢复'),
                    ),
                  ),
                ShadSeparator.horizontal(color: theme.colorScheme.border),
              ],
          ],
        );
      },
    );
  }

  Widget _trash(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Text('回收站', style: theme.textTheme.h3),
              const Spacer(),
              ShadButton.destructive(
                key: const Key('emptyTrash'),
                onPressed: () => widget.db.purgeAllTrashed(),
                child: const Text('清空回收站'),
              ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<List<TaskItem>>(
            stream: widget.db.watchTrashed(),
            builder: (context, snapshot) {
              final items = snapshot.data ?? const <TaskItem>[];
              if (items.isEmpty) {
                return Center(
                  child: Text('回收站是空的', style: theme.textTheme.muted),
                );
              }
              return ListView.separated(
                key: const Key('trashList'),
                itemCount: items.length,
                separatorBuilder: (_, _) => ShadSeparator.horizontal(
                  color: theme.colorScheme.border,
                ),
                itemBuilder: (context, index) {
                  final item = items[index];
                  return ItemTile(
                    item: item,
                    showKind: true,
                    onTap: () => widget.onOpenDetail(item.id),
                    trailingAction: ShadButton.outline(
                      onPressed: () => _ts.toInbox(item.id),
                      child: const Text('恢复'),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _review(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ShadCard(
          title: Text('回顾', style: theme.textTheme.h3),
          description: Text(
            '回顾的具体形态在 MVP 后制定（review.md）。周期与提醒开关在设置中配置。',
            style: theme.textTheme.muted,
          ),
          child: const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _stats(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ShadCard(
          title: Text('统计', style: theme.textTheme.h3),
          description: Text(
            '统计为占位入口（boxes.md stats-entry），后续版本承载内容。',
            style: theme.textTheme.muted,
          ),
          child: const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String label;
  final Stream<List<TaskItem>> stream;
  final VoidCallback onTap;

  const _SummaryCard({
    super.key,
    required this.label,
    required this.stream,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 168,
        child: ShadCard(
          title: Text(label, style: theme.textTheme.h4),
          child: StreamBuilder<List<TaskItem>>(
            stream: stream,
            builder: (context, snap) {
              return Text(
                '${(snap.data ?? const []).length} 条',
                style: theme.textTheme.muted,
              );
            },
          ),
        ),
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  final String label;
  final String hint;
  final IconData icon;
  final VoidCallback onTap;

  const _EntryCard({
    super.key,
    required this.label,
    required this.hint,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 168,
        child: ShadCard(
          title: Row(
            children: [
              Icon(icon, size: 16, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Text(label, style: theme.textTheme.h4),
            ],
          ),
          child: Text(hint, style: theme.textTheme.muted),
        ),
      ),
    );
  }
}
