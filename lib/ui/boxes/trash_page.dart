import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../../domain/defaults.dart';
import '../../domain/transition.dart';
import '../shared/controls.dart';
import '../shared/page_header.dart';
import '../shared/states.dart';
import '../tokens.dart';
import 'boxes_page.dart' show TrashRow;

/// 回收站整页（08-回收站 3 页 / boxes.md trash）：待清除列表 + 清空回收站
/// （两步确认：确认条替换门控说明，行 chip 转「即将清除」）。空态清空按钮置灰。
/// 入口：沉淀页回收站详情「打开回收站」；关闭经 PageHeader 返回（router.back）。
class TrashPage extends StatefulWidget {
  final AppDatabase db;
  final VoidCallback onExit;

  const TrashPage({super.key, required this.db, required this.onExit});

  @override
  State<TrashPage> createState() => _TrashPageState();
}

class _TrashPageState extends State<TrashPage> {
  late final TransitionService _ts = TransitionService(widget.db);

  /// meta 未写时用默认周期兜底（audit B1），meta 显式 0（永不）置 null。
  int? _cycleDays = defaultTrashCycleDays;
  bool _confirming = false;

  @override
  void initState() {
    super.initState();
    // 清理周期（settings.md trash-cleanup-cycle，0 = 永不）。
    widget.db.metaGet('trashCycleDays').then((v) {
      final parsed = int.tryParse(v ?? '');
      if (!mounted) return;
      if (parsed == null) return; // 未写 meta：保持默认周期兜底
      setState(() => _cycleDays = parsed > 0 ? parsed : null);
    });
  }

  Future<void> _purgeAll() async {
    await widget.db.purgeAllTrashed();
    if (mounted) setState(() => _confirming = false);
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
            title: '回收站',
            onBack: widget.onExit,
            trailing: [
              StreamBuilder<List<TaskItem>>(
                stream: widget.db.watchTrashed(),
                builder: (context, snap) {
                  final empty = (snap.data ?? const <TaskItem>[]).isEmpty;
                  return TopBarButton(
                    keyName: 'emptyTrash',
                    label: '清空回收站',
                    style: TopBarButtonStyle.primary,
                    onTap: empty
                        ? null
                        : () => setState(() => _confirming = true),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: AppTokens.space3),
          StreamBuilder<List<TaskItem>>(
            stream: widget.db.watchTrashed(),
            builder: (context, snap) {
              final items = snap.data ?? const <TaskItem>[];
              if (_confirming && items.isNotEmpty) {
                return Container(
                  key: const Key('trashConfirmBar'),
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: colors.custom['dangerSoft'],
                    border: Border.all(color: colors.destructive),
                    borderRadius: const BorderRadius.all(
                      Radius.circular(AppTokens.radiusContainer),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '确认清空全部 ${items.length} 条？物理清除前仍会检查所有配对设备的接收状态',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.custom['caption']!.copyWith(
                            color: colors.custom['dangerText'],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      TopBarButton(
                        keyName: 'confirmEmptyTrash',
                        label: '确认清空',
                        style: TopBarButtonStyle.primary,
                        height: 28,
                        onTap: _purgeAll,
                      ),
                      const SizedBox(width: 8),
                      TopBarButton(
                        keyName: 'cancelEmptyTrash',
                        label: '取消',
                        height: 28,
                        onTap: () => setState(() => _confirming = false),
                      ),
                    ],
                  ),
                );
              }
              return Text(
                '物理清除受同步门控：到达清理周期后，仍需所有配对设备已接收该记录变更才会真正删除',
                style: theme.textTheme.custom['caption']!.copyWith(
                  color: colors.custom['textFaint'],
                ),
              );
            },
          ),
          const SizedBox(height: AppTokens.space3),
          Expanded(
            child: StreamBuilder<List<TaskItem>>(
              stream: widget.db.watchTrashed(),
              builder: (context, snap) {
                final items = snap.data ?? const <TaskItem>[];
                if (items.isEmpty) {
                  return Container(
                    key: const Key('trash-state-card'),
                    decoration: BoxDecoration(
                      color: colors.background,
                      border: Border.all(color: colors.border),
                      borderRadius: const BorderRadius.all(
                        Radius.circular(AppTokens.radiusOverlay),
                      ),
                    ),
                    child: Center(
                      child: EmptyState(
                        icon: LucideIcons.trash,
                        title: '回收站是空的',
                        description: _cycleDays == null
                            ? '被删除的条目会保留到清理周期到期，随时可恢复'
                            : '被删除的条目会在这里保留 $_cycleDays 天，随时可恢复',
                      ),
                    ),
                  );
                }
                return Container(
                  key: const Key('trashCard'),
                  decoration: BoxDecoration(
                    color: colors.background,
                    border: Border.all(color: colors.border),
                    borderRadius: const BorderRadius.all(
                      Radius.circular(AppTokens.radiusOverlay),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '待清除',
                        style: theme.textTheme.p.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: ListView.separated(
                          key: const Key('trashList'),
                          itemCount: items.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 4),
                          itemBuilder: (context, index) {
                            final item = items[index];
                            return TrashRow(
                              item: item,
                              cycleDays: _cycleDays,
                              confirming: _confirming,
                              onOpen: () {},
                              // UX-BOX-7：恢复回原处（不是回炉到收件箱）。
                              onRestore: () => _ts.restoreFromTrash(item.id),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: AppTokens.pagePaddingHorizontal),
        ],
      ),
    );
  }
}
