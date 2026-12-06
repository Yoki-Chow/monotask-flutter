import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:local_notifier/local_notifier.dart' as ln;

import '../domain/review_reminder.dart';

/// `package:local_notifier` 通道（WinToast：setup 自建开始菜单快捷方式与
/// AUMID，未打包 exe 可弹通知）。debug 构建把最后提交的标题与正文记进
/// 静态字段，integration test 用来断言「提交给通知通道的内容」（UI-REV-10）；
/// 只在 show 成功后记录，release 无开销。
///
/// Release 闸门：本机（VS18 工具链构建的未打包 Release exe）实测提交通知
/// 会让进程原生崩溃（无 Dart 异常、无 WER 事件，debug 同路径正常；换
/// windows_notification 1.3.0 则整个插件在 VS18 下编译失败 STL1011）。
/// 通道选型修复前 Release 不送（kReleaseMode 跳过），debug / integration
/// test 照常提交，触发规则与去重逻辑不受影响。
class LocalNotifierChannel implements ReviewNotificationChannel {
  bool _setupDone = false;

  static String? debugLastTitle;
  static String? debugLastBody;

  /// 测试装配在下次 show 前清掉上一条的记录。
  static void resetDebugRecord() {
    debugLastTitle = null;
    debugLastBody = null;
  }

  Future<void> _ensureSetup() async {
    if (_setupDone) return;
    await ln.localNotifier.setup(appName: 'Mono Task');
    _setupDone = true;
  }

  @override
  Future<void> show({
    required String title,
    required String body,
    required void Function() onTap,
  }) async {
    if (kReleaseMode) return;
    await _ensureSetup();
    final notification = ln.LocalNotification(title: title, body: body);
    notification.onClick = onTap;
    await notification.show();
    assert(() {
      debugLastTitle = title;
      debugLastBody = body;
      return true;
    }());
  }
}
