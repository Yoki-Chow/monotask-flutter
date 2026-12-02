import 'package:flutter/widgets.dart';

import 'app_router.dart';

/// 窗口宽度档位（14-响应式）：
/// wide > 1200：侧栏展开、详情面板可用；
/// compact ≤ 1200：侧栏自动折叠、详情面板收起、列表占满；
/// minimal ≤ 900：头部精简（分段控件隐藏、主按钮缩短）。
enum ShellLayout { wide, compact, minimal }

ShellLayout shellLayoutForWidth(double width) => width <= 900
    ? ShellLayout.minimal
    : width <= 1200
    ? ShellLayout.compact
    : ShellLayout.wide;

/// 页面级快捷键登记：页面在挂载时登记自己接管的键，卸载时清空。
/// Esc 默认 = 收起详情 / 退一级；页面登记 [onEscape] 返回 true 表示已处理，壳层不再退栈
/// （行动页多选模式接管为「退出多选」）。Ctrl+A 默认无动作，行动页接管为全选 / 进入多选。
/// Ctrl+Alt+Space 默认无动作，收集页接管为展开收集面板并聚焦标题（02-收集「快速入口」）。
class PageHotkeys extends ChangeNotifier {
  bool Function()? onEscape;
  VoidCallback? onSelectAll;
  VoidCallback? onQuickCapture;
}

/// 壳层对页面暴露的能力。页面通过 `ShellScope.of(context)` 取路由、档位、
/// 打开 / 收起详情，不再各自持有导航索引。
class ShellScope extends InheritedWidget {
  final AppRouter router;
  final ShellLayout layout;
  final bool sidebarCollapsed;
  final VoidCallback toggleSidebar;

  /// 当前详情面板显示的条目 id；null = 收起。
  final ValueNotifier<String?> detailItemId;
  final void Function(String itemId) openDetail;
  final VoidCallback closeDetail;

  /// 页面快捷键登记处（见 [PageHotkeys]）。
  final PageHotkeys hotkeys;

  const ShellScope({
    super.key,
    required this.router,
    required this.layout,
    required this.sidebarCollapsed,
    required this.toggleSidebar,
    required this.detailItemId,
    required this.openDetail,
    required this.closeDetail,
    required this.hotkeys,
    required super.child,
  });

  static ShellScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellScope>()!;

  /// 壳层之外（安卓原型的 sheet 承载）返回 null，调用方自行回退。
  static ShellScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellScope>();

  bool get detailOpen => detailItemId.value != null;

  @override
  bool updateShouldNotify(ShellScope old) =>
      router != old.router ||
      layout != old.layout ||
      sidebarCollapsed != old.sidebarCollapsed;
}
