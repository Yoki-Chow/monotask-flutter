# monotask

[![CI](https://github.com/Yoki-Chow/monotask-flutter/actions/workflows/ci.yml/badge.svg)](https://github.com/Yoki-Chow/monotask-flutter/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

monotask 是一个本地优先的 GTD 桌面应用，用 Flutter 构建，目前以 Windows 为主。全部数据存在本机的一个 SQLite 文件里，应用不访问网络，也没有账号。

## 功能

- 收集：在收集面板里连续录入；Windows 上按全局快捷键（默认 `Ctrl+Alt+Space`）随时呼出；面板收起后草稿保留。
- 判断：收件箱逐张过卡，归类到行动、项目、未来可能会、参考资料，或移进垃圾箱；支持 LIFO / FIFO 顺序和引导模式。
- 行动：行动列表、月历日程视图、循环行动、批量操作与整批撤销、可保存的清单视图。
- 项目：项目承载子行动，显示完成进度，支持改挂和降级回收件箱。
- 沉淀：未来可能会、参考资料、归档、回收站、回顾五个页面；回顾到期发本机通知；回收站按周期自动清理。
- 横向：全局搜索（`Ctrl+F`）、两级标签与标签筛选、浅色与深色主题、Markdown 导出。
- 数据：库结构升级前自动备份；`--db=<路径>` 可以指定库文件。

## 技术栈

- Flutter 3.44.2（stable），Dart `^3.12.2`。
- 界面：`shadcn_ui`；窗口和自绘标题栏用 `window_manager`。
- 数据：`drift` 加 SQLite。`sqlite3` 原生库随仓库放在 `third_party/sqlite3/`，生成代码是 `lib/db/app_database.g.dart`。
- 平台能力：`local_notifier` 发回顾到期通知；`ffi` 调 Win32 `RegisterHotKey` 注册全局快捷键。
- 日志：`logging`，唯一出口是 `lib/platform/app_log.dart`。

## 开发

需要 Flutter 3.44.2（stable）。在 Windows 上构建桌面端还需要 Visual Studio 的「使用 C++ 的桌面开发」工作负载。

```powershell
flutter pub get
flutter run -d windows
```

默认的库文件是应用数据目录下的 `monotask.sqlite`。加上 `--db=<路径>`，应用改用指定的库文件，运行日志写在库文件旁的 `logs` 目录：

```powershell
flutter build windows --release
.\build\windows\x64\runner\Release\monotask.exe --db=D:\monotask-data\isolated.sqlite
```

Android 工程在 `android/`。壳层原型默认不挂，加 `--dart-define=ANDROID_SHELL_PROTO=true` 才启用（代码在 `lib/ui/prototype/`）。

改了 `lib/db/tables.dart` 之后重新生成 drift 代码：

```powershell
dart run build_runner build --delete-conflicting-outputs
```

## 测试

| 类别 | 位置 | 运行环境 | CI |
|---|---|---|---|
| 主机测试 | `test/*_test.dart` | `flutter test` 的测试环境，不起真实窗口 | 必需 |
| Golden | `test/golden/` | 同上，渲染结果与 PNG 基线逐字节比对 | 只出报告 |
| 集成测试 | `integration_test/windows/` | 真实 `main()`、真实窗口、隔离库 | 不跑，本机手动 |

主机测试，CI 跑的就是这几行：

```powershell
$files = Get-ChildItem test -Filter *_test.dart -File | ForEach-Object { $_.FullName }
flutter test @files
```

Golden 的字体和抗锯齿因机器而异，所以 CI 里不卡合并。界面确认无误后重录基线：

```powershell
flutter test test\golden
flutter test test\golden --update-goldens
```

集成测试每个文件对应一个模块，文件内的测试按顺序执行并共享同一个库。`MONOTASK_VERIFY_DB` 指向一个新的库文件路径。不设置这个变量时测试直接失败，避免不带 `--db=` 启动而打开真实用户库。

```powershell
$env:MONOTASK_VERIFY_DB = "$env:TEMP\monotask-verify\collect.sqlite"
$env:MONOTASK_VERIFY_EVIDENCE = "$env:TEMP\monotask-verify\evidence"   # 可选，截图的落盘目录
flutter test integration_test\windows\collect_flow_test.dart -d windows
```

`integration_test/collect_flow_test.dart` 是 Android 真机上的收集流程测试。

## CI

`.github/workflows/ci.yml` 在 pull request 和 `master` 的推送上运行，`git-flow` 只在 pull request 上跑：

- `analyze`：`dart analyze`。
- `test`：主机测试。
- `golden`：Golden 比对，只出报告。
- `git-flow`：分支名、提交标题、PR 标题，脚本是 `tools/check-git-flow.ps1`。
- `dependency-direction`：分层规则的前两条，脚本是 `tools/check-dependency-direction.ps1`。

合并到 `master` 要求 `analyze`、`test`、`git-flow`、`dependency-direction` 通过，并且历史保持线性（squash 或 rebase 合并）。

## 目录结构

```
lib/
  main.dart          入口：解析启动参数，跑启动序列，装配壳层
  db/                drift 表定义、查询、迁移、迁移前备份、首启种子
  domain/            业务规则：状态迁移、标签、回顾提醒、Markdown 导出、时钟
  platform/          平台适配：全局快捷键、运行日志
  notifications/     回顾到期通知的通道
  ui/
    app_shell.dart   侧栏工作台壳
    theme.dart       主题
    tokens.dart      设计 token
    actions/ boxes/ collect/ detail/ projects/ search/ settings/
    shell/           路由、侧栏、详情面板、清单视图
    shared/          跨功能复用的控件
    prototype/       Android 壳层原型
test/                主机测试；golden/ 是像素基线
integration_test/    真实窗口的集成测试，windows/ 下每个文件对应一个模块
tool/                造测试库的脚本、图标生成脚本
tools/               CI 检查脚本
third_party/sqlite3/ sqlite3 原生库
assets/fonts/        随包字体 Noto Sans SC
android/ windows/    平台工程
```

## 分层规则

- `db/`、`domain/`、`platform/`、`notifications/` 不得 import `ui/`。
- `ui/<功能>/` 不得 import 另一个功能目录，跨功能复用的代码放 `ui/shared/`。`ui/shell/`、`ui/detail/` 和待移除的 `ui/prototype/` 是组装页，两个方向都不受限。
- `lib/` 内部用相对 import。
- 业务规则写成不依赖 Flutter 的纯函数，放在 `domain/`。

前两条由 `tools/check-dependency-direction.ps1` 检查：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\check-dependency-direction.ps1
```

## 参与开发

开发环境、代码位置和测试约定见 [CONTRIBUTING.md](CONTRIBUTING.md)。下面只列分支、提交和 pull request 的规则。

1. 先开 issue，再从 `master` 开分支：`<prefix>/<issue 号>-<短描述>`。prefix 取 `feat`、`fix`、`refactor`、`chore`、`hotfix` 之一，全部小写，例如 `fix/12-collect-panel-collapse`。
2. 提交标题用 Conventional Commits：`<type>(<scope>): <subject>`，祈使语气，不超过 72 个字符。
3. 开 pull request。标题的 type 要与分支 prefix 对应：`feat` 对 `feat`，`fix` 和 `hotfix` 对 `fix`，`refactor` 对 `refactor`，`chore` 对 `chore`、`docs`、`ci`、`build`、`test`。正文写 Summary、Related Issue（`Resolves #<issue 号>`）、Breaking Changes 三段。还在开发中就在标题前加 `Draft: `。
4. CI 通过后 squash 合并，`master` 上只留一条提交。

本地跑与 CI 相同的分支、提交、PR 标题检查：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\check-git-flow.ps1 -PullRequest <号>
```

## 许可

MIT，见 [LICENSE](LICENSE)。
