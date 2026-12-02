import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:monotask/ui/shared/controls.dart';
import 'package:monotask/ui/shared/page_header.dart';
import 'package:monotask/ui/shared/states.dart';
import 'package:monotask/ui/shared/task_row.dart';
import 'package:monotask/ui/tokens.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'golden_support.dart';

/// 共享组件画廊的浅 / 深色 golden。基线在本机用 `flutter test --update-goldens
/// test/golden` 生成，与 design/pages 的 2x PNG 并排人工对照；之后每次改动跑比对。
void main() {
  Future<void> shoot(
    WidgetTester tester,
    String name, {
    required bool dark,
  }) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // 字体必须在真实异步区里加载（FakeAsync 下引擎不会把 FontLoader 的字体送进光栅化器，
    // golden 里全部渲染成方块）；每个测试各加载一次，重复加载幂等。
    await tester.runAsync(loadGoldenFonts);
    await tester.pumpWidget(
      goldenHarness(
        dark: dark,
        child: _Gallery(dark: dark),
      ),
    );
    await expectGolden(tester, 'goldens/$name.png');
  }

  testWidgets('共享组件画廊 · 浅色', (tester) async {
    await shoot(tester, 'shared_components.light', dark: false);
  });

  testWidgets('共享组件画廊 · 深色', (tester) async {
    await shoot(tester, 'shared_components.dark', dark: true);
  });
}

