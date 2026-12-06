import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/app_clock.dart';
import '../../domain/enums.dart';
import '../../domain/review_cycle.dart';
import '../../domain/transition.dart';
import '../actions/action_row.dart' show ActionRow;
import '../shared/controls.dart';
import '../shared/page_header.dart';
import '../shared/states.dart';
import '../tokens.dart';

/// 回顾分节（09-回顾 四节）。
enum _ReviewSection { today, waiting, projects, someday }

/// 回顾页（09-回顾 3 页 / review.md）：周期与上次时间在标题下，四节翻阅
/// （今日行动 / 等待中 / 项目进度 / 未来可能会 · 一键升级），完成回顾出摘要。
/// 自定义范围为占位（review.md：具体形态 MVP 后制定）。
class ReviewPage extends StatefulWidget {
  final AppDatabase db;
  final VoidCallback onExit;

  const ReviewPage({super.key, required this.db, required this.onExit});

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  late final TransitionService _ts = TransitionService(widget.db);
  static const _lastReviewKey = 'reviewLastAt';
  static const _cycleKey = 'reviewCycleDays';

  final _visited = <_ReviewSection>{};
  int _upgraded = 0;
  int _completed = 0;
  bool _done = false;
  int _cycleDays = 7;
  int? _lastReviewAt;
  bool _customScope = false;

  @override
  void initState() {
    super.initState();
    _loadMeta();
  }

  Future<void> _loadMeta() async {
    final cycle = int.tryParse(await widget.db.metaGet(_cycleKey) ?? '');
    final last = int.tryParse(await widget.db.metaGet(_lastReviewKey) ?? '');
    if (!mounted) return;
    setState(() {
      if (cycle != null && cycle > 0) _cycleDays = cycle;
      _lastReviewAt = last;
    });
  }

  String get _cycleLine {
    final cadence = reviewCadenceLabel(_cycleDays);
    if (_lastReviewAt == null) return '$cadence · 从未回顾';
    final days = daysSinceReview(_lastReviewAt!, appNow());
    return '$cadence · 上次 $days 天前';
  }

  /// 下次回顾时间（05 p00 / 09 p01：周期到点）。
  String get _nextReviewLine {
    final base = _lastReviewAt != null
        ? DateTime.fromMillisecondsSinceEpoch(_lastReviewAt!)
        : appNow();
    final next = DateTime(base.year, base.month, base.day + _cycleDays, 9);
    const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    final thisYear = appNow().year;
    final date = next.year == thisYear
        ? '${next.month}-${next.day.toString().padLeft(2, '0')}'
        : '${next.year}-${next.month}-${next.day.toString().padLeft(2, '0')}';
    return '$date ${weekdays[next.weekday - 1]} 09:00';
  }

  Future<void> _finish() async {
    final now = appNow().millisecondsSinceEpoch;
    await widget.db.metaSet(_lastReviewKey, '$now');
    // 下次回顾时间物化进 local_meta（review.md「到期提醒通知」：与显示的
    // 「下次回顾」同一个值 = 上次回顾日期 + 周期天数的 09:00）。
    final next = nextReviewAt(now, _cycleDays);
    if (next != null) {
      await widget.db.metaSet('reviewNextAt', '${next.millisecondsSinceEpoch}');
    }
    if (!mounted) return;
    setState(() {
      _done = true;
      _lastReviewAt = now;
    });
  }

  /// 与行动页同一归档策略（完成即自动归档模式下完成即出列）。
  Future<void> _completeToday(TaskItem item) async {
    final done = await _ts.complete(item.id);
    final mode = await widget.db.metaGet('archiveMode');
    if (done.status == Status.completed && mode != 'manual') {
      await _ts.archive(item.id);
    }
    if (mounted) setState(() => _completed++);
  }

