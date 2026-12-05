# MusicTag Studio

[![Build](https://github.com/2744317644/MusicTag-Studio/actions/workflows/build.yml/badge.svg)](https://github.com/2744317644/MusicTag-Studio/actions/workflows/build.yml)
[![Release](https://img.shields.io/github/v/release/2744317644/MusicTag-Studio)](https://github.com/2744317644/MusicTag-Studio/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

MusicTag Studio 是一个本地优先的跨平台音乐标签编辑器与音乐库管理器，面向 Windows 10/11、Android 和 iOS。

- **Flutter + Dart**：三端共享 UI 代码，Material 3 明暗主题。
- **Rust `music_core`**：基于 Lofty 的标签/封面读写、文件事务、SQLite 音乐库。
- **flutter_rust_bridge**：Dart 与 Rust 的类型安全 FFI。
- **SQLite（Rust `rusqlite`，bundled）**：本地索引、聚合、编辑历史与在线元数据缓存。
- **离线优先**：标签编辑、库管理、搜索、批量操作不依赖网络；在线元数据默认关闭，可单独开启。

## 当前状态

**Phase 1 到 Phase 5 已完成**，Windows 端已实际构建与验证。

| 能力 | 状态 |
| --- | --- |
| Windows 桌面构建与真实窗口启动 | 已在本机验证 |
| Android APK / iOS 未签名 IPA | GitHub Actions 构建，未做真机验证 |
| MP3 / FLAC / M4A / OGG / OPUS / WAV / AAC 标签与封面写入 | 真实样本测试 |
| 标签编辑、批量编辑、编辑历史回滚 | 已完成并测试 |
| SQLite 音乐库、增量扫描、搜索、聚合、收藏 | 已完成并测试 |
| MusicBrainz 搜索、Cover Art Archive 封面、缓存与限速 | 已完成；封面下载受 archive.org 网络可达性影响 |
| 安全的原子写入、冲突检测、备份、校验 | 已完成并测试 |
| Android SAF / iOS Security-Scoped 文件接入 | 尚未接入 Rust，计划 Phase 7 |

> Android/iOS 构建由 GitHub Actions 在真实 macOS/Linux runner 上完成；本机没有 Android SDK 和 macOS，因此未做设备安装与交互验证。iOS 产物为未签名 IPA。

## 下载

从 [Releases](https://github.com/2744317644/MusicTag-Studio/releases/latest) 下载：

- `MusicTagStudio-*-windows-x64.zip`：Windows 便携包，解压后运行 `music_tag_studio.exe`。
- `MusicTagStudio-*-android.apk`：Android 安装包，使用固定的项目发布密钥签名。
- `MusicTagStudio-*-ios-unsigned.ipa`：未签名 IPA，需要使用你自己的 Apple 开发者证书重签后安装。

Windows 包内已包含 MSVC 运行库；**不要**把 exe 单独复制出目录，否则 Flutter 资源无法加载。

## 截图

![MusicTag Studio Windows](docs/screenshots/windows-home.png)

## 目录结构

```text
apps/flutter_app/          Flutter UI、Dart 生成的 Rust 绑定、集成测试
  lib/app/                 主题、路由、Shell
  lib/core/                引擎接口、平台文件访问、格式化工具
  lib/data/                SQLite 仓库、在线元数据服务
  lib/features/            home/library/editor/batch/search/settings 等页面
  lib/src/rust/            flutter_rust_bridge 生成代码（勿手改）
  rust_builder/            cargokit 插件工程
  test/                    单元/Widget 测试
  integration_test/        真实 FFI 与在线集成测试
crates/music_core/         Rust 核心：标签、封面、事务、SQLite、扫描、历史
scripts/                   测试样本生成、Windows 打包
test_assets/samples/       7 种格式真实音频样本 + PNG/JPEG 封面
docs/                      架构说明与各阶段报告
.github/workflows/         Windows / Android / iOS 构建与 Release
```

## 环境要求

- Flutter stable（本机验证版本 3.47.9；CI 使用 stable）
- Rust stable + MSVC toolchain
- Windows：Visual Studio 2022/2026 Build Tools，Windows 10/11 SDK
- Android 构建：JDK 17 + Android SDK
- iOS 构建：macOS + Xcode

Flutter 不在 PATH 时，PowerShell 中可先执行：

```powershell
$env:Path = "E:\App\flutter\bin;$env:Path"
```

## 从源码构建（Windows）

```powershell
$env:Path = "E:\App\flutter\bin;$env:Path"
flutter pub get --directory apps/flutter_app
flutter build windows --release --project-dir apps/flutter_app
powershell -ExecutionPolicy Bypass -File scripts/package_windows.ps1
```

打包脚本会在 `dist/` 生成 zip 与 SHA256 文件。

修改 Rust `api.rs` 后重新生成 Dart 绑定：

```powershell
cd apps/flutter_app
flutter_rust_bridge_codegen generate
```

## 测试

```powershell
# Rust：13 个单元测试 + 13 个真实格式写入测试 + 4 个音乐库测试
cargo test -p music_core

# Flutter：静态检查 + 单元/Widget 测试（25 个）
cd apps/flutter_app
flutter analyze
flutter test

# Windows 真实 FFI 集成测试（8 个）
flutter test integration_test/core_engine_test.dart -d windows

# 可选的真实 MusicBrainz 联网测试
flutter test integration_test/online_live_test.dart -d windows --dart-define=RUN_ONLINE=true
```

真实样本位于 `test_assets/samples/`，由 `scripts/generate_test_assets.py` 使用 PyAV 生成。写入测试先把样本复制到临时目录，不会修改仓库内容。

## 数据安全设计

所有标签写入都经过 `transaction::replace_bytes_checked`：

1. 记录原始文件大小、mtime 与 SHA-256。
2. 在同一目录生成同格式临时文件。
3. 写入标签并 `fsync`，重新读取临时文件逐字段/封面比对。
4. 再次比对原文件快照；若被外部修改，返回 `E_CONFLICT`，不覆盖。
5. 通过原子重命名替换；Windows 下带重试与回滚。
6. 替换后再次校验哈希；失败时从同目录回滚副本恢复。
7. 编辑器写入默认生成持久备份，并记录 `edit_history`；撤销前校验当前哈希，避免覆盖后续修改。

未知标签项与未编辑字段会保留；不支持写入的字段会明确报错，而不是静默丢弃。

## Phase 3：本地音乐库

- SQLite 数据库位于应用支持目录的 `library/music_library.sqlite3`，封面缓存在 `library/artwork/`。
- 表：`music_files`、`albums`、`artists`、`genres`、`folders`、`file_artists`、`file_genres`、`favorites`、`scan_history`、`edit_history`、`batch_jobs`、`online_cache`、`app_settings`。
- 增量扫描按文件大小与 mtime 跳过未修改文件；被删除文件会从索引中清理。
- 支持 All Songs、Albums、Artists、Genres、Folders、Recently Added/Edited、Favorites、搜索、排序、收藏与分页。
- `batch_jobs` 已建表，断点续跑属于后续阶段。

完整说明见 [Phase 3 报告](docs/phase-3-report.md)。

## Phase 4：标签编辑与批量工具

- **单曲编辑器** `/editor/:fileId`：从 SQLite 加载并重新探测真实文件，只提交被修改的字段；保存前显示字段差异、校验外部修改、生成备份。
- **批量编辑** `/batch`：最多 500 首、14 个字段，先真实 dry-run 预览，再逐文件事务写入；失败不会中断其它文件。
- **编辑历史**：每次写入记录前后哈希与备份，可从历史对话框撤销；外部修改会以 `E_CONFLICT` 拒绝。
- **封面**：编辑器支持导入/替换/移除 JPG/PNG（≤12 MB），沿用字节级验证。

完整说明见 [Phase 4 报告](docs/phase-4-report.md)。

## Phase 5：在线元数据

- MusicBrainz 录音搜索：标题、艺术家、专辑，结果按匹配分数排序。
- Cover Art Archive 封面列表与下载（HTTPS、最大 12 MB、PNG/JPEG 签名校验）。
- 请求间隔至少 1 秒，带项目 User-Agent；7 天/30 天 SQLite 缓存。
- 设置页可分别关闭 MusicBrainz 与 Cover Art Archive；默认关闭，标签写入始终在本地完成。
- 编辑器中的 “Find online metadata” 只把候选值放入草稿并标记未保存，必须人工确认后才会写入。

> 当前网络环境下 `coverartarchive.org` 会重定向到 `archive.org`，后者经常不可达；应用会显示可读错误并保持离线可用。封面解析与下载逻辑由单元测试使用真实响应结构覆盖。

完整说明见 [Phase 5 报告](docs/phase-5-report.md)。

## 写入格式与边界

| 格式 | 标签 | 封面 | 备注 |
| --- | --- | --- | --- |
| MP3 | ID3v2（保留 v2.3） | 支持 | ID3v1-only 文件自动升级 |
| FLAC | Vorbis Comments | 支持 | 多值、Rating、BPM 文本 |
| M4A | MP4 ilst | 支持 | `covr` 不保存封面类型/描述（格式限制） |
| OGG / OPUS | Vorbis Comments | 支持 | OPUS 使用 48 kHz 样本 |
| WAV | ID3v2 | 支持 | 保留 RIFF 音频数据 |
| AAC（ADTS） | ID3v2 | 支持 | 不封装 MP4 |
| APE | APEv2 | 只读 | 当前不在写入白名单 |

## 平台文件访问

- Windows：原生文件/目录选择器，直接得到文件系统路径。
- Android：计划使用 SAF `content://` URI 与持久化授权，读取时通过平台层复制/流式访问，不绕过授权。
- iOS：计划使用 `UIDocumentPicker` 与 Security-Scoped URL，使用期间调用 `startAccessingSecurityScopedResource`。

当前 `file_picker` 在部分 Android 场景只返回文档 URI 而没有文件系统路径；UI 会明确提示，而不会假装导入成功。完整接入属于 Phase 7。

## 构建与发布

`.github/workflows/build.yml` 包含：

- **Windows**：`flutter analyze`、`flutter test`、`cargo test`、打包并上传 zip。
- **Android**：JDK 17 + Android SDK，解码仓库 Secret 中的固定 keystore，构建 release APK。
- **iOS**：macOS runner，构建 `flutter build ios --release --no-codesign`，打包 `Payload/Runner.app` 为未签名 IPA。
- **Release**：推送 `v*` 标签时汇总三端产物并创建 GitHub Release。

Android 签名密钥保存在仓库 Secrets 中，首次生成后已删除临时生成工作流；请妥善备份 `.secrets/musictag-release.jks`，丢失后将无法升级已安装应用。

## 文档

- [架构说明](docs/architecture.md)
- [Phase 1 报告](docs/phase-1-report.md)
- [Phase 2 报告](docs/phase-2-report.md)
- [Phase 3 报告](docs/phase-3-report.md)
- [Phase 4 报告](docs/phase-4-report.md)
- [Phase 5 报告](docs/phase-5-report.md)

## License

[MIT](LICENSE)