class _Gallery extends StatelessWidget {
  final bool dark;
  const _Gallery({required this.dark});

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    Widget section(String caption, List<Widget> children) => Padding(
      padding: const EdgeInsets.fromLTRB(32, 16, 32, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            caption,
            style: ShadTheme.of(context).textTheme.custom['captionStrong']!
                .copyWith(color: colors.custom['textFaint']),
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
    return ColoredBox(
      color: colors.background,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageHeader(
              title: '行动',
              trailing: [
                SearchBox(
                  placeholder: '搜索行动…',
                  kbdLabel: 'Ctrl F',
                  keyName: 'actions',
                ),
                SizedBox(width: AppTokens.space3),
                SegmentedControl<String>(
                  keyPrefix: 'view',
                  segments: [('list', '列表'), ('calendar', '日程')],
                  value: 'list',
                  onChanged: (_) {},
                ),
                SizedBox(width: AppTokens.space3),
                ShadButton(
                  leading: Icon(LucideIcons.plus, size: 14),
                  onPressed: () {},
                  child: Text('新建行动'),
                ),
              ],
            ),
            section('筛选行', [
              Row(
                children: [
                  StatusTab(
                    label: '行动',
                    count: '12',
                    selected: true,
                    keyName: 'actions',
                  ),
                  const SizedBox(width: AppTokens.space2),
                  StatusTab(
                    label: '等待中',
                    count: '3',
                    selected: false,
                    keyName: 'waiting',
                    icon: LucideIcons.hourglass,
                  ),
                  const Spacer(),
                ],
              ),
              const SizedBox(height: AppTokens.space2),
              Row(
                children: [
                  StatusTab(label: '全部', selected: true, keyName: 'all'),
                  const SizedBox(width: AppTokens.space2),
                  StatusTab(
                    label: '标签',
                    selected: false,
                    keyName: 'tag',
                    dropdown: true,
                    icon: LucideIcons.tag,
                  ),
                  const SizedBox(width: AppTokens.space2),
                  OutlineAction(
                    label: '保存为清单视图',
                    keyName: 'saveView',
                    icon: LucideIcons.listPlus,
                  ),
                  const SizedBox(width: AppTokens.space2),
                  OutlineAction(
                    label: '多选',
                    keyName: 'multi',
                    icon: LucideIcons.layoutGrid,
                  ),
                  const Spacer(),
                  IconSquareButton(
                    icon: LucideIcons.chevronDown,
                    keyName: 'collapse',
                  ),
                ],
              ),
            ]),
            section('任务行（默认 / 完成态 / 选中 / 多选）', [
              TaskRow(
                title: '回复李工的管道标高确认邮件',
                subtitle: '附上 3 号楼的最新剖面图',
                trailing: [
                  MetaChip('#工作', icon: LucideIcons.tag),
                  metaChipGap,
                ],
                time: MetaChip(
                  '14:00',
                  icon: LucideIcons.calendar,
                  color: colors.primary,
                  keyName: 'time1',
                ),
              ),
              TaskRow(
                title: '预约牙医复诊',
                completed: false,
                trailing: [
                  MetaChip('#外出', icon: LucideIcons.tag),
                  metaChipGap,
                  MetaChip('装修书房', icon: LucideIcons.folder),
                  metaChipGap,
                  MetaChip('180 天', icon: LucideIcons.repeat),
                ],
                time: MetaChip(
                  '17:30',
                  icon: LucideIcons.calendar,
                  color: colors.primary,
                ),
              ),
              TaskRow(
                title: '整理季度支出发票',
                completed: true,
                trailing: [MetaChip('#精力充沛时 #工作', icon: LucideIcons.tag)],
              ),
              TaskRow(
                title: '研究 drift 迁移方案',
                selected: true,
                trailing: [MetaChip('#工作', icon: LucideIcons.tag)],
                time: MetaChip(
                  '已等 3 天',
                  icon: LucideIcons.hourglass,
                  color: colors.custom['warning'],
                ),
              ),
              TaskRow(
                title: '买雪松香薰替换芯',
                selectionMode: true,
                checked: true,
                trailing: [MetaChip('#在家中', icon: LucideIcons.tag)],
              ),
            ]),
            section('chip / 进度条 / 按钮', [
              Row(
                children: [
                  SoftChip('#工作', icon: LucideIcons.tag, keyName: 'soft'),
                  const SizedBox(width: AppTokens.space2),
                  SoftChip(
                    '+ 添加标签',
                    icon: LucideIcons.plus,
                    dashed: true,
                    keyName: 'add',
                  ),
                  const SizedBox(width: AppTokens.space4),
                  const SizedBox(
                    width: 200,
                    child: AppProgressBar(value: 5 / 9),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  Text(
                    '5 / 9',
                    style: ShadTheme.of(context).textTheme.custom['caption'],
                  ),
                  const Spacer(),
                  ShadButton(onPressed: () {}, child: const Text('主按钮')),
                  const SizedBox(width: AppTokens.space2),
                  ShadButton.destructive(
                    onPressed: () {},
                    child: const Text('危险'),
                  ),
                  const SizedBox(width: AppTokens.space2),
                  ShadButton.ghost(onPressed: () {}, child: const Text('回炉')),
                  const SizedBox(width: AppTokens.space2),
                  ShadSwitch(value: true, onChanged: (_) {}),
                  ShadSwitch(value: false, onChanged: (_) {}),
                ],
              ),
            ]),
            section('空态 / 错误态 / 骨架 / toast', [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 420,
                    height: 220,
                    child: EmptyState(
                      icon: LucideIcons.circleCheck,
                      title: '还没有任何行动',
                      description: '从收件箱判断一条，或直接新建',
                      action: ShadButton(
                        leading: const Icon(LucideIcons.plus, size: 14),
                        onPressed: () {},
                        child: const Text('新建行动'),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 560,
                    height: 220,
                    child: ErrorState(
                      title: '数据加载失败',
                      description: '数据库可能被占用或文件损坏 · 数据不会丢失，可放心重试',
                      onRetry: () {},
                      onOpenLogs: () {},
                    ),
                  ),
                  const Expanded(child: SkeletonList(rows: 4)),
                ],
              ),
              Align(
                alignment: Alignment.bottomRight,
                child: Padding(
                  padding: const EdgeInsets.only(
                    right: 32,
                    top: 16,
                    bottom: 24,
                  ),
                  child: AppToast(
                    title: '保存失败 · 磁盘空间不足',
                    description: '更改暂存在内存中',
                    keyName: 'save',
                    onRetry: () {},
                    onClose: () {},
                  ),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
