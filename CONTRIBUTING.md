# 参与开发

## 开发环境

- Flutter 3.44.2（stable），版本号与 `.github/workflows/ci.yml` 里的 `FLUTTER_VERSION` 一致。
- 在 Windows 上构建桌面端需要 Visual Studio 的「使用 C++ 的桌面开发」工作负载。
- `sqlite3` 原生库在 `third_party/sqlite3/`，随仓库一起分发，不用另外下载。

```powershell
flutter pub get
flutter run -d windows
```

手工验证时用 `--db=<路径>` 指向一个隔离库，不要拿真实库去跑还没发布的迁移。

## 一个 issue，一个分支，一个 pull request

动手之前先开 issue，写清要改什么、为什么。分支从 `master` 开，名字是 `<prefix>/<issue 号>-<短描述>`，prefix 取 `feat`、`fix`、`refactor`、`chore`、`hotfix`。一个分支只放一种改动。

## 代码放哪里

- 业务规则写成不依赖 Flutter 的纯函数，放 `lib/domain/`。
- 表定义在 `lib/db/tables.dart`，查询在 `lib/db/app_database.dart`。改表结构时在 `AppDatabase` 的 `migration` 里加一步 `if (from < N)`，把 `currentSchemaVersion` 升到 `N`。迁移前的备份逻辑不用动。然后重新生成代码，把 `lib/db/app_database.g.dart` 一起提交：

  ```powershell
  dart run build_runner build --delete-conflicting-outputs
  ```

- 页面放 `lib/ui/<功能>/`。跨功能复用的控件放 `lib/ui/shared/`。
- 平台相关代码放 `lib/platform/`，通知通道放 `lib/notifications/`。
- `lib/` 内部用相对 import。

## 分层规则

- `db/`、`domain/`、`platform/`、`notifications/` 不得 import `ui/`。
- `ui/<功能>/` 不得 import 另一个功能目录，跨功能复用的代码放 `ui/shared/`。`ui/shell/`、`ui/detail/` 和待移除的 `ui/prototype/` 是组装页，两个方向都不受限。

这两条由脚本检查，CI 在每个 pull request 上都跑：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\check-dependency-direction.ps1
```

## 测试

- 行为改动要带测试。测试断言使用者能看到的结果，不断言内部实现。
- 主机测试放 `test/` 顶层，一个主题一个文件，CI 跑的是这一层。
- 像素基线在 `test/golden/`。界面确认无误后用 `flutter test test/golden --update-goldens` 重录，并把新的 PNG 一起提交。
- 真实窗口的集成测试在 `integration_test/windows/`，运行方式见 README 的「测试」一节。

提交之前在本地跑与 CI 相同的检查：

```powershell
dart analyze
$files = Get-ChildItem test -Filter *_test.dart -File | ForEach-Object { $_.FullName }
flutter test @files
powershell -NoProfile -ExecutionPolicy Bypass -File tools\check-dependency-direction.ps1
```

不要对没改动的文件批量跑 `dart format`。`master` 上的存量文件不是全部格式化过的，批量格式化会把无关改动混进 diff。

## 提交与 pull request

- 提交标题用 Conventional Commits：`<type>(<scope>): <subject>`，祈使语气，不超过 72 个字符。
- pull request 标题的 type 要与分支 prefix 对应：`feat` 对 `feat`，`fix` 和 `hotfix` 对 `fix`，`refactor` 对 `refactor`，`chore` 对 `chore`、`docs`、`ci`、`build`、`test`。
- pull request 正文写三段：Summary（改了什么、为什么）、Related Issue（`Resolves #<issue 号>`）、Breaking Changes（没有就写 None）。
- 还在开发中就在标题前加 `Draft: `。
- 开了 pull request 之后，在本地跑一次与 CI 相同的分支、提交、标题检查：

  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File tools\check-git-flow.ps1 -PullRequest <号>
  ```

- CI 通过后 squash 合并，`master` 上只留一条提交。

## 更新日志

使用者能看到的改动（功能、界面、数据格式）在 `CHANGELOG.md` 的「未发布」下加一行。
