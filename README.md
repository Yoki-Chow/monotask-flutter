# monotask-flutter

monotask 的 Windows / Android 端实现（Flutter，project `monotask`）。历史承接自 monotask 仓库的 `app/flutter/`（git subtree split）。

规格、契约、规则与验证技能都在规格仓库 [monotask-spec](https://github.com/Yoki-Chow/monotask-spec)（私有）：

- 行为规格 docs/features/、docs/ux/、界面规格 docs/ui/、契约 contracts/。
- 验证技能 verify-monotask-windows 与地图校验脚本在 `.trae/skills/verify-monotask-windows/scripts/`；脚本用 `-AppRoot` 参数或环境变量 `MONOTASK_FLUTTER_ROOT` 指向本仓库克隆，缺省取 spec 同级目录下的 `monotask-flutter`。
- 本仓库代码与文档注释里出现的 `docs/`、`contracts/`、`.trae` 路径都指 monotask-spec 仓库里的路径。
- 跨仓库协作规则：monotask-spec 的 `.trae/prompts/dispatch/00-general.md`。

## 开发

Flutter 3.44.2，stable。仓库对象格式是 SHA-256。

```powershell
flutter pub get
dart analyze
flutter test test\golden   # 像素基线；顶层 *_test.dart 是主机测试
flutter run -d windows
```

CI 作业：analyze、test、golden（informational）、git-flow、dependency-direction。

## 许可

MIT，见 [LICENSE](LICENSE)。

拆分冒烟：本行由 PR chore/7-pipeline-smoke 加入，验证流水线与必需检查。
