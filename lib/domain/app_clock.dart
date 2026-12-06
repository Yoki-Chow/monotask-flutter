/// 全局时钟入口：lib 内所有「现在」统一从 [appNow] 取。
/// 正式版读真实时钟（默认实现就是 DateTime.now）；唯一的覆盖口是
/// [setAppClockForTest]，只给测试装配用，测试结束必须还原
/// （见 test/golden/golden_support.dart 的 useGoldenClock）。
DateTime Function() _now = DateTime.now;

DateTime appNow() => _now();

/// 注入测试时钟，仅供测试装配调用；正式代码不得调用。
void setAppClockForTest(DateTime Function() now) => _now = now;
