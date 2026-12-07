import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/app_clock.dart';
import '../../domain/enums.dart';
import '../../domain/tag_service.dart';
import '../../domain/transition.dart';
import '../shared/dialogs.dart';
import '../shared/format.dart';
import '../shared/tag_picker.dart';
import '../shell/shell_scope.dart';
import '../tokens.dart';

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
  static const _detachOption = 'detach';

  Future<void> _run(Future<void> Function() op) async {
    await op();
  }

  /// 垃圾箱迁移（删除路径二，UI-SHELL-16）：先出确认对话框（UI-SHELL-15），
  /// 确认才写库；取消则面板与条目都不动。壳层内联面板承载时收起面板；
  /// sheet 承载（安卓原型）时 pop 掉 sheet，避免屏障挡住背后的列表操作。
  Future<void> _trashAndClose(TaskItem item) async {
    final ok = await confirmTrash(
      context,
      title: '移到回收站',
      description: '「${item.title}」会进入回收站，可从沉淀的回收站恢复',
      keyName: 'detailDeleteConfirm',
    );
    if (!ok || !mounted) return;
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
            // UI-SHELL-17：上下两段。上段是标题与描述，描述占满剩余高度，
            // 内容超高时上段内滚动；下段是属性区，底对齐紧贴底部操作区
            //（UI-SHELL-16 操作区固定在面板底部，不随内容滚动）。
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppTokens.space4,
                      0,
                      AppTokens.space4,
                      AppTokens.space3,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          children: [
                            ShadBadge.secondary(
                              child: Text(
                                _kindLabels[item.kind] ?? item.kind.name,
                              ),
                            ),
                            ShadBadge.outline(
                              child: Text(
                                _statusLabels[item.status] ?? item.status.name,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(item.title, style: theme.textTheme.h3),
                        if (item.note != null && item.note!.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(item.note!, style: theme.textTheme.muted),
                        ],
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.space4,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ..._fields(context, item),
                      if (item.kind == Kind.action || item.kind == Kind.project)
                        _tagSection(context, item),
                      const ShadSeparator.horizontal(),
                      const SizedBox(height: 12),
                      ..._actions(context, item),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  List<Widget> _fields(BuildContext context, TaskItem item) {
    final theme = ShadTheme.of(context);
    final editable = item.status == Status.active;
    return [
      if (item.scheduledAt != null)
        _fieldRow(theme.textTheme, '日程', scheduleLabel(item.scheduledAt!)),
      // UI-ACT-18：循环行（行动详情）：每 N 天 / 不循环，「更改」弹天数输入。
      if (item.kind == Kind.action)
        _recurrenceRow(context, item, editable: editable),
      if (item.estimatedMinutes != null)
        _fieldRow(theme.textTheme, '估时', '${item.estimatedMinutes} 分钟'),
      // UI-ACT-17：项目行：项目名或「未关联」，「更改」开项目选择器。
      // 项目本身无父级（moveToProject 只收非项目条目），项目详情不出这一行。
      if (item.kind != Kind.project)
        _projectRow(context, item, editable: editable),
    ];
  }

  Widget _fieldRow(ShadTextTheme theme, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Text('$label：', style: theme.muted),
          Text(value, style: theme.small),
        ],
      ),
    );
  }

  /// UI-ACT-17 详情面板的项目行：标签「项目」，值为所属项目名或「未关联」，
  /// 右侧文字按钮「更改」。点「更改」打开项目选择器（项目按名称 + 首项
  /// 「脱离项目（独立行动）」），选中即保存并关闭；只改挂载，不触发完成。
  Widget _projectRow(
    BuildContext context,
    TaskItem item, {
    required bool editable,
  }) {
    final theme = ShadTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Text('项目：', style: theme.textTheme.muted),
          Expanded(
            child: item.parentID == null
                ? Text('未关联', style: theme.textTheme.small)
                : FutureBuilder<TaskItem?>(
                    future: widget.db.taskItemById(item.parentID!),
                    builder: (context, snap) {
                      final parent = snap.data;
                      return Text(
                        parent?.title ?? '',
                        style: theme.textTheme.small,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      );
                    },
                  ),
          ),
          if (editable)
            ShadButton.ghost(
              key: const Key('detailProjectEdit'),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              onPressed: () => _run(() => _changeProject(item)),
              child: const Text('更改'),
            ),
        ],
      ),
    );
  }

  /// UI-ACT-17 的项目选择器：项目列表（按名称）加首项「脱离项目（独立行动）」；
  /// 选中即保存并关闭，只改挂载（moveToProject），不触发完成。
  Future<void> _changeProject(TaskItem item) async {
    final projects =
        (await widget.db.watchProjects().first)
              .map((p) => (id: p.id, title: p.title))
              .toList()
          ..sort((a, b) => a.title.compareTo(b.title));
    if (!mounted) return;
    final picked = await pickOption<String>(
      context,
      title: '更改项目',
      keyName: 'detailProject',
      options: [
        (_detachOption, '脱离项目（独立行动）'),
        for (final p in projects) (p.id, p.title),
      ],
    );
    if (picked == null || !mounted) return;
    await _ts.moveToProject(item.id, picked == _detachOption ? null : picked);
  }

  /// UI-ACT-18 详情面板的循环行：标签「循环」，值为「每 N 天」或「不循环」，
  /// 右侧文字按钮「更改」。保存只改循环天数，不动日程。
  Widget _recurrenceRow(
    BuildContext context,
    TaskItem item, {
    required bool editable,
  }) {
    final theme = ShadTheme.of(context);
    final value = item.recurrenceDays == null
        ? '不循环'
        : '每 ${item.recurrenceDays} 天';
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Text('循环：', style: theme.textTheme.muted),
          Expanded(child: Text(value, style: theme.textTheme.small)),
          if (editable)
            ShadButton.ghost(
              key: const Key('detailRecurrenceEdit'),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              onPressed: () => _run(() => _changeRecurrence(item)),
              child: const Text('更改'),
            ),
        ],
      ),
    );
  }

  Future<void> _changeRecurrence(TaskItem item) async {
    final days = await promptRecurrenceDays(
      context,
      currentDays: item.recurrenceDays,
      hasSchedule: item.scheduledAt != null,
    );
    if (days == null || !mounted) return;
    await widget.db.updateItemFields(item.id, recurrenceDays: Value(days));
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

  /// UI-SHELL-16 底部操作区的「移到回收站」（danger 色文字键），各条目详情都有；
  /// 点击先出确认对话框，确认后条目进回收站。回收站条目详情不渲染（已在回收站）。
  Widget _trashButton(TaskItem item) => ShadButton.destructive(
    key: const Key('detailDelete'),
    onPressed: () => _run(() => _trashAndClose(item)),
    child: const Text('移到回收站'),
  );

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
              // UI-SHELL-16：回炉到收件箱 secondary（Q10 从 ghost 改来，按钮样式统一）。
              ShadButton.secondary(
                onPressed: () => _run(() => _ts.toInbox(item.id)),
                child: const Text('回炉到收件箱'),
              ),
              _trashButton(item),
            ],
          ),
        ];
      case Status.inbox:
        return [
          Text(
            '收件条目：去「收集」页过判断卡，五选归类。',
            style: ShadTheme.of(context).textTheme.muted,
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [_trashButton(item)]),
        ];
      case Status.completed:
        return [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              // UI-SHELL-16：已完成条目的「归档」secondary（Q10 从 primary 改来）。
              ShadButton.secondary(
                onPressed: () => _run(() => _ts.archive(item.id)),
                child: const Text('归档'),
              ),
              _trashButton(item),
            ],
          ),
        ];
      case Status.archived:
        return [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              // 循环旧实例非序列末端时恢复被序列规则拒绝（AC-ARC-7 / UI-ARC-4），
              // 控件禁用； FutureBuilder 按 id 重建，换条目后重查。
              FutureBuilder<bool>(
                key: ValueKey('restoreBlocked-${item.id}'),
                future: _ts.recurringRestoreBlocked(item.id),
                builder: (context, snap) {
                  final blocked = snap.data ?? false;
                  return ShadButton.secondary(
                    onPressed: blocked
                        ? null
                        : () => _run(() => _ts.restore(item.id)),
                    child: const Text('恢复原路'),
                  );
                },
              ),
              _trashButton(item),
            ],
          ),
        ];
      case Status.trashed:
        return [
          ShadButton.secondary(
            // UX-BOX-7：回收站条目恢复回原处（statusBeforeTrash 写回）。
            onPressed: () => _run(() => _ts.restoreFromTrash(item.id)),
            child: const Text('恢复'),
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
