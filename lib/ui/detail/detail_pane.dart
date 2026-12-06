import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/app_clock.dart';
import '../../domain/enums.dart';
import '../../domain/tag_service.dart';
import '../../domain/transition.dart';
import '../shared/format.dart';
import '../shared/tag_picker.dart';
import '../shell/shell_scope.dart';

/// 右栏详情：展示选中条目全字段，并承载状态迁移操作。
/// 全局第二条删除路径（编辑详情页删除）在此（schema.md / boxes.md）。
class DetailPane extends StatefulWidget {
  final AppDatabase db;
  final ValueNotifier<String?> itemId;

  const DetailPane({super.key, required this.db, required this.itemId});

  @override
  State<DetailPane> createState() => _DetailPaneState();
}

class _DetailPaneState extends State<DetailPane> {
  late final TransitionService _ts = TransitionService(widget.db);
  late final TagService _tags = TagService(widget.db);

  static const _kindLabels = {
    Kind.inbox: '收件',
    Kind.project: '项目',
    Kind.action: '行动',
    Kind.someday: '未来可能会',
    Kind.waiting: '等待',
    Kind.reference: '参考资料',
  };
  static const _statusLabels = {
    Status.inbox: '待判断',
    Status.active: '进行中',
    Status.completed: '已完成',
    Status.archived: '已归档',
    Status.trashed: '垃圾箱',
  };

  Future<void> _run(Future<void> Function() op) async {
    await op();
  }