  Future<void> _upgradeTo(TaskItem item, bool toAction) async {
    await _ts.toInbox(item.id);
    await _ts.classify(item.id, toAction ? const ToAction() : const ToNewProject());
    if (mounted) setState(() => _upgraded++);
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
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
            title: '回顾',
            onBack: widget.onExit,
            trailing: [
              SegmentedControl<String>(
                keyPrefix: 'reviewScope',
                segments: const [
                  ('all', '全部盒子'),
                  ('custom', '自定义'),
                ],
                value: _customScope ? 'custom' : 'all',
                onChanged: (v) => setState(() => _customScope = v == 'custom'),
              ),
              const SizedBox(width: AppTokens.space3),
              StreamBuilder<List<TaskItem>>(
                stream: widget.db.watchSomeday(),
                builder: (context, somedaySnap) {
                  final hasSomeday =
                      (somedaySnap.data ?? const <TaskItem>[]).isNotEmpty;
                  return StreamBuilder<List<TaskItem>>(
                    stream: widget.db.watchActions(),
                    builder: (context, actionsSnap) {
                      final hasToday = _todayActions(actionsSnap.data).isNotEmpty;
                      return StreamBuilder<List<TaskItem>>(
                        stream: widget.db.watchWaiting(),
                        builder: (context, waitingSnap) {
                          final hasWaiting =
                              (waitingSnap.data ?? const <TaskItem>[]).isNotEmpty;
                          return StreamBuilder<List<TaskItem>>(
                            stream: widget.db.watchProjects(),
                            builder: (context, projectsSnap) {
                              final hasProjects = (projectsSnap.data ??
                                      const <TaskItem>[])
                                  .isNotEmpty;
                              final hasContent = hasSomeday ||
                                  hasToday ||
                                  hasWaiting ||
                                  hasProjects;
                              return TopBarButton(
                                keyName: 'finishReview',
                                label: _done ? '已完成回顾' : '完成回顾',
                                style: TopBarButtonStyle.primary,
                                onTap: _done || !hasContent ? null : _finish,
                              );
                            },
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _cycleLine,
            style: theme.textTheme.custom['caption']!.copyWith(
              color: colors.mutedForeground,
            ),
          ),
          if (_customScope) ...[
            const SizedBox(height: 4),
            Text(
              '自定义回顾范围为占位（review.md：具体形态 MVP 后制定），当前仍翻阅全部盒子',
              style: theme.textTheme.custom['caption']!.copyWith(
                color: colors.custom['textFaint'],
              ),
            ),
          ],
          const SizedBox(height: AppTokens.space3),
          if (_done)
            Expanded(child: _doneView(theme))
          else
            Expanded(child: _sections(theme)),
          const SizedBox(height: AppTokens.pagePaddingHorizontal),
        ],
      ),
    );
  }

  List<TaskItem> _todayActions(List<TaskItem>? actions) {
    if (actions == null) return const <TaskItem>[];
    final now = appNow();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    return actions
        .where(
          (a) =>
              a.scheduledAt != null &&
              a.scheduledAt! >= today.millisecondsSinceEpoch &&
              a.scheduledAt! < tomorrow.millisecondsSinceEpoch,
        )
        .toList();
  }

  /// 四节翻阅（09 p00 336..1424,182..736）：节头可点标记翻阅，进度 N / 4。
  Widget _sections(ShadThemeData theme) {
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          key: const Key('review-progress'),
          '本次已翻阅 ${_visited.length} / 4 节',
          style: theme.textTheme.custom['caption']!.copyWith(
            color: colors.mutedForeground,
          ),
        ),
        const SizedBox(height: AppTokens.space3),
        Expanded(
          child: Container(
            key: const Key('review-card'),
            decoration: _cardDecoration(theme),
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: StreamBuilder<List<TaskItem>>(
              stream: widget.db.watchActions(),
              builder: (context, actionsSnap) {
                final today = _todayActions(actionsSnap.data);
                return StreamBuilder<List<TaskItem>>(
                  stream: widget.db.watchWaiting(),
                  builder: (context, waitingSnap) {
                    final waiting = waitingSnap.data ?? const <TaskItem>[];
                    return StreamBuilder<List<TaskItem>>(
                      stream: widget.db.watchSomeday(),
                      builder: (context, somedaySnap) {
                        final someday = somedaySnap.data ?? const <TaskItem>[];
                        return StreamBuilder<List<TaskItem>>(
                          stream: widget.db.watchProjects(),
                          builder: (context, projectsSnap) {
                            final projects =
                                projectsSnap.data ?? const <TaskItem>[];
                            final empty = today.isEmpty &&
                                waiting.isEmpty &&
                                someday.isEmpty &&
                                projects.isEmpty;
                            if (empty) {
                              return const Center(
                                child: EmptyState(
                                  icon: LucideIcons.calendarCheck,
                                  title: '各盒子暂无内容可回顾',
                                  description: '先通过收集与判断积累行动，回顾才有对象',
                                ),
                              );
                            }
                            return SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _section(
                                    theme,
                                    _ReviewSection.today,
                                    '今日行动',
                                    today.isEmpty
                                        ? [const _EmptyLine('今天没有安排行动')]
                                        : [
                                            for (final a in today)
                                              _TodayRow(
                                                item: a,
                                                onComplete: () =>
                                                    _completeToday(a),
                                              ),
                                          ],
                                  ),
                                  _section(
                                    theme,
                                    _ReviewSection.waiting,
                                    '等待中',
                                    waiting.isEmpty
                                        ? [const _EmptyLine('等待盒子是空的')]
                                        : [
                                            for (final w in waiting)
                                              _SimpleRow(
                                                title: w.title,
                                                trailing:
                                                    ActionRow.waitingLabel(w),
                                                trailingColor: colors
                                                    .custom['warning'],
                                              ),
                                          ],
                                  ),
                                  _projectsSection(theme, projects),
                                  _somedaySection(theme, someday),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  /// 项目进度节（09 p00 362,495）：「装修书房 · 5/9 · 预计 11-30」行。
  Widget _projectsSection(ShadThemeData theme, List<TaskItem> projects) {
    return StreamBuilder<Map<String, ({int done, int total})>>(
      stream: widget.db.watchProjectChildCounts(),
      builder: (context, countsSnap) {
        final counts =
            countsSnap.data ?? const <String, ({int done, int total})>{};
        final children = projects.isEmpty
            ? <Widget>[const _EmptyLine('没有进行中的项目')]
            : [
                for (final p in projects)
                  _SimpleRow(
                    title:
                        '${p.title} · ${counts[p.id]?.done ?? 0}/${counts[p.id]?.total ?? 0}'
                        '${p.scheduledAt != null ? ' · 预计 ${_shortDate(p.scheduledAt!)}' : ''}',
                  ),
              ];
        return _section(theme, _ReviewSection.projects, '项目进度', children);
      },
    );
  }

  Widget _section(
    ShadThemeData theme,
    _ReviewSection section,
    String title,
    List<Widget> children,
  ) {
    final colors = theme.colorScheme;
    final visited = _visited.contains(section);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() {
        visited ? _visited.remove(section) : _visited.add(section);
      }),
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppTokens.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  title,
                  style: theme.textTheme.p.copyWith(
                    color: visited ? colors.primary : colors.foreground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  visited ? LucideIcons.check : LucideIcons.chevronDown,
                  size: 13,
                  color: visited
                      ? colors.primary
                      : colors.custom['textFaint'],
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }

  /// 未来可能会 · 一键升级节（09 p00 362,625）：
  /// 升级为行动 / 升级为项目 / 回炉 三个出口（review.md bulk-ops）。
  Widget _somedaySection(ShadThemeData theme, List<TaskItem> someday) {
    final children = someday.isEmpty
        ? <Widget>[const _EmptyLine('未来可能会是空的')]
        : [
            for (final s in someday)
              _SomedayRow(
                item: s,
                onUpgradeToAction: () => _upgradeTo(s, true),
                onUpgradeToProject: () => _upgradeTo(s, false),
                onRecycle: () => _ts.toInbox(s.id),
              ),
          ];
    return _section(
      theme,
      _ReviewSection.someday,
      '未来可能会 · 一键升级',
      children,
    );
  }

  /// 完成页（09 p01 388,296）：success 方块 + 摘要 + 关闭 + 底部说明。
  Widget _doneView(ShadThemeData theme) {
    final colors = theme.colorScheme;
    return Container(
      key: const Key('review-done-card'),
      decoration: _cardDecoration(theme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 32),
          Center(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: colors.custom['successSoft'],
                borderRadius: const BorderRadius.all(
                  Radius.circular(AppTokens.radiusContainer),
                ),
              ),
              child: Center(
                child: Icon(
                  LucideIcons.check,
                  size: 28,
                  color: colors.custom['success'],
                ),
              ),
            ),
          ),
          const SizedBox(height: AppTokens.space3),
          Center(
            child: Text(
              key: const Key('review-done-title'),
              '本次回顾完成',
              style: theme.textTheme.p.copyWith(
                color: colors.foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              key: const Key('review-done-summary'),
              '升级 $_upgraded 条未来可能会 · 完成 $_completed 条今日行动 · 下次回顾 $_nextReviewLine',
              style: theme.textTheme.custom['caption']!.copyWith(
                color: colors.mutedForeground,
              ),
            ),
          ),
          const SizedBox(height: AppTokens.space3),
          Center(
            child: TopBarButton(
              keyName: 'closeReview',
              label: '关闭',
              height: 30,
              onTap: widget.onExit,
            ),
          ),
          const Spacer(),
          Text(
            '所有盒子都已翻阅',
            textAlign: TextAlign.center,
            style: theme.textTheme.p.copyWith(color: colors.foreground),
          ),
          const SizedBox(height: 4),
          Text(
            '回顾周期到点后会再次提醒',
            textAlign: TextAlign.center,
            style: theme.textTheme.custom['caption']!.copyWith(
              color: colors.mutedForeground,
            ),
          ),
          const SizedBox(height: AppTokens.space4 + 4),
        ],
      ),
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

String _shortDate(int millis) {
  final d = DateTime.fromMillisecondsSinceEpoch(millis);
  return '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// 空节的灰字行。
class _EmptyLine extends StatelessWidget {
  final String text;
  const _EmptyLine(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: theme.textTheme.custom['caption']!.copyWith(
          color: theme.colorScheme.custom['textFaint'],
        ),
      ),
    );
  }
}

/// 单行文本（可选行尾说明）。
class _SimpleRow extends StatelessWidget {
  final String title;
  final String? trailing;
  final Color? trailingColor;

  const _SimpleRow({required this.title, this.trailing, this.trailingColor});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.small.copyWith(color: colors.foreground),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 12),
            Text(
              trailing!,
              style: theme.textTheme.custom['caption']!.copyWith(
                color: trailingColor ?? colors.custom['textFaint'],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 今日行动行：完成圈 + 标题 + 时间 chip（09 p00 364,273「回复… · 14:00」）。
class _TodayRow extends StatefulWidget {
  final TaskItem item;
  final VoidCallback onComplete;

  const _TodayRow({required this.item, required this.onComplete});

  @override
  State<_TodayRow> createState() => _TodayRowState();
}

class _TodayRowState extends State<_TodayRow> {
  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final time = widget.item.scheduledAt != null
        ? ActionRow.timeLabel(widget.item.scheduledAt!)
        : '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          GestureDetector(
            key: Key('review-complete-${widget.item.id}'),
            behavior: HitTestBehavior.opaque,
            onTap: widget.onComplete,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: colors.custom['borderStrong']!),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              widget.item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.small.copyWith(color: colors.foreground),
            ),
          ),
          if (time.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(
              time,
              style: theme.textTheme.custom['caption']!.copyWith(
                color: colors.custom['textFaint'],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// someday 行：升级为行动 / 升级为项目 / 回炉 三出口（09 p00 1118..1338,666）。
class _SomedayRow extends StatelessWidget {
  final TaskItem item;
  final VoidCallback onUpgradeToAction;
  final VoidCallback onUpgradeToProject;
  final VoidCallback onRecycle;

  const _SomedayRow({
    required this.item,
    required this.onUpgradeToAction,
    required this.onUpgradeToProject,
    required this.onRecycle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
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
          const SizedBox(width: 12),
          GestureDetector(
            key: Key('review-upgrade-action-${item.id}'),
            behavior: HitTestBehavior.opaque,
            onTap: onUpgradeToAction,
            child: Text(
              '升级为行动',
              style: theme.textTheme.small.copyWith(color: colors.primary),
            ),
          ),
          const SizedBox(width: 12),
          GestureDetector(
            key: Key('review-upgrade-project-${item.id}'),
            behavior: HitTestBehavior.opaque,
            onTap: onUpgradeToProject,
            child: Text(
              '升级为项目',
              style: theme.textTheme.small.copyWith(color: colors.foreground),
            ),
          ),
          const SizedBox(width: 12),
          GestureDetector(
            key: Key('review-recycle-${item.id}'),
            behavior: HitTestBehavior.opaque,
            onTap: onRecycle,
            child: Text(
              '回炉',
              style: theme.textTheme.custom['caption']!.copyWith(
                color: colors.mutedForeground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
