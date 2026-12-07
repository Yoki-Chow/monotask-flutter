import 'package:flutter/foundation.dart';

/// 壳层路由。每个路由对应设计稿里一个可达页面（design/pages/ 基础页），
/// 页面根节点挂 `Key(routeKey(route))`，路由可达测试据此断言。
///
/// 归属分区（侧栏高亮，UI-SHELL-5）：judge / judgeGuide 归 collect；
/// someday / reference / trash / review / archive 各高亮「沉淀」分区里自己的项；
/// search 不属于任何分区。共 12 路由（UI-SHELL-10）。
enum AppRoute {
  actions,
  projects,
  collect,
  judge,
  judgeGuide,
  someday,
  reference,
  trash,
  review,
  archive,
  search,
  settings;

  /// 侧栏高亮的分区；search 返回 null（不改变高亮）。
  AppRoute? get section => switch (this) {
    AppRoute.judge || AppRoute.judgeGuide => AppRoute.collect,
    AppRoute.search => null,
    _ => this,
  };
}

String routeKey(AppRoute route) => 'route-${route.name}';

/// 路由参数：带筛选进入行动页（侧栏清单视图 / 标签项），或带条目进入详情。
sealed class RouteArg {
  const RouteArg();
}

/// 行动页按标签筛选（tags.md filtering：组 = 挂组 ∪ 挂子标签 ∪ 挂标签项目的子行动）。
class TagFilterArg extends RouteArg {
  final String tagID;
  const TagFilterArg(this.tagID);
}

/// 行动页切到某个清单视图（actions.md saved-views）。
class SavedViewArg extends RouteArg {
  final String viewID;
  const SavedViewArg(this.viewID);
}

/// 行动页切到内置清单视图「等待中」（filters.md saved-views：
/// 内置项常驻且不可删，入口在侧栏「清单视图」分区，UI-FLT-2）。
class WaitingViewArg extends RouteArg {
  const WaitingViewArg();
}

/// 壳层路由栈：enter 落到入口页（栈底重置），push 进流程页，back 退一级。
class AppRouter extends ChangeNotifier {
  AppRouter({AppRoute initial = AppRoute.collect}) : _stack = [initial];

  final List<AppRoute> _stack;
  final Map<AppRoute, RouteArg?> _args = {};

  AppRoute get current => _stack.last;
  RouteArg? get arg => _args[current];
  bool get canBack => _stack.length > 1;

  /// 侧栏入口：一级项 行动 / 项目 / 收集，以及从侧栏直达的清单视图 / 标签筛选。
  void enter(AppRoute route, {RouteArg? arg}) {
    _stack
      ..clear()
      ..add(route);
    _args
      ..clear()
      ..[route] = arg;
    notifyListeners();
  }

  /// 流程页（UI-SHELL-10）：判断 / 判断引导 / 沉淀分区五项（someday /
  /// reference / trash / review / archive）/ 归档 / 搜索 / 设置。
  /// 同路由重复 push 只换参数。
  void push(AppRoute route, {RouteArg? arg}) {
    if (route != current) _stack.add(route);
    _args[route] = arg;
    notifyListeners();
  }

  void back() {
    if (_stack.length > 1) {
      _stack.removeLast();
      notifyListeners();
    }
  }
}
