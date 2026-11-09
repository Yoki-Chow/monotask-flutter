import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/enums.dart';
import '../../domain/tag_service.dart';
import '../../domain/transition.dart';
import '../shared/item_tile.dart';
import '../shared/tag_picker.dart';

/// 项目页：项目卡片列表（标签筛选）→ 项目详情（子行动挂载、新增子行动、降级回炉）。
class ProjectsPage extends StatefulWidget {
  final AppDatabase db;
  final void Function(String itemId) onOpenDetail;

  const ProjectsPage({super.key, required this.db, required this.onOpenDetail});

  @override
  State<ProjectsPage> createState() => _ProjectsPageState();
}

class _ProjectsPageState extends State<ProjectsPage> {
  late final TransitionService _ts = TransitionService(widget.db);
  String? _openProjectID;
  final _newChild = TextEditingController();

  /// 标签筛选（projects.md project-tags）：选中标签 + 组展开结果。
  String? _tagFilterID;
  Set<String>? _resolvedTagIDs;

  @override
  void dispose() {
    _newChild.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_openProjectID != null) return _projectDetail(_openProjectID!);
    return _projectList();
  }

  Widget _projectList() {
    final theme = ShadTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Text('项目', style: theme.textTheme.h2),
              const Spacer(),
              ShadButton.secondary(
                key: const Key('newProject'),
                leading: const Icon(LucideIcons.plus, size: 16),
                onPressed: _createProject,
                child: const Text('新建项目'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TagFilterRow(
            db: widget.db,
            keyPrefix: 'projTagFilter',
            selectedTagID: _tagFilterID,
            onPick: (id) async {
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
            },
          ),
        ),
        Expanded(
          child: StreamBuilder<List<TaskItem>>(
            stream: _resolvedTagIDs == null
                ? widget.db.watchProjects()
                : widget.db.watchProjectsTagged(_resolvedTagIDs!),
            builder: (context, snapshot) {
              final projects = snapshot.data ?? const <TaskItem>[];
              if (projects.isEmpty) {
                return Center(
                  child: Text('还没有项目', style: theme.textTheme.muted),
                );
              }
              return ListView.separated(
                key: const Key('projectList'),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: projects.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final p = projects[index];
                  return _ProjectCard(
                    project: p,
                    db: widget.db,
                    onTap: () => setState(() => _openProjectID = p.id),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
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

  Widget _projectDetail(String id) {
    final theme = ShadTheme.of(context);
    return StreamBuilder<TaskItem?>(
      stream: widget.db.watchTaskItem(id),
      builder: (context, snapshot) {
        final project = snapshot.data;
        if (project == null) {
          return Center(child: Text('项目已不存在', style: theme.textTheme.muted));
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: ShadButton.ghost(
                key: const Key('backToProjects'),
                leading: const Icon(LucideIcons.arrowLeft, size: 16),
                onPressed: () => setState(() => _openProjectID = null),
                child: const Text('返回项目'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(project.title, style: theme.textTheme.h3),
                  if (project.note != null && project.note!.isNotEmpty)
                    Text(project.note!, style: theme.textTheme.muted),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<List<TaskItem>>(
                stream: widget.db.watchChildren(id),
                builder: (context, snap) {
                  final children = snap.data ?? const <TaskItem>[];
                  if (children.isEmpty) {
                    return Center(
                      child: Text('还没有子行动', style: theme.textTheme.muted),
                    );
                  }
                  return ListView.separated(
                    key: const Key('projectChildren'),
                    itemCount: children.length,
                    separatorBuilder: (_, _) => ShadSeparator.horizontal(
                      color: theme.colorScheme.border,
                    ),
                    itemBuilder: (context, index) {
                      final child = children[index];
                      return ItemTile(
                        item: child,
                        onTap: () => widget.onOpenDetail(child.id),
                        onComplete: () => _completeWithArchivePolicy(child.id),
                      );
                    },
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 200,
                    child: ShadInput(
                      key: const Key('newChildInput'),
                      controller: _newChild,
                      placeholder: const Text('新增子行动标题'),
                    ),
                  ),
                  ShadButton(
                    key: const Key('addChild'),
                    onPressed: _addChild,
                    child: const Text('添加子行动'),
                  ),
                  ShadButton.ghost(
                    key: const Key('demoteProject'),
                    onPressed: () async {
                      await _ts.toInbox(project.id);
                      if (mounted) setState(() => _openProjectID = null);
                    },
                    child: const Text('降级到收件箱'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  /// 与行动页同一归档策略：自动模式下 completed 直达 archived。
  Future<void> _completeWithArchivePolicy(String id) async {
    final done = await _ts.complete(id);
    final mode = await widget.db.metaGet('archiveMode');
    if (done.status == Status.completed && mode != 'manual') {
      await _ts.archive(id);
    }
  }

  Future<void> _addChild() async {
    final title = _newChild.text.trim();
    if (title.isEmpty || _openProjectID == null) return;
    await widget.db.createItem(
      kind: Kind.action,
      title: title,
      parentID: _openProjectID,
    );
    _newChild.clear();
  }
}

class _ProjectCard extends StatelessWidget {
  final TaskItem project;
  final AppDatabase db;
  final VoidCallback onTap;

  const _ProjectCard({required this.project, required this.db, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ShadCard(
        key: Key('project-card-${project.id}'),
        title: Row(
          children: [
            Expanded(child: Text(project.title, style: theme.textTheme.h4)),
            StreamBuilder<List<TaskItem>>(
              stream: db.watchChildren(project.id),
              builder: (context, snap) {
                return ShadBadge.secondary(
                  child: Text('${(snap.data ?? const []).length} 行动'),
                );
              },
            ),
          ],
        ),
        description: project.note == null || project.note!.isEmpty
            ? null
            : Text(project.note!, style: theme.textTheme.muted),
        child: const SizedBox.shrink(),
      ),
    );
  }
}
