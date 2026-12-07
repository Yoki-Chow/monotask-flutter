import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/app_clock.dart';
import '../../domain/transition.dart';
import '../shared/controls.dart';
import '../tokens.dart';

/// 引导问题链步骤（07-判断引导 7 页 / judge.md guide-mode）。
enum GuideStep { qAction, qNotAction, qMulti, qNext, exec, delay }

extension GuideStepBack on GuideStep {
  /// 除第一问外可返回上一级（judge.md）。
  GuideStep? get back => switch (this) {
        GuideStep.qAction => null,
        GuideStep.qNotAction => GuideStep.qAction,
        GuideStep.qMulti => GuideStep.qAction,
        GuideStep.qNext => GuideStep.qMulti,
        GuideStep.exec => GuideStep.qNext,
        GuideStep.delay => GuideStep.qNext,
      };

  /// 顶栏副标题（07 各页 556,100/164；问数逐页对齐设计稿）。
  String get stageLabel => switch (this) {
        GuideStep.qAction => '第 1 问 · 共 2 问',
        GuideStep.qNotAction => '第 2 问 · 共 2 问',
        GuideStep.qMulti => '第 2 问 · 共 2 问',
        GuideStep.qNext => '第 3 问 · 共 3 问',
        GuideStep.exec => '第 3 问 · 立即执行',
        GuideStep.delay => '第 3 问 · 延迟执行',
      };

  /// 步骤点旁的面包屑（07 各页 446/422/458/494,190/254 fs=11.5）。
  String get breadcrumb => switch (this) {
        GuideStep.qAction => '问题链 · 逐卡引导',
        GuideStep.qNotAction => '不需要行动 → 需要归入什么？',
        GuideStep.qMulti => '需要行动 → 需要多步骤完成吗？',
        GuideStep.qNext => '单步骤 → 接下来该？',
        GuideStep.exec => '单步骤 → 立即执行',
        GuideStep.delay => '单步骤 → 延迟执行',
      };
}

enum _DotState { done, current, future }

extension _GuideStepDots on GuideStep {
  /// 步骤点序列（07 各页 340/376/412/448,190/254 22x22）：已走过的绿色实底、
  /// 当前蓝色实底带序号、第一问再补一个描边未来点；执行 / 延迟页算第 4 站。
  List<_DotState> get dots => switch (this) {
        GuideStep.qAction => [_DotState.current, _DotState.future],
        GuideStep.qNotAction ||
        GuideStep.qMulti => [_DotState.done, _DotState.current],
        GuideStep.qNext => [
          _DotState.done,
          _DotState.done,
          _DotState.current,
        ],
        GuideStep.exec || GuideStep.delay => [
          _DotState.done,
          _DotState.done,
          _DotState.done,
          _DotState.current,
        ],
      };
}

/// 选项条目：两问的大卡（icon）与三分支的 tile 卡（tileColorKey + tileIcon）共用。
typedef _GuideOption = ({
  Key key,
  IconData icon,
  String? tileColorKey,
  String label,
  String desc,
  bool danger,
  VoidCallback onTap,
});

/// 引导模式逐卡分支选择器（07-判断引导 7 页）：步骤点 + 面包屑、问题、
/// 大选项卡 / 行选项；卡底固定 返回上一级 +（执行 / 延迟页）完成说明与主按钮。
/// 跳过在顶栏（judgeSkip），撤回沿用顶栏（judgeUndo）。
/// 必须由 JudgePage 以 `Key('guide-<item.id>')` 挂载：换卡 / 撤回时 key 变化
/// 重建 State，步骤状态与执行页倒计时随之重置释放。
class GuideFlow extends StatefulWidget {
  final List<TaskItem> projects;
  final ValueChanged<ClassifyTarget> onClassify;
  final void Function({String? projectID}) onClassifyAndComplete;

  /// 步骤变化回调（供顶栏副标题「第 N 问 · 共 M 问」跟随）。
  final ValueChanged<GuideStep>? onStageChanged;

  const GuideFlow({
    super.key,
    required this.projects,
    required this.onClassify,
    required this.onClassifyAndComplete,
    this.onStageChanged,
  });

  @override
  State<GuideFlow> createState() => _GuideFlowState();
}