  /// 垃圾箱迁移（删除路径二）：壳层内联面板承载时收起面板；
  /// sheet 承载（安卓原型）时 pop 掉 sheet，避免屏障挡住背后的列表操作。
  Future<void> _trashAndClose(TaskItem item) async {
    await _ts.trash(item.id);
    if (!mounted) return;
    final scope = ShellScope.maybeOf(context);
    if (scope != null) {
      scope.closeDetail();
      return;
    }
    final nav = Navigator.of(context, rootNavigator: true);
    if (nav.canPop()) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ValueListenableBuilder<String?>(
      valueListenable: widget.itemId,
      builder: (context, id, _) {
        if (id == null) {
          return Center(
            child: Text('点击条目查看详情', style: theme.textTheme.muted),
          );
        }
        return StreamBuilder<TaskItem?>(
          stream: widget.db.watchTaskItem(id),
          builder: (context, snapshot) {
            final item = snapshot.data;
            if (item == null) {
              return Center(
                child: Text('条目已不存在', style: theme.textTheme.muted),
              );
            }
            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 6,
                    children: [
                      ShadBadge.secondary(
                        child: Text(_kindLabels[item.kind] ?? item.kind.name),
                      ),
                      ShadBadge.outline(
                        child:
                            Text(_statusLabels[item.status] ?? item.status.name),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(item.title, style: theme.textTheme.h3),
                  if (item.note != null && item.note!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(item.note!, style: theme.textTheme.muted),
                  ],
                  const SizedBox(height: 12),
                  ..._fields(context, item),
                  if (item.kind == Kind.action || item.kind == Kind.project)
                    _tagSection(context, item),
                  const ShadSeparator.horizontal(),
                  const SizedBox(height: 12),
                  ..._actions(context, item),
                ],
              ),
            );
          },
        );
      },
    );
  }

  List<Widget> _fields(BuildContext context, TaskItem item) {
    final theme = ShadTheme.of(context);
    final rows = <(String, String)>[
      if (item.scheduledAt != null) ('日程', scheduleLabel(item.scheduledAt!)),
      if (item.recurrenceDays != null)
        ('循环', '每 ${item.recurrenceDays} 天'),
      if (item.estimatedMinutes != null)
        ('估时', '${item.estimatedMinutes} 分钟'),
    ];
    return [
      for (final (label, value) in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            children: [
              Text('$label：', style: theme.textTheme.muted),
              Text(value, style: theme.textTheme.small),
            ],
          ),
        ),
      if (item.parentID != null)
        FutureBuilder<TaskItem?>(
          future: widget.db.taskItemById(item.parentID!),
          builder: (context, snap) {
            final parent = snap.data;
            if (parent == null) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Text('所属项目：', style: theme.textTheme.muted),
                  Text(parent.title, style: theme.textTheme.small),
                ],
              ),
            );
          },
        ),
    ];
  }

  /// 标签区（tags.md）：仅行动与项目有；收件 / 未来可能会 / 参考资料无入口。
  /// 编辑 = 打开共用选择器，确认后立即落差异（新增挂载、取消摘除）。
  Widget _tagSection(BuildContext context, TaskItem item) {
    final theme = ShadTheme.of(context);
    return Padding(
      key: const Key('detailTags'),
      padding: const EdgeInsets.only(top: 4, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('标签', style: theme.textTheme.muted),
              const Spacer(),
              ShadButton.ghost(
                key: const Key('detailTagsEdit'),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                onPressed: () async {
                  final current =
                      (await widget.db.tagsForItem(item.id))
                          .map((t) => t.id)
                          .toSet();
                  if (!mounted) return;
                  final picked = await showTagPicker(
                    this.context,
                    db: widget.db,
                    initiallySelected: current,
                  );
                  if (picked == null) return;
                  final added = picked.difference(current);
                  final removed = current.difference(picked);
                  if (added.isNotEmpty) {
                    await _tags.attachTags(item.id, added.toList());
                  }
                  for (final tagID in removed) {
                    await _tags.detachTag(item.id, tagID);
                  }
                },
                child: const Text('编辑'),
              ),
            ],
          ),
          StreamBuilder<List<Tag>>(
            stream: widget.db.watchTags(),
            builder: (context, allSnap) {
              final byId = {
                for (final t in allSnap.data ?? const <Tag>[]) t.id: t,
              };
              return StreamBuilder<List<Tag>>(
                stream: widget.db.watchTagsForItem(item.id),
                builder: (context, snap) {
                  final tags = snap.data ?? const <Tag>[];
                  if (tags.isEmpty) {
                    return Text('未打标签', style: theme.textTheme.small);
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (final t in tags)
                          ShadBadge.secondary(
                            child: Text(tagDisplayPath(t, byId)),
                          ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _actions(BuildContext context, TaskItem item) {
    final db = widget.db;
    switch (item.status) {
      case Status.active:
        final isAction = item.kind == Kind.action;
        return [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              // 04-项目 详情栏底部「归档」：项目完成并归档（archive 只收 completed，
              // 活跃项目走 complete → archive 两步；子行动挂载不动，列表按状态过滤）。
              if (item.kind == Kind.project)
                ShadButton.secondary(
                  key: const Key('detailArchiveProject'),
                  onPressed: () => _run(() async {
                    await _ts.complete(item.id);
                    await _ts.archive(item.id);
                  }),
                  child: const Text('归档'),
                ),
              if (isAction)
                ShadButton(
                  onPressed: () => _run(() async {
                    final done = await _ts.complete(item.id);
                    final mode = await db.metaGet('archiveMode');
                    if (done.status == Status.completed && mode != 'manual') {
                      await _ts.archive(item.id);
                    }
                  }),
                  child: const Text('完成'),
                ),
              if (item.kind == Kind.someday)
                ShadButton.secondary(
                  onPressed: () => _run(() async {
                    await _ts.toInbox(item.id);
                    await _ts.classify(item.id, const ToAction());
                  }),
                  child: const Text('升级为行动'),
                ),
              if (isAction)
                ShadButton.outline(
                  onPressed: () => _run(() async {
                    await _reschedule(item);
                  }),
                  child: Text(
                    item.scheduledAt == null ? '设为今天' : '清除日程',
                  ),
                ),
              ShadButton.ghost(
                onPressed: () => _run(() => _ts.toInbox(item.id)),
                child: const Text('回炉到收件箱'),
              ),
              ShadButton.destructive(
                key: const Key('detailDelete'),
                onPressed: () => _run(() => _trashAndClose(item)),
                child: const Text('移到垃圾箱'),
              ),
            ],
          ),
        ];
      case Status.inbox:
        return [
          Text(
            '收件条目：去「收集」页过判断卡，五选归类。',
            style: ShadTheme.of(context).textTheme.muted,
          ),
        ];
      case Status.completed:
        return [
          ShadButton(
            onPressed: () => _run(() => _ts.archive(item.id)),
            child: const Text('归档'),
          ),
        ];
      case Status.archived:
        return [
          ShadButton.secondary(
            onPressed: () => _run(() => _ts.restore(item.id)),
            child: const Text('恢复原路'),
          ),
        ];
      case Status.trashed:
        return [
          ShadButton.secondary(
            onPressed: () => _run(() => _ts.toInbox(item.id)),
            child: const Text('恢复到收件箱'),
          ),
        ];
    }
  }

  Future<void> _reschedule(TaskItem item) async {
    if (item.scheduledAt != null) {
      await widget.db.updateItemFields(
        item.id,
        scheduledAt: const Value(null),
      );
      return;
    }
    final now = appNow();
    final today = DateTime(now.year, now.month, now.day, 9);
    await widget.db.updateItemFields(
      item.id,
      scheduledAt: Value(today.millisecondsSinceEpoch),
    );
  }
}
