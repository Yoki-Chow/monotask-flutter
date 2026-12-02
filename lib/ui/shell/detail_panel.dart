import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../db/app_database.dart';
import '../detail/detail_pane.dart';
import '../tokens.dart';

/// 详情侧栏（行动-已选中 页：点击行后面板自右侧滑出，列表收窄；Esc 或点击空白收起）。
/// 宽 240，200ms 宽度动画；内容复用 DetailPane。
class DetailPanel extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ValueListenableBuilder<String?>(
      valueListenable: itemId,
      builder: (context, id, _) {
        final open = id != null;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          width: open ? AppTokens.detailPanelWidth : 0,
          child: ClipRect(
            child: SizedBox(
              width: AppTokens.detailPanelWidth,
              child: open
                  ? Container(
                      key: const Key('detail-panel'),
                      width: AppTokens.detailPanelWidth,
                      padding: const EdgeInsets.fromLTRB(
                        AppTokens.space4,
                        AppTokens.pagePaddingTop,
                        AppTokens.space4,
                        AppTokens.space4,
                      ),
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(color: theme.colorScheme.border),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Align(
                            alignment: Alignment.centerRight,
                            child: ShadIconButton.ghost(
                              key: const Key('detail-panel-close'),
                              width: 28,
                              height: 28,
                              padding: EdgeInsets.zero,
                              icon: Icon(
                                LucideIcons.x,
                                size: 14,
                                color: theme.colorScheme.mutedForeground,
                              ),
                              onPressed: onClose,
                            ),
                          ),
                          Expanded(
                            child: SingleChildScrollView(
                              child: DetailPane(db: db, itemId: itemId),
                            ),
                          ),
                        ],
                      ),
                    )
                  : null,
            ),
          ),
        );
      },
    );
  }
}
