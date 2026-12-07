import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/enums.dart';
import '../../domain/tag_service.dart';
import '../../domain/transition.dart';
import '../shared/controls.dart';
import '../shared/format.dart';
import '../shared/page_header.dart';
import '../shared/states.dart';
import '../shared/tag_picker.dart';
import '../shell/shell_scope.dart';
import '../tokens.dart';

/// 项目页（04-项目 4 页 / projects.md）：左项目卡列表（264 卡，行内 5/9 进度条、
/// 预计 / 标签元信息）+ 右子行动卡（完成圈、日程 chip、新建子行动、降级回炉），
/// 选中项目同时打开壳层右栏详情（04 p00 第三栏：名称 / 标签 / 归档）。
/// 状态页：无项目 / 搜索无结果 / 加载失败（描边卡）；≤900 详情整页替换列表。
class ProjectsPage extends StatefulWidget {
  final AppDatabase db;
  final void Function(String itemId) onOpenDetail;

  /// 加载失败态「打开日志目录」；null 隐藏按钮。
  final VoidCallback? onOpenLogs;

  const ProjectsPage({
    super.key,
    required this.db,
    required this.onOpenDetail,
    this.onOpenLogs,
  });

  @override
  State<ProjectsPage> createState() => _ProjectsPageState();
}

class _ProjectsPageState extends State<ProjectsPage> {
  late final TransitionService _ts = TransitionService(widget.db);
  final _newChild = TextEditingController();

  String? _selectedID;
  String _query = '';

  bool get _searching => _query.isNotEmpty;

  /// 显示已完成（filters.md show-completed）：与行动页读写同一个持久化值；
  /// 关闭时子行动列表只剩未完成条目（AC-FLT-6）。
  bool _showCompleted = false;

  /// 全库标签（UI-TAG-5：项目行元信息里的子标签拼 `#组名/标签名` 全路径）。
  Map<String, Tag> _tagsById = {};

  /// 标签筛选（projects.md project-tags）：选中标签 + 组展开结果。
  String? _tagFilterID;
  Set<String>? _resolvedTagIDs;

  /// 加载失败重试：递增重建 stream。
  int _loadNonce = 0;

  @override
  void initState() {
    super.initState();
    widget.db.metaGet('showCompleted').then((v) {
      if (mounted) setState(() => _showCompleted = v == '1');
    });
    widget.db.watchTags().listen((tags) {
      if (mounted) {
        setState(() => _tagsById = {for (final t in tags) t.id: t});
      }
    });
  }

  @override
  void dispose() {
    _newChild.dispose();
    super.dispose();
  }

  Future<void> _toggleShowCompleted(bool value) async {
    setState(() => _showCompleted = value);
    try {
      await widget.db.metaSet('showCompleted', value ? '1' : '0');
    } catch (_) {}
  }

  Future<void> _pickTag(String? id) async {
    if (id == null) {
      setState(() {
        _tagFilterID = null;
        _resolvedTagIDs = null;
      });
      return;
    }
    final resolved = await TagService(widget.db).filterTagIDs(id);
    setState(() {
      _tagFilterID = id;
      _resolvedTagIDs = resolved;
    });
  }

  void _select(TaskItem project, ShellLayout layout) {
    setState(() => _selectedID = project.id);
    if (layout == ShellLayout.wide) widget.onOpenDetail(project.id);
  }

  Future<void> _createProject() async {
    final controller = TextEditingController();
    final title = await _prompt(
      title: '新建项目',
      controller: controller,
      confirmLabel: '创建',
    );
    if (title == null || title.trim().isEmpty) return;
    await widget.db.createItem(kind: Kind.project, title: title.trim());
  }