class _GuideFlowState extends State<GuideFlow> {
  GuideStep _step = GuideStep.qAction;
  int _execRemaining = 120; // 2 分钟倒计时：tick 计数，fake async 下 pump 可推进
  Timer? _execTimer;
  String? _execProject; // 执行页关联的已有项目（完成前可挂，不能新建）
  int? _delayDate; // 延迟页所选日期（当天 09:00 毫秒）
  String? _delayProject; // 延迟页挂靠的已有项目
  bool _delayNewProject = false; // 延迟页「新建为项目」（提交时忽略日期）

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onStageChanged?.call(_step);
    });
  }

  @override
  void dispose() {
    _execTimer?.cancel();
    super.dispose();
  }

  void _go(GuideStep next) {
    _execTimer?.cancel(); // 离开执行页必停表；进入执行页下方重启
    _execTimer = null;
    setState(() {
      _step = next;
      if (next == GuideStep.exec) {
        _execRemaining = 120;
        _execProject = null;
      }
    });
    widget.onStageChanged?.call(next);
    if (next == GuideStep.exec) {
      _execTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _execRemaining <= 0) return;
        setState(() => _execRemaining--);
      });
    }
  }

  /// 当天 09:00 惯例沿详情页「设为今天」约定（detail_pane）。
  int _dayAt9(int addDays) {
    final n = appNow();
    return DateTime(n.year, n.month, n.day + addDays, 9).millisecondsSinceEpoch;
  }

  /// 下周一 09:00（07-延迟执行 快捷日期第三项）。
  int _nextMondayAt9() {
    final n = appNow();
    final add = (DateTime.monday - n.weekday) % 7;
    return _dayAt9(add == 0 ? 7 : add);
  }

  void _delayDone() {
    if (_delayNewProject) {
      widget.onClassify(const ToNewProject()); // 项目不带日程：日期忽略
    } else if (_delayProject != null) {
      widget.onClassify(
        ToProjectAction(_delayProject!, scheduledAt: _delayDate),
      );
    } else {
      widget.onClassify(ToAction(scheduledAt: _delayDate));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final back = _step.back;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            key: const Key('judge-guide'),
            padding: const EdgeInsets.fromLTRB(
              AppTokens.pagePaddingHorizontal,
              AppTokens.space4 + 4,
              AppTokens.pagePaddingHorizontal,
              AppTokens.space4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _stepper(theme, _step),
                const SizedBox(height: 16),
                switch (_step) {
                  GuideStep.qAction => _questionTwo(theme, '这是什么？需要采取行动吗？', (
                      key: const Key('guideQ1Action'),
                      icon: LucideIcons.zap,
                      tileColorKey: null,
                      label: '需要行动',
                      desc: '下一问：多步骤还是单步骤？',
                      danger: false,
                      onTap: () => _go(GuideStep.qMulti),
                    ), (
                      key: const Key('guideQ1NoAction'),
                      icon: LucideIcons.circleMinus,
                      tileColorKey: null,
                      label: '不需要行动',
                      desc: '选择分区即过卡',
                      danger: false,
                      onTap: () => _go(GuideStep.qNotAction),
                    )),
                  GuideStep.qNotAction => _questionTiles(theme, '需要归入什么？', [
                      (
                        key: const Key('guideQ1bSomeday'),
                        icon: LucideIcons.sparkles,
                        tileColorKey: 'somedaySoft',
                        label: '将来可能会',
                        desc: '以后再说 · 进入未来可能会盒子',
                        danger: false,
                        onTap: () => widget.onClassify(const ToSomeday()),
                      ),
                      (
                        key: const Key('guideQ1bReference'),
                        icon: LucideIcons.bookOpen,
                        tileColorKey: 'successSoft',
                        label: '参考资料',
                        desc: '无需行动 · 进入参考资料盒子',
                        danger: false,
                        onTap: () => widget.onClassify(const ToReference()),
                      ),
                      (
                        key: const Key('guideQ1bTrash'),
                        icon: LucideIcons.trash,
                        tileColorKey: 'dangerSoft',
                        label: '垃圾箱',
                        desc: '删除 · 进入回收站',
                        danger: true,
                        onTap: () => widget.onClassify(const ToTrash()),
                      ),
                    ]),
                  GuideStep.qMulti => _questionTwo(theme, '它需要多个步骤吗？', (
                      key: const Key('guideQ2Multi'),
                      icon: LucideIcons.folder,
                      tileColorKey: null,
                      label: '多步骤',
                      desc: '卡片本身转为新项目（标题即项目名），选择即提交过卡',
                      danger: false,
                      onTap: () => widget.onClassify(const ToNewProject()),
                    ), (
                      key: const Key('guideQ2Single'),
                      icon: LucideIcons.arrowRight,
                      tileColorKey: null,
                      label: '单步骤',
                      desc: '进入第三问：立即执行 / 延迟执行 / 指派他人执行',
                      danger: false,
                      onTap: () => _go(GuideStep.qNext),
                    )),
                  GuideStep.qNext => _questionTiles(theme, '接下来该？', [
                      (
                        key: const Key('guideQ3Now'),
                        icon: LucideIcons.timer,
                        tileColorKey: 'accentSoft',
                        label: '立即执行',
                        desc: '两分钟倒计时提示 · 完成手动',
                        danger: false,
                        onTap: () => _go(GuideStep.exec),
                      ),
                      (
                        key: const Key('guideQ3Delay'),
                        icon: LucideIcons.calendarClock,
                        tileColorKey: 'successSoft',
                        label: '延迟执行',
                        desc: '选日期 · 可关联项目',
                        danger: false,
                        onTap: () => _go(GuideStep.delay),
                      ),
                      (
                        key: const Key('guideQ3Delegate'),
                        icon: LucideIcons.users,
                        tileColorKey: 'surfaceHigh',
                        label: '指派他人执行',
                        desc: '归入等待盒子 · 选择即提交',
                        danger: false,
                        onTap: () => widget.onClassify(const ToWaiting()),
                      ),
                    ]),
                  GuideStep.exec => _execPage(theme),
                  GuideStep.delay => _delayPage(theme),
                },
              ],
            ),
          ),
        ),
        // 卡底固定行（07 各页 340/1008/1352,844/908 36 高）：左 返回上一级，
        // 执行 / 延迟页右侧完成说明 + 主按钮「完成」。
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppTokens.pagePaddingHorizontal,
            AppTokens.space3,
            AppTokens.pagePaddingHorizontal,
            0,
          ),
          child: Row(
            children: [
              TopBarButton(
                keyName: 'guideBack',
                label: back == null ? '返回' : '返回上一级',
                icon: LucideIcons.undo2,
                height: 36,
                // 第一问无上一级：按钮置灰（07 第一问 340,844 jg_dis 白覆层）。
                onTap: back == null ? null : () => _go(back),
              ),
              const Spacer(),
              if (_step == GuideStep.exec) ...[
                _footerNote(theme, '完成 = 归类为行动并完成'),
                const SizedBox(width: 12),
                TopBarButton(
                  keyName: 'guideExecDone',
                  label: '完成',
                  style: TopBarButtonStyle.primary,
                  height: 36,
                  onTap: () =>
                      widget.onClassifyAndComplete(projectID: _execProject),
                ),
              ],
              if (_step == GuideStep.delay) ...[
                _footerNote(theme, '完成 = 提交：按日期与关联落库'),
                const SizedBox(width: 12),
                TopBarButton(
                  keyName: 'guideDelayDone',
                  label: '完成',
                  style: TopBarButtonStyle.primary,
                  height: 36,
                  onTap: _delayDone,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _footerNote(ShadThemeData theme, String text) {
    return Text(
      text,
      style: theme.textTheme.custom['caption']!.copyWith(
        color: theme.colorScheme.mutedForeground,
      ),
    );
  }

  /// 步骤点 + 面包屑（07 340..494,190/254；点间距 14 连接线 14x2 #E9EAEE）。
  Widget _stepper(ShadThemeData theme, GuideStep step) {
    final colors = theme.colorScheme;
    final caption = theme.textTheme.custom['caption']!;
    return Row(
      children: [
        for (final (i, dot) in step.dots.indexed) ...[
          if (i > 0) ...[
            Container(width: 14, height: 2, color: colors.border),
            const SizedBox(width: 4),
          ],
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: dot == _DotState.future
                  ? null
                  : dot == _DotState.done
                      ? colors.custom['success']
                      : colors.primary,
              border: dot == _DotState.future
                  ? Border.all(color: colors.custom['borderStrong']!)
                  : null,
            ),
            child: Text(
              '${i + 1}',
              style: caption.copyWith(
                color: dot == _DotState.current
                    ? colors.primaryForeground
                    : dot == _DotState.done
                        ? colors.custom['success']!
                        : colors.custom['textFaint'],
              ),
            ),
          ),
          if (i < step.dots.length - 1) const SizedBox(width: 4),
        ],
        const SizedBox(width: 12),
        Text(
          step.breadcrumb,
          style: caption.copyWith(color: colors.custom['textFaint']),
        ),
      ],
    );
  }

  Widget _question(ShadThemeData theme, String text) {
    return Text(
      text,
      style: theme.textTheme.h3.copyWith(color: theme.colorScheme.foreground),
    );
  }

  /// 问题 + 两张并排大选项卡（07 第一问 / 第二问 340/889,376/388 535x104）。
  Widget _questionTwo(
    ShadThemeData theme,
    String text,
    _GuideOption a,
    _GuideOption b,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _question(theme, text),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(child: _BigOptionCard(option: a)),
            const SizedBox(width: 14),
            Expanded(child: _BigOptionCard(option: b)),
          ],
        ),
      ],
    );
  }

  /// 问题 + 三张 tile 选项卡（07 不需要行动 / 第三问 352x120 或 1084x56）。
  Widget _questionTiles(
    ShadThemeData theme,
    String text,
    List<_GuideOption> options,
  ) {
    // 第三问是 56 高的整行选项（07-第三问 340,392 1084x56），其余是 tile 卡。
    final rows = _step == GuideStep.qNext;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _question(theme, text),
        const SizedBox(height: 20),
        if (rows)
          Column(
            children: [
              for (final (i, o) in options.indexed) ...[
                if (i > 0) const SizedBox(height: 8),
                _RowOption(option: o),
              ],
            ],
          )
        else
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [for (final o in options) _TileOption(option: o)],
          ),
      ],
    );
  }

  /// 执行页（07-立即执行）：两分钟倒计时纯提示（超时零副作用，完成永远手动）；
  /// 完成前可关联已有项目（不能新建）；执行期间条目未落库。
  Widget _execPage(ShadThemeData theme) {
    final colors = theme.colorScheme;
    final remaining = _execRemaining;
    TaskItem? linked;
    for (final p in widget.projects) {
      if (p.id == _execProject) linked = p;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('两分钟倒计时', style: theme.textTheme.p),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              key: const Key('guideExecTimer'),
              remaining > 0
                  ? '${(remaining ~/ 60).toString().padLeft(2, '0')}:'
                      '${(remaining % 60).toString().padLeft(2, '0')}'
                  : '时间到',
              style: theme.textTheme.h1.copyWith(
                fontSize: 44,
                height: 1.1,
                color: remaining > 0 ? colors.primary : colors.mutedForeground,
              ),
            ),
            const SizedBox(width: 56),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 320,
                    child: AppProgressBar(value: remaining / 120),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '倒计时仅作提示 · 超时不作任何处理 · 完成始终手动',
                    style: theme.textTheme.custom['caption']!.copyWith(
                      color: colors.mutedForeground,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text('关联到已有项目（完成前可关联，不能新建）', style: theme.textTheme.p),
        const SizedBox(height: 10),
        if (widget.projects.isEmpty)
          Text(
            '暂无已有项目',
            style: theme.textTheme.custom['caption']!.copyWith(
              color: colors.custom['textFaint'],
            ),
          )
        else ...[
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final p in widget.projects)
                _SelectChip(
                  key: Key('guideExecProject-${p.id}'),
                  label: p.title,
                  selected: _execProject == p.id,
                  onTap: () => setState(() {
                    _execProject = _execProject == p.id ? null : p.id;
                  }),
                ),
            ],
          ),
          if (linked != null) ...[
            const SizedBox(height: 6),
            Text(
              '完成后该条挂为「${linked.title}」的已完成子行动',
              style: theme.textTheme.custom['caption']!.copyWith(
                color: colors.mutedForeground,
              ),
            ),
          ],
        ],
      ],
    );
  }

  /// 延迟页（07-延迟执行）：什么时候做（快捷日期 今天 / 明天 / 下周一）？
  /// 与项目有关吗（不关联 / 挂已有 / 新建为项目，tile 卡单选）？
  /// 完成时按组合提交：无项目无日期 = 普通行动；带日期 = 带日程行动；
  /// 挂已有 = 子行动；新建为项目 = 卡片转项目（日期忽略）。
  Widget _delayPage(ShadThemeData theme) {
    final colors = theme.colorScheme;
    final caption = theme.textTheme.custom['caption']!;
    String? dateLabel;
    if (_delayDate != null) {
      final d = DateTime.fromMillisecondsSinceEpoch(_delayDate!);
      const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
      dateLabel =
          '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} '
          '${weekdays[d.weekday - 1]}';
    }
    Widget quickChip(Key key, String label, int value) {
      final selected = _delayDate == value;
      return GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() {
          _delayDate = selected ? null : value;
        }),
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? colors.accent : colors.custom['surfaceHigh'],
            border: Border.all(
              color: selected
                  ? colors.custom['accentBorder']!
                  : colors.custom['borderStrong']!,
            ),
            borderRadius: const BorderRadius.all(
              Radius.circular(AppTokens.radiusControl),
            ),
          ),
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

    final projectCards = [
      (
        key: const Key('guideDelayNoProject'),
        icon: LucideIcons.unlink,
        tileColorKey: 'surfaceHigh',
        label: '不关联 · 独立行动',
        desc: '完成 = 普通行动（或按所选日期带日程）',
        danger: false,
        onTap: () => setState(() {
          _delayProject = null;
          _delayNewProject = false;
        }),
      ),
      for (final p in widget.projects)
        (
          key: Key('guideDelayProject-${p.id}'),
          icon: LucideIcons.link2,
          tileColorKey: 'accentSoft',
          label: '挂已有项目 · ${p.title}',
          desc: '完成 = 挂为其子行动',
          danger: false,
          onTap: () => setState(() {
            _delayProject = p.id;
            _delayNewProject = false;
          }),
        ),
      (
        key: const Key('guideDelayNewProject'),
        icon: LucideIcons.folderPlus,
        tileColorKey: 'somedaySoft',
        label: '新建为项目',
        desc: '完成 = 卡片转为新项目（标题即项目名）',
        danger: false,
        onTap: () => setState(() {
          _delayNewProject = true;
          _delayProject = null;
        }),
      ),
    ];
    bool selected(_GuideOption o) {
      final k = o.key;
      if (k == const ValueKey('guideDelayNoProject')) {
        return _delayProject == null && !_delayNewProject;
      }
      if (k == const ValueKey('guideDelayNewProject')) return _delayNewProject;
      if (_delayProject == null) return false;
      return k == ValueKey('guideDelayProject-$_delayProject');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('什么时候做？与项目有关吗？', style: theme.textTheme.h3.copyWith(
          color: colors.foreground,
        )),
        const SizedBox(height: 18),
        Text('什么时候做？', style: theme.textTheme.p),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              width: 220,
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(
                color: colors.custom['surfaceHigh'],
                border: Border.all(color: colors.input),
                borderRadius: const BorderRadius.all(
                  Radius.circular(AppTokens.radiusContainer),
                ),
              ),
              child: Text(
                dateLabel ?? '未选日期',
                style: theme.textTheme.small.copyWith(
                  color: dateLabel == null
                      ? colors.mutedForeground
                      : colors.primary,
                ),
              ),
            ),
            quickChip(const Key('guideDelayToday'), '今天', _dayAt9(0)),
            quickChip(const Key('guideDelayTomorrow'), '明天', _dayAt9(1)),
            quickChip(
              const Key('guideDelayNextMonday'),
              '下周一',
              _nextMondayAt9(),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '不选日期直接完成 = 无日程普通行动；选择日期 = 带日程行动',
          style: caption.copyWith(color: colors.mutedForeground),
        ),
        const SizedBox(height: 18),
        Text('与项目有关吗？', style: theme.textTheme.p),
        const SizedBox(height: 10),
        Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            for (final o in projectCards)
              _TileOption(option: o, selected: selected(o)),
          ],
        ),
      ],
    );
  }
}

