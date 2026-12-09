import 'package:flutter/material.dart' show Scrollbar;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../tokens.dart';
import 'sidebar_items.dart';

/// sidebar.dart 拆出的分区组件：可折叠分区 SidebarSection、分区标题 SidebarSectionHeader。

/// 分区（UI-SHELL-2 / UI-SHELL-18）：标题是折叠按钮（[titleKey] =
/// `sidebar-section-<名>`），点标题展开或收起该分区，收起时只剩标题；折叠状态
/// 只在本次运行内保持（组件内存态，不写库、不跨重启）。内容区在滚动区
///（[scrollKey] = `sidebar-scroll-<名>`）内最高 5 行，高度按内容行高算足 5 行
///（AppTokens.sidebarSectionMaxHeight：38 号行 206、二级 32 号行 168），超出在
/// 分区内上下滚动；[pinned] 是滚动区外的固定项（「等待中」）。[scrollKey] 为
/// null 或内容不足五行时滚动区收缩到内容高度，不出滚动条（「沉淀」固定五行，
/// 永不超出）。[keepChildrenWhenRailCollapsed] = true 的分区（「沉淀」）在侧栏
/// 折叠态保留子项（44x44 图标块），只隐藏标题（UI-SHELL-4）；其余分区侧栏折叠
/// 态整体隐藏。
class SidebarSection extends StatefulWidget {
  final bool railCollapsed;
  final String caption;
  final Key? titleKey;
  final Key? scrollKey;
  final List<Widget> children;
  final List<Widget> pinned;
  final bool keepChildrenWhenRailCollapsed;

  const SidebarSection({
    super.key,
    required this.railCollapsed,
    required this.caption,
    this.titleKey,
    this.scrollKey,
    this.children = const [],
    this.pinned = const [],
    this.keepChildrenWhenRailCollapsed = false,
  });

  @override
  State<SidebarSection> createState() => _SidebarSectionState();
}

class _SidebarSectionState extends State<SidebarSection> {
  /// 分区展开态（UI-SHELL-18）：默认展开，只在本次运行内保持。
  bool _open = true;
  ScrollController? _scrollController;

  @override
  void dispose() {
    _scrollController?.dispose();
    super.dispose();
  }

  void _toggle() => setState(() => _open = !_open);

  @override
  Widget build(BuildContext context) {
    if (widget.railCollapsed) {
      if (!widget.keepChildrenWhenRailCollapsed) {
        // 侧栏折叠态不显示分区与二级项（行动-折叠边栏 页只有主项 + 沉淀五项 + 设置）。
        return const SizedBox.shrink();
      }
      // 「沉淀」分区：只剩五项图标块，每项节距 54（块 44 + 间 10）。
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final child in widget.children)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: child,
            ),
        ],
      );
    }
    if (widget.scrollKey != null && _scrollController == null) {
      _scrollController = ScrollController();
    }
    return Padding(
      padding: const EdgeInsets.only(top: AppTokens.space3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SidebarSectionHeader(
            key: widget.titleKey,
            caption: widget.caption,
            onTap: _toggle,
          ),
          if (_open) ...[
            const SizedBox(height: 6),
            // 固定项在滚动区外（UI-SHELL-18：「等待中」不随分区内滚动移动）。
            for (final child in widget.pinned)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: child,
              ),
            if (widget.scrollKey != null)
              ConstrainedBox(
                // 上限按内容行高算足 5 行（UI-SHELL-18）。现有滚动分区
                // （清单视图、标签）的行都是二级 32 号行；38 号行的上限由
                // 同一公式给出（4*42+38=206），出现 38 号行滚动分区时用它。
                constraints: BoxConstraints(
                  maxHeight: AppTokens.sidebarSectionMaxHeight(
                    AppTokens.sidebarSubItemHeight,
                    AppTokens.sidebarSubItemPitch,
                  ),
                ),
                child: Scrollbar(
                  controller: _scrollController,
                  // 分区内容（保存的视图、标签）随用户数据增长：ListView.builder，
                  // itemBuilder 只为布局到的行包节距。shrinkWrap 保持：内容不足
                  // 五行时滚动区仍收缩到内容高度（UI-SHELL-18）。
                  child: ListView.builder(
                    key: widget.scrollKey,
                    controller: _scrollController,
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    itemCount: widget.children.length,
                    // 二级项节距 34 = 行高 32 + 2。
                    itemBuilder: (context, index) => Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: widget.children[index],
                    ),
                  ),
                ),
              )
            else
              for (final child in widget.children)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: child,
                ),
          ],
        ],
      ),
    );
  }
}

/// 分区标题折叠按钮（UI-SHELL-18）：fs=12 粗体 textFaint，20 高，悬停底
/// surfaceHigh（SidebarHoverTile 语义为 button）。
class SidebarSectionHeader extends StatelessWidget {
  final String caption;
  final VoidCallback onTap;

  const SidebarSectionHeader({super.key, required this.caption, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return SizedBox(
      height: 20,
      child: SidebarHoverTile(
        selected: false,
        onTap: onTap,
        semanticsLabel: caption,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: AppTokens.space3),
            child: Text(
              caption,
              style: theme.textTheme.custom['captionStrong']!.copyWith(
                color: theme.colorScheme.custom['textFaint'],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