  Future<String?> _prompt({
    required String title,
    required TextEditingController controller,
    required String confirmLabel,
  }) {
    return showShadDialog<String>(
      context: context,
      builder: (context) => ShadDialog(
        title: Text(title),
        actions: [
          ShadButton.ghost(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          ShadButton(
            key: const Key('promptConfirm'),
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: Text(confirmLabel),
          ),
        ],
        child: ShadInput(
          key: const Key('promptInput'),
          controller: controller,
          autofocus: true,
        ),
      ),
    );
  }

  /// 与行动页同一归档策略：自动模式下 completed 直达 archived。
  Future<void> _completeChild(String id) async {
    final done = await _ts.complete(id);
    final mode = await widget.db.metaGet('archiveMode');
    if (done.status == Status.completed && mode != 'manual') {
      await _ts.archive(id);
    }
  }

  Future<void> _addChild() async {
    final title = _newChild.text.trim();
    if (title.isEmpty || _selectedID == null) return;
    await widget.db.createItem(
      kind: Kind.action,
      title: title,
      parentID: _selectedID,
    );
    _newChild.clear();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final layout = ShellScope.maybeOf(context)?.layout ?? ShellLayout.wide;
    // UI-PRJ-10：minimal（≤900）详情整页替换列表；compact（901–1200）保持双栏。
    if (layout == ShellLayout.minimal && _selectedID != null) {
      return _detailFullPage(layout);
    }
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
            title: '项目',
            trailing: [
              if (layout == ShellLayout.wide) ...[
                SearchBox(
                  keyName: 'projectSearch',
                  placeholder: '搜索项目…',
                  kbdLabel: 'Ctrl F',
                  onChanged: (v) => setState(() => _query = v),
                ),
                const SizedBox(width: AppTokens.space3),
              ],
              TopBarButton(
                keyName: 'newProject',
                label: '新建项目',
                style: TopBarButtonStyle.primary,
                onTap: _createProject,
              ),
            ],
          ),
          const SizedBox(height: AppTokens.space3),
          // 筛选行（UI-PRJ-2 / UI-FLT-1）：标签筛选与行动页共用同一下拉控件
          // （TagFilterDropdown，前缀 projTagFilter，不用 chip 行）；右端
          // 「显示已完成」开关（UI-FLT-5）。
          Padding(
            padding: const EdgeInsets.only(bottom: AppTokens.space3),
            child: Row(
              children: [
                Expanded(
                  child: TagFilterDropdown(
                    db: widget.db,
                    keyPrefix: 'projTagFilter',
                    selectedTagID: _tagFilterID,
                    onPick: _pickTag,
                  ),
                ),
                const SizedBox(width: AppTokens.space3),
                _showCompletedToggle(theme),
              ],
            ),
          ),
          Expanded(child: _body(layout)),
          const SizedBox(height: AppTokens.pagePaddingHorizontal),
        ],
      ),
    );
  }

  /// 「显示已完成」开关行（UI-FLT-5）：文案 + ShadSwitch（轨道 38x22，
  /// 开 primary 关 input，主题默认），点击文案整块可点。
  Widget _showCompletedToggle(ShadThemeData theme) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _toggleShowCompleted(!_showCompleted),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppTokens.space1),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '显示已完成',
              style: theme.textTheme.custom['caption']!.copyWith(
                color: theme.colorScheme.mutedForeground,
              ),
            ),
            const SizedBox(width: AppTokens.space2),
            ShadSwitch(
              key: const Key('switch-showCompleted'),
              value: _showCompleted,
              onChanged: _toggleShowCompleted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(ShellLayout layout) {
    final stream = _resolvedTagIDs == null
        ? widget.db.watchProjects()
        : widget.db.watchProjectsTagged(_resolvedTagIDs!);
    return StreamBuilder<List<TaskItem>>(
      key: ValueKey(_loadNonce),
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _stateCard(
            ErrorState(
              key: const Key('state-error'),
              title: '数据加载失败',
              description: '数据库可能被占用或文件损坏 · 数据不会丢失，可放心重试',
              onRetry: () => setState(() => _loadNonce++),
              onOpenLogs: widget.onOpenLogs,
            ),
          );
        }
        final projects = snapshot.data;
        if (projects == null) {
          return _stateCard(
            const SingleChildScrollView(
              child: SkeletonList(key: Key('state-loading')),
            ),
          );
        }
        final filtered = _searching
            ? projects
                .where(
                  (p) =>
                      p.title.toLowerCase().contains(_query.toLowerCase()),
                )
                .toList()
            : projects;
        if (filtered.isEmpty) {
          final searching = _searching || _tagFilterID != null;
          return _stateCard(
            EmptyState(
              key: Key(searching ? 'state-search-empty' : 'state-empty'),
              icon: searching ? LucideIcons.searchX : LucideIcons.folder,
              title: searching ? '没有匹配的项目' : '还没有项目',
              description: searching ? '换个关键词试试' : '在判断中选择「项目」，或点击右上角新建',
              action: searching
                  ? null
                  : TopBarButton(
                      keyName: 'newProjectEmpty',
                      label: '新建项目',
                      style: TopBarButtonStyle.primary,
                      height: 30,
                      onTap: _createProject,
                    ),
            ),
          );
        }
        // 选中项失效（被归档 / 降级 / 筛选排除）时回落到第一个。
        if (_selectedID == null ||
            !filtered.any((p) => p.id == _selectedID)) {
          _selectedID = filtered.first.id;
        }
        return StreamBuilder<Map<String, ({int done, int total})>>(
          stream: widget.db.watchProjectChildCounts(),
          builder: (context, countsSnap) {
            return StreamBuilder<Map<String, List<Tag>>>(
              stream: widget.db.watchTagsByItem(),
              builder: (context, tagsSnap) {
                final counts =
                    countsSnap.data ?? const <String, ({int done, int total})>{};
                final tagsByItem =
                    tagsSnap.data ?? const <String, List<Tag>>{};
                final selected = filtered.firstWhere(
                  (p) => p.id == _selectedID,
                );
                final listCard = Container(
                  width: 264,
                  decoration: _cardDecoration(context),
                  child: ListView.separated(
                    key: const Key('projectList'),
                    padding: const EdgeInsets.all(6),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final p = filtered[index];
                      final t = counts[p.id] ?? (done: 0, total: 0);
                      return _ProjectRow(
                        project: p,
                        selected: p.id == _selectedID,
                        done: t.done,
                        total: t.total,
                        tags: tagsByItem[p.id] ?? const <Tag>[],
                        tagsById: _tagsById,
                        onTap: () => _select(p, layout),
                      );
                    },
                  ),
                );
                if (layout == ShellLayout.minimal) {
                  return listCard;
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    listCard,
                    const SizedBox(width: AppTokens.space4),
                    Expanded(
                      child: _childrenCard(selected, counts[selected.id]),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  /// 子行动卡（04 p00 596,192 560x712）：标题 + 标签 chip、已完成进度、
  /// 子行动行（完成圈 / 日程 chip）、底部 新增输入 + 添加 + 降级回炉。
  Widget _childrenCard(TaskItem project, ({int done, int total})? count) {
    final theme = ShadTheme.of(context);
    final done = count?.done ?? 0;
    final total = count?.total ?? 0;
    return Container(
      key: const Key('projectDetail'),
      decoration: _cardDecoration(context),
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  project.title,
                  key: const Key('projectDetailTitle'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.h3.copyWith(
                    color: theme.colorScheme.foreground,
                  ),
                ),
              ),
              if (project.scheduledAt != null) ...[
                const SizedBox(width: 8),
                Text(
                  '预计 ${_shortDate(project.scheduledAt!)}',
                  style: theme.textTheme.custom['caption']!.copyWith(
                    color: theme.colorScheme.mutedForeground,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              SizedBox(
                width: 180,
                child: AppProgressBar(
                  key: const Key('projectProgress'),
                  value: total == 0 ? 0 : done / total,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '$done / $total 已完成',
                style: theme.textTheme.custom['caption']!.copyWith(
                  color: theme.colorScheme.mutedForeground,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: StreamBuilder<List<TaskItem>>(
              stream: widget.db.watchProjectChildren(project.id),
              builder: (context, snap) {
                var children = snap.data ?? const <TaskItem>[];
                // AC-FLT-6：关闭时子行动列表只剩未完成条目；
                // 开启时已完成子行动灰显列出（UI-PRJ-5）。
                if (!_showCompleted) {
                  children = children
                      .where((c) => c.status == Status.active)
                      .toList();
                }
                if (children.isEmpty) {
                  return Center(
                    child: Text(
                      '还没有子行动',
                      style: theme.textTheme.muted,
                    ),
                  );
                }
                return ListView.separated(
                  key: const Key('projectChildren'),
                  padding: EdgeInsets.zero,
                  itemCount: children.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 4),
                  itemBuilder: (context, index) {
                    final child = children[index];
                    return _ChildRow(
                      child: child,
                      onToggleComplete: () => _completeChild(child.id),
                      onOpen: () => widget.onOpenDetail(child.id),
                    );
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              TopBarButton(
                keyName: 'demoteProject',
                label: '降级到收件箱',
                onTap: () async {
                  await _ts.toInbox(project.id);
                  if (mounted) setState(() => _selectedID = null);
                },
              ),
              const Spacer(),
              SizedBox(
                width: 200,
                child: ShadInput(
                  key: const Key('newChildInput'),
                  controller: _newChild,
                  placeholder: const Text('新增子行动标题'),
                  onSubmitted: (_) => _addChild(),
                ),
              ),
              const SizedBox(width: 8),
              TopBarButton(
                keyName: 'addChild',
                label: '添加子行动',
                style: TopBarButtonStyle.primary,
                onTap: _addChild,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// minimal（≤900）：详情整页替换列表（面板不可用，返回键回列表）。
  Widget _detailFullPage(ShellLayout layout) {
    final theme = ShadTheme.of(context);
    final id = _selectedID!;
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
          Row(
            children: [
              TopBarButton(
                keyName: 'backToProjects',
                label: '返回项目',
                icon: LucideIcons.arrowLeft,
                onTap: () => setState(() => _selectedID = null),
              ),
              const Spacer(),
              TopBarButton(
                keyName: 'newProject',
                label: '新建项目',
                style: TopBarButtonStyle.primary,
                onTap: _createProject,
              ),
            ],
          ),
          const SizedBox(height: AppTokens.space3),
          Expanded(
            child: StreamBuilder<TaskItem?>(
              stream: widget.db.watchTaskItem(id),
              builder: (context, snap) {
                final project = snap.data;
                if (project == null) {
                  return Center(
                    child: Text('项目已不存在', style: theme.textTheme.muted),
                  );
                }
                return StreamBuilder<Map<String, ({int done, int total})>>(
                  stream: widget.db.watchProjectChildCounts(),
                  builder: (context, countsSnap) {
                    final counts = countsSnap.data;
                    return _childrenCard(
                      project,
                      counts?[id],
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

  Decoration _cardDecoration(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    return BoxDecoration(
      color: colors.background,
      border: Border.all(color: colors.border),
      borderRadius: const BorderRadius.all(
        Radius.circular(AppTokens.radiusOverlay),
      ),
    );
  }

  Widget _stateCard(Widget child) {
    return Container(
      key: const Key('projects-state-card'),
      decoration: _cardDecoration(context),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(AppTokens.space4),
      child: child,
    );
  }
}

String _shortDate(int millis) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  return '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// 项目行（04 p00 322,202 252x68）：标题 + N/M、进度条 184x4、预计 / 标签元信息；
/// 选中 = accentSoft 底、标题与计数 primary（04 p00 mp0_sel）。
class _ProjectRow extends StatefulWidget {
  final TaskItem project;
  final bool selected;
  final int done;
  final int total;
  final List<Tag> tags;

  /// 全库标签（UI-TAG-5 全路径拼父名用）。
  final Map<String, Tag> tagsById;
  final VoidCallback onTap;

  const _ProjectRow({
    required this.project,
    required this.selected,
    required this.done,
    required this.total,
    required this.tags,
    required this.tagsById,
    required this.onTap,
  });

  @override
  State<_ProjectRow> createState() => _ProjectRowState();
}

class _ProjectRowState extends State<_ProjectRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final emphasized = widget.selected || _hovered;
    final titleColor = widget.selected ? colors.primary : colors.foreground;
    final tag = widget.tags.isEmpty ? null : widget.tags.first;
    final meta = [
      widget.project.scheduledAt != null
          ? '预计 ${_shortDate(widget.project.scheduledAt!)}'
          : '无期限',
      // UI-TAG-5：行内标签全路径记法（组内子标签 `#组名/标签名`）。
      if (tag != null) tagDisplayPath(tag, widget.tagsById),
    ].join(' · ');
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        key: Key('project-row-${widget.project.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          height: 68,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: emphasized ? colors.accent : null,
            borderRadius: const BorderRadius.all(
              Radius.circular(AppTokens.radiusControl),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.project.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.small.copyWith(
                        color: titleColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${widget.done}/${widget.total}',
                    style: theme.textTheme.custom['caption']!.copyWith(
                      color: widget.selected
                          ? colors.primary
                          : colors.mutedForeground,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              SizedBox(
                width: 184,
                child: AppProgressBar(
                  value: widget.total == 0
                      ? 0
                      : widget.done / widget.total,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.custom['caption']!.copyWith(
                  color: colors.custom['textFaint'],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 子行动行（04 p00 616,300 节距 40）：完成圈 16、标题 14（已完成灰显）、
/// 日程 chip 今天 20:00 accent；点圈完成（归档策略同行动页），点行开详情。
class _ChildRow extends StatefulWidget {
  final TaskItem child;
  final VoidCallback onToggleComplete;
  final VoidCallback onOpen;

  const _ChildRow({
    required this.child,
    required this.onToggleComplete,
    required this.onOpen,
  });

  @override
  State<_ChildRow> createState() => _ChildRowState();
}

class _ChildRowState extends State<_ChildRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final done = widget.child.status == Status.completed;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onOpen,
        child: Container(
          height: 36,
          padding: const EdgeInsets.only(left: 2),
          child: Row(
            children: [
              GestureDetector(
                key: Key('complete-child-${widget.child.id}'),
                behavior: HitTestBehavior.opaque,
                onTap: done ? null : widget.onToggleComplete,
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done ? colors.primary : null,
                    border: done
                        ? null
                        : Border.all(
                            color: _hovered
                                ? colors.primary
                                : colors.custom['borderStrong']!,
                          ),
                  ),
                  child: done
                      ? Icon(
                          LucideIcons.check,
                          size: 11,
                          color: colors.primaryForeground,
                        )
                      : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.child.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.small.copyWith(
                    color: done
                        ? colors.mutedForeground
                        : colors.foreground,
                  ),
                ),
              ),
              if (widget.child.scheduledAt != null && !done)
                Text(
                  _scheduleChipLabel(widget.child.scheduledAt!),
                  style: theme.textTheme.custom['caption']!.copyWith(
                    color: colors.primary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

String _scheduleChipLabel(int millis) {
  final dt = DateTime.fromMillisecondsSinceEpoch(millis);
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '${scheduleLabel(millis)} $hh:$mm';
}