/// 两问大选项卡（07 第一问 / 第二问 535x104）：白底 stroke #E3E3E9，
/// hover = accentSoft 底 + accentBorder 描边（设计稿蓝色卡为 hover / 选中展示态）。
class _BigOptionCard extends StatefulWidget {
  final _GuideOption option;

  const _BigOptionCard({required this.option});

  @override
  State<_BigOptionCard> createState() => _BigOptionCardState();
}

class _BigOptionCardState extends State<_BigOptionCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final o = widget.option;
    final fg = o.danger ? colors.destructive : colors.foreground;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        key: o.key,
        behavior: HitTestBehavior.opaque,
        onTap: o.onTap,
        child: Container(
          height: 104,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _hovered ? colors.accent : colors.background,
            border: Border.all(
              color: _hovered
                  ? colors.custom['accentBorder']!
                  : colors.input,
            ),
            borderRadius: const BorderRadius.all(
              Radius.circular(AppTokens.radiusContainer),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    o.icon,
                    size: 18,
                    color: o.danger
                        ? colors.destructive
                        : (_hovered ? colors.primary : colors.mutedForeground),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    o.label,
                    style: theme.textTheme.small.copyWith(color: fg),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                o.desc,
                maxLines: 2,
                style: theme.textTheme.custom['caption']!.copyWith(
                  color: colors.mutedForeground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 三分支 tile 卡（07 不需要行动 / 延迟页项目区 352x120）：
/// tile 36x36 分区色 + 图标 18、标题 14、说明 12；selected = accentSoft + accentBorder。
class _TileOption extends StatefulWidget {
  final _GuideOption option;
  final bool selected;

  const _TileOption({required this.option, this.selected = false});

  @override
  State<_TileOption> createState() => _TileOptionState();
}

class _TileOptionState extends State<_TileOption> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final o = widget.option;
    final emphasized = widget.selected || _hovered;
    final fg = o.danger ? colors.destructive : colors.foreground;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        key: o.key,
        behavior: HitTestBehavior.opaque,
        onTap: o.onTap,
        child: Container(
          width: 352,
          height: 120,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: emphasized ? colors.accent : colors.background,
            border: Border.all(
              color: emphasized
                  ? colors.custom['accentBorder']!
                  : colors.input,
            ),
            borderRadius: const BorderRadius.all(
              Radius.circular(AppTokens.radiusContainer),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.custom[o.tileColorKey!],
                  borderRadius: const BorderRadius.all(
                    Radius.circular(AppTokens.radiusContainer),
                  ),
                ),
                child: Icon(
                  o.icon,
                  size: 18,
                  color: o.danger ? colors.destructive : colors.mutedForeground,
                ),
              ),
              const Spacer(),
              Text(o.label, style: theme.textTheme.small.copyWith(color: fg)),
              const SizedBox(height: 4),
              Text(
                o.desc,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.custom['caption']!.copyWith(
                  color: colors.mutedForeground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 第三问整行选项（07-第三问 1084x56）：tile 32x32 分区色 + 标题 14.5 + 说明 12。
class _RowOption extends StatefulWidget {
  final _GuideOption option;

  const _RowOption({required this.option});

  @override
  State<_RowOption> createState() => _RowOptionState();
}

class _RowOptionState extends State<_RowOption> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    final o = widget.option;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        key: o.key,
        behavior: HitTestBehavior.opaque,
        onTap: o.onTap,
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: _hovered ? colors.custom['surfaceLow'] : colors.background,
            border: Border.all(color: colors.input),
            borderRadius: const BorderRadius.all(
              Radius.circular(AppTokens.radiusContainer),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.custom[o.tileColorKey!],
                  borderRadius: const BorderRadius.all(
                    Radius.circular(AppTokens.radiusControl),
                  ),
                ),
                child: Icon(o.icon, size: 16, color: colors.mutedForeground),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      o.label,
                      style: theme.textTheme.small.copyWith(
                        color: o.danger ? colors.destructive : colors.foreground,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      o.desc,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.custom['caption']!.copyWith(
                        color: colors.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 选中态 chip（07-立即执行 项目关联 300x36 / 延迟页日期框 220x36）。
class _SelectChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SelectChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final colors = theme.colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? colors.accent : colors.custom['surfaceHigh'],
          border: Border.all(
            color: selected
                ? colors.custom['accentBorder']!
                : colors.input,
          ),
          borderRadius: const BorderRadius.all(
            Radius.circular(AppTokens.radiusContainer),
          ),
        ),
        child: Text(
          label,
          style: theme.textTheme.small.copyWith(
            color: selected ? colors.primary : colors.foreground,
          ),
        ),
      ),
    );
  }
}
