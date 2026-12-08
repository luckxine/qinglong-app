# 构建与发布指南

本文说明青龙客户端的本地构建、GitHub Actions 自动化流程与资源生成命令。所有命令均以仓库当前的 `pubspec.yaml` 和 `.github/workflows/` 为准。

## 本地构建

```bash
# 安装依赖
flutter pub get

# 静态检查与单元测试
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test

# 构建产物
flutter build apk --release      # Android
flutter build ipa --release      # iOS（需签名配置）
flutter build linux --debug      # Linux 桌面
```

项目要求 Flutter 3.50.0、Dart ^3.14.0；Android 最低 API 24，iOS 最低 15.0。

## GitHub Actions 构建与发布

仓库目前包含 5 条流水线：Android 日常构建、Android 正式发布、iOS 日常构建、iOS 正式发布，以及集成测试（真实面板）。

### Android 日常构建

对应 `.github/workflows/android-ci.yml`。

- 触发条件：推送到任意分支（`v*` 标签除外）、提交 Pull Request，或手动触发。
- 仅当 `lib/`、`assets/`、`android/`、`test/`、`pubspec.yaml`、`pubspec.lock`、`analysis_options.yaml` 或相关 workflow 变更时运行。
- 依次执行 `flutter analyze`、`flutter test`、`flutter build apk --release`。
- 产物：`android-release-apk`，文件为 `app-release.apk`。

```bash
git add .
git commit -m "fix: 修复问题"
git push origin main
```

构建完成后，在 GitHub 仓库中打开：

```text
Actions -> Android 日常构建 -> Artifacts -> android-release-apk
```

### Android 正式发布

对应 `.github/workflows/android-release.yml`。

- 触发条件：推送 `v*` 标签，或手动运行并填写 `version`。
- `version` 支持 `1.0.0`、`v1.0.0`、`auto`。填写 `auto` 时会读取最新的 `v*` 标签并递增 Patch 版本；例如当前最新为 `v1.0.0`，则发布 `v1.0.1`。
- 产物：`qinglong_app-x.y.z.apk`，同时创建 GitHub Release。

```bash
git tag v1.0.0
git push origin v1.0.0
```

也可以手动发布：

```text
Actions -> Android 正式发布 -> Run workflow
```

#### Android 签名配置

在 GitHub 仓库中打开：

```text
Settings -> Secrets and variables -> Actions -> New repository secret
```

配置以下密钥：

```text
ANDROID_KEYSTORE_BASE64
ANDROID_KEYSTORE_PASSWORD
ANDROID_KEY_ALIAS
ANDROID_KEY_PASSWORD
```

Windows PowerShell 生成 `ANDROID_KEYSTORE_BASE64`：

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("release.keystore")) | Set-Clipboard
```

macOS 生成 `ANDROID_KEYSTORE_BASE64`：

```bash
base64 -i release.keystore | pbcopy
```

如果未配置签名密钥，流程仍会完成构建，但会使用兜底签名，适合测试，不建议作为正式分发包。

### iOS 日常构建

对应 `.github/workflows/ios-ci.yml`。

- 触发条件：推送到 `develop` / `main` 分支、针对这两个分支的 Pull Request，或手动触发。
- 仅当 `lib/`、`assets/`、`ios/`、`test/`、`pubspec.yaml`、`pubspec.lock`、`analysis_options.yaml` 或相关 workflow 变更时运行。
- 在 `macos-15-intel` runner 上执行 `pod install --repo-update` 与 `flutter build ios --release --no-codesign`。
- 产物：`ios-unsigned-ipa`，文件为 `qinglong_app-unsigned.ipa`；构建失败时额外上传 `ios-build-logs`。

### iOS 正式发布

对应 `.github/workflows/ios-release.yml`。

- 触发条件：推送 `v*` 标签，或手动运行并填写 `version`。
- 手动触发时可选择导出方式：`app-store`、`ad-hoc`、`development`、`enterprise`。
- 产物：`qinglong_app-x.y.z.ipa` 与 `ios-dsym-x.y.z`（崩溃符号化文件），同时创建 GitHub Release。
- 未配置签名时自动降级为未签名 IPA，流水线不会中断。

#### iOS 签名配置

配置以下 secrets（证书与描述文件相关项缺任意一项都会降级为未签名 IPA）：

```text
IOS_CERTIFICATE_BASE64
IOS_CERTIFICATE_PASSWORD
IOS_PROVISIONING_PROFILE_BASE64
IOS_TEAM_ID
```

其中 `IOS_TEAM_ID` 可选，填写后会写入 `ExportOptions`。生成证书或描述文件的 base64：

```bash
# macOS
base64 -i certificate.p12 | pbcopy
base64 -i profile.mobileprovision | pbcopy
```

```powershell
# Windows PowerShell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("certificate.p12")) | Set-Clipboard
[Convert]::ToBase64String([IO.File]::ReadAllBytes("profile.mobileprovision")) | Set-Clipboard
```

### 集成测试（真实面板）

对应 `.github/workflows/integration-test.yml`。

- 触发条件：推送到 `develop` 分支、提交 Pull Request，或手动触发。
- 在 Linux 桌面环境（`xvfb`）中逐个运行 `integration_test/*_test.dart`。
- 默认使用青龙官方演示面板 `http://demo.qinglong.online:4433`（`admin/123`），无需配置即可运行。
- 指向自己的面板时，配置以下 secrets（均可选）：

```text
QL_HOST    面板地址，如 http://1.2.3.4:5700
QL_TOKEN   面板 token（配置后免登录）
QL_USER    面板账号
QL_PASS    面板密码
```

测试结束后会自动清理以 `TEST_UI_VAR_*` / `UI_TEST_TASK_*` 命名的数据，以及测试写入的 IP `10.0.0.3`。

## 资源生成

图标与启动图依赖已配置在 `pubspec.yaml` 中，可直接运行：

```bash
# 应用图标（配置块 flutter_launcher_icons）
dart run flutter_launcher_icons

# 原生启动图（配置块 flutter_native_splash）
dart run flutter_native_splash:create
```

### 已移除的旧命令

以下命令在当前项目中已不可用，请勿继续执行：

- `flutter pub run flutter_app_name`：`flutter_app_name` 已不在 `dev_dependencies` 中，应用名称请直接修改 Android / iOS 平台配置。
- `flutter pub run build_runner build --delete-conflicting-outputs`：项目未配置 `build_runner` / `json_serializable`。`lib/json.jc.dart` 是已提交的生成文件，无需在本地重新生成。

## iOS 本地依赖安装（Apple Silicon）

在 Apple Silicon Mac 上安装 CocoaPods 依赖时，如遇到架构问题，可使用 Rosetta：

```bash
sudo arch -x86_64 gem install ffi
cd ios
arch -x86_64 pod install
```

CI 使用 Intel 版 macOS runner，不需要上述命令，直接执行 `pod install --repo-update`。
