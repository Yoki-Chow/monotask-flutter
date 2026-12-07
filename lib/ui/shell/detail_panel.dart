import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../detail/detail_pane.dart';
import '../tokens.dart';

/// 详情侧栏（行动-已选中 页：点击行后面板自右侧滑出，列表收窄；Esc 或点击空白收起）。
/// 默认宽 240，左边缘把手可拖到 240–600（UI-SHELL-6），拖后宽度写 local_meta
/// 跨重启记忆；200ms 过渡只用于滑出/收起，拖动过程中即时跟手。内容复用 DetailPane。
class DetailPanel extends StatefulWidget {
  final AppDatabase db;
  final ValueNotifier<String?> itemId;
  final VoidCallback onClose;

  const DetailPanel({
    super.key,
    required this.db,
    required this.itemId,
    required this.onClose,
  });

  @override
  State<DetailPanel> createState() => _DetailPanelState();
}

class _DetailPanelState extends State<DetailPanel> {
  /// 宽度记忆键（local_meta 表），存整数像素。
  static const _widthMetaKey = 'detailPanelWidth';

  /// 拖动把手命中区宽：8 落在面板 16 的左内边距内，不遮内容（文字从 32 起）。
  static const _resizeHitWidth = 8.0;

  double _width = AppTokens.detailPanelWidth;

  /// 拖动中关掉 AnimatedContainer 的 200ms 过渡，宽度即时跟手。
  bool _resizing = false;

  @override
  void initState() {
    super.initState();
    widget.db.metaGet(_widthMetaKey).then((stored) {
      final parsed = stored == null ? null : double.tryParse(stored);
      if (parsed == null || !mounted) return;
      setState(() {
        _width = parsed
            .clamp(AppTokens.detailPanelWidth, AppTokens.detailPanelMaxWidth)
            .toDouble();
      });
    });
  }

  /// 向左拖（delta.dx 为负）加宽，向右拖收窄，钳在 240–600。
  void _onResizeUpdate(DragUpdateDetails details) {
    setState(() {
      _width = (_width - details.delta.dx)
          .clamp(AppTokens.detailPanelWidth, AppTokens.detailPanelMaxWidth)
          .toDouble();
    });
  }

  Future<void> _onResizeEnd() async {
    if (_resizing) setState(() => _resizing = false);
    await widget.db.metaSet(_widthMetaKey, '${_width.round()}');
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ValueListenableBuilder<String?>(
      valueListenable: widget.itemId,
      builder: (context, id, _) {
        final open = id != null;
        return AnimatedContainer(
          duration: _resizing
              ? Duration.zero
              : const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          width: open ? _width : 0,
          child: ClipRect(
            // 动画期间把子树钉在最终宽度布局，再由 ClipRect 裁掉：
            // 收 AnimatedContainer 会把中间宽度作为紧约束传下来，子树的 Row
            // 在中间帧溢出（RenderFlex overflow）。OverflowBox 换成最终宽的约束。
            child: OverflowBox(
              minWidth: 0,
              maxWidth: _width,
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: _width,
                child: open
                    ? Container(
                        key: const Key('detail-panel'),
                        decoration: BoxDecoration(
                          border: Border(
                            left: BorderSide(color: theme.colorScheme.border),
                          ),
                        ),
                        child: Stack(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                AppTokens.space4,
                                AppTokens.pagePaddingTop,
                                AppTokens.space4,
                                AppTokens.space4,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Align(
                                    alignment: Alignment.centerRight,
                                    // UI-SHELL-6/13：右上文字键「关闭」（Q10 从
                                    // x 图标键改来，避免与窗口关闭键同图标误触），
                                    // 字 mutedForeground 与原图标同色。
                                    child: ShadButton.ghost(
                                      key: const Key('detail-panel-close'),
                                      height: 28,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                      onPressed: widget.onClose,
                                      child: Text(
                                        '关闭',
                                        style: theme.textTheme.small.copyWith(
                                          color:
                                              theme.colorScheme.mutedForeground,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: DetailPane(
                                      db: widget.db,
                                      itemId: widget.itemId,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // 左边缘拖动把手（UI-SHELL-6）：覆盖面板左缘整高一条。
                            Positioned(
                              left: 0,
                              top: 0,
                              bottom: 0,
                              width: _resizeHitWidth,
                              child: MouseRegion(
                                cursor: SystemMouseCursors.resizeLeftRight,
                                child: GestureDetector(
                                  key: const Key('detail-panel-resize'),
                                  behavior: HitTestBehavior.opaque,
                                  onHorizontalDragStart: (_) =>
                                      setState(() => _resizing = true),
                                  onHorizontalDragUpdate: _onResizeUpdate,
                                  onHorizontalDragEnd: (_) => _onResizeEnd(),
                                  onHorizontalDragCancel: _onResizeEnd,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : null,
              ),
            ),
          ),
        );
      },
    );
  }
}
