import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/transition.dart';

/// 引导问题链步骤（judge.md guide-mode）。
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
}

/// 引导模式逐卡分支选择器：每步一个问题，终点选择即提交过卡，无独立确认步。
/// 跳过 / 撤回由 JudgeDeck 共享行提供（judgeSkip / judgeUndo，两模式同语义）。
/// 必须由 JudgeDeck 以 `Key('guide-<item.id>')` 挂载：换卡 / 撤回时 key 变化
/// 重建 State，步骤状态与执行页倒计时随之重置释放。
class GuideFlow extends StatefulWidget {
  final List<TaskItem> projects;
  final ValueChanged<ClassifyTarget> onClassify;
  final void Function({String? projectID}) onClassifyAndComplete;

  const GuideFlow({
    super.key,
    required this.projects,
    required this.onClassify,
    required this.onClassifyAndComplete,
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
    if (next == GuideStep.exec) {
      _execTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _execRemaining <= 0) return;
        setState(() => _execRemaining--);
      });
    }
  }

  /// 当天 09:00 惯例沿详情页「设为今天」约定（detail_pane）。
  int _dayAt9(int addDays) {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day + addDays, 9).millisecondsSinceEpoch;
  }

  void _delayDone() {
    if (_delayNewProject) {
      widget.onClassify(const ToNewProject()); // 项目不带日程：日期忽略
    } else if (_delayProject != null) {
      widget.onClassify(ToProjectAction(_delayProject!, scheduledAt: _delayDate));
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
        if (back != null) ...[
          ShadButton.ghost(
            key: const Key('guideBack'),
            leading: const Icon(LucideIcons.undo2, size: 16),
            onPressed: () => _go(back),
            child: const Text('返回上一级'),
          ),
          const SizedBox(height: 8),
        ],
        switch (_step) {
          GuideStep.qAction => _question(
              '这是什么？需要采取行动吗？',
              [
                (
                  key: const Key('guideQ1Action'),
                  label: '需要',
                  onTap: () => _go(GuideStep.qMulti),
                  variant: _Variant.primary,
                ),
                (
                  key: const Key('guideQ1NoAction'),
                  label: '不需要',
                  onTap: () => _go(GuideStep.qNotAction),
                  variant: _Variant.outline,
                ),
              ],
            ),
          GuideStep.qNotAction => _question(
              '需要归入什么？',
              [
                (
                  key: const Key('guideQ1bSomeday'),
                  label: '将来也许会',
                  onTap: () => widget.onClassify(const ToSomeday()),
                  variant: _Variant.outline,
                ),
                (
                  key: const Key('guideQ1bReference'),
                  label: '参考资料',
                  onTap: () => widget.onClassify(const ToReference()),
                  variant: _Variant.outline,
                ),
                (
                  key: const Key('guideQ1bTrash'),
                  label: '垃圾箱',
                  onTap: () => widget.onClassify(const ToTrash()),
                  variant: _Variant.destructive,
                ),
              ],
            ),
          GuideStep.qMulti => _question(
              '下一步行动是什么？需要多步骤完成吗？',
              [
                (
                  key: const Key('guideQ2Multi'),
                  label: '需要多步骤',
                  onTap: () => widget.onClassify(const ToNewProject()),
                  variant: _Variant.primary,
                ),
                (
                  key: const Key('guideQ2Single'),
                  label: '单步骤',
                  onTap: () => _go(GuideStep.qNext),
                  variant: _Variant.outline,
                ),
              ],
            ),
          GuideStep.qNext => _question(
              '接下来该？',
              [
                (
                  key: const Key('guideQ3Now'),
                  label: '立即执行',
                  onTap: () => _go(GuideStep.exec),
                  variant: _Variant.primary,
                ),
                (
                  key: const Key('guideQ3Delay'),
                  label: '延迟执行',
                  onTap: () => _go(GuideStep.delay),
                  variant: _Variant.outline,
                ),
                (
                  key: const Key('guideQ3Delegate'),
                  label: '指派他人执行',
                  onTap: () => widget.onClassify(const ToWaiting()),
                  variant: _Variant.outline,
                ),
              ],
            ),
          GuideStep.exec => _execPage(theme),
          GuideStep.delay => _delayPage(theme),
        },
      ],
    );
  }

  Widget _question(String text, List<({_Variant variant, Key key, String label, VoidCallback onTap})> options) {
    final theme = ShadTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(text, style: theme.textTheme.h3),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final o in options)
              switch (o.variant) {
                _Variant.primary => ShadButton(
                    key: o.key,
                    onPressed: o.onTap,
                    child: Text(o.label),
                  ),
                _Variant.outline => ShadButton.outline(
                    key: o.key,
                    onPressed: o.onTap,
                    child: Text(o.label),
                  ),
                _Variant.destructive => ShadButton.destructive(
                    key: o.key,
                    onPressed: o.onTap,
                    child: Text(o.label),
                  ),
              },
          ],
        ),
      ],
    );
  }

  /// 执行页：两分钟倒计时纯提示（超时零副作用，完成永远手动）；
  /// 完成前可关联已有项目（不能新建）；执行期间条目未落库。
  Widget _execPage(ShadThemeData theme) {
    final remaining = _execRemaining;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          key: const Key('guideExecTimer'),
          remaining > 0
              ? '${(remaining ~/ 60).toString().padLeft(2, '0')}:'
                  '${(remaining % 60).toString().padLeft(2, '0')}'
              : '时间到',
          style: theme.textTheme.h2,
        ),
        const SizedBox(height: 4),
        Text('两分钟倒计时只是提醒，超时不作处理，完成由你决定', style: theme.textTheme.muted),
        if (widget.projects.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('关联到项目（可选，不能新建）', style: theme.textTheme.small),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in widget.projects)
                _execProject == p.id
                    ? ShadButton.secondary(
                        key: Key('guideExecProject-${p.id}'),
                        onPressed: () => setState(() => _execProject = null),
                        child: Text(p.title),
                      )
                    : ShadButton.outline(
                        key: Key('guideExecProject-${p.id}'),
                        onPressed: () => setState(() => _execProject = p.id),
                        child: Text(p.title),
                      ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        ShadButton(
          key: const Key('guideExecDone'),
          onPressed: () => widget.onClassifyAndComplete(projectID: _execProject),
          child: const Text('完成'),
        ),
      ],
    );
  }

  /// 延迟页：什么时候做（日期）？与项目有关吗（挂已有 / 新建为项目）？
  /// 完成时按组合提交：无项目无日期 = 普通行动；带日期 = 带日程行动；
  /// 挂已有 = 子行动；新建为项目 = 卡片转项目（日期忽略）。
  Widget _delayPage(ShadThemeData theme) {
    Widget dateChip(Key key, String label, int addDays) {
      final value = _dayAt9(addDays);
      final selected = _delayDate == value;
      return selected
          ? ShadButton.secondary(
              key: key,
              onPressed: () => setState(() => _delayDate = null),
              child: Text(label),
            )
          : ShadButton.outline(
              key: key,
              onPressed: () => setState(() => _delayDate = value),
              child: Text(label),
            );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('什么时候做？', style: theme.textTheme.h3),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            dateChip(const Key('guideDelayToday'), '今天', 0),
            dateChip(const Key('guideDelayTomorrow'), '明天', 1),
            dateChip(const Key('guideDelayDayAfter'), '后天', 2),
            if (_delayDate != null)
              ShadButton.ghost(
                key: const Key('guideDelayClearDate'),
                onPressed: () => setState(() => _delayDate = null),
                child: const Text('清除日期'),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text('与项目有关吗？', style: theme.textTheme.h3),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in widget.projects)
              _delayProject == p.id
                  ? ShadButton.secondary(
                      key: Key('guideDelayProject-${p.id}'),
                      onPressed: () => setState(() => _delayProject = null),
                      child: Text(p.title),
                    )
                  : ShadButton.outline(
                      key: Key('guideDelayProject-${p.id}'),
                      onPressed: () => setState(() {
                        _delayProject = p.id;
                        _delayNewProject = false;
                      }),
                      child: Text(p.title),
                    ),
            _delayNewProject
                ? ShadButton.secondary(
                    key: const Key('guideDelayNewProject'),
                    onPressed: () => setState(() => _delayNewProject = false),
                    child: const Text('新建为项目'),
                  )
                : ShadButton.outline(
                    key: const Key('guideDelayNewProject'),
                    onPressed: () => setState(() {
                      _delayNewProject = true;
                      _delayProject = null;
                    }),
                    child: const Text('新建为项目'),
                  ),
          ],
        ),
        const SizedBox(height: 16),
        ShadButton(
          key: const Key('guideDelayDone'),
          onPressed: _delayDone,
          child: const Text('完成'),
        ),
      ],
    );
  }
}

enum _Variant { primary, outline, destructive }
