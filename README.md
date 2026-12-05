# MusicTag Studio

[![Build](https://github.com/2744317644/MusicTag-Studio/actions/workflows/build.yml/badge.svg)](https://github.com/2744317644/MusicTag-Studio/actions/workflows/build.yml)

面向音乐收藏者的跨平台专业音乐标签编辑器与本地音乐库管理软件�?

- **Flutter + Dart**：Material 3、Riverpod、go_router，Windows / Android / iOS 共享 UI 代码�?
- **Rust `music_core`**：通过 `flutter_rust_bridge` 提供元数据读�?写入、封面读写、文件事务与校验�?
- **SQLite（Rust `rusqlite`�?*：本地音乐库索引、增量扫描、聚合与搜索�?
- **Offline first**：导入、浏览、标签读�?编辑、封面与批量操作不依赖网络�?

## 当前状�?

**Phase 1（基础工程）、Phase 2（元数据引擎）、Phase 3（本地音乐库）与 Phase 4（标签编辑器/批量编辑/历史回滚）已完成，Windows 端已实际构建与验证�?*

| 能力 | 状�?|
| --- | --- |
| Flutter 三端工程�?Rust workspace | �?|
| flutter_rust_bridge FFI�?4 个真实入口） | �?Windows 已验�?|
| Material 3 明暗主题、桌面三�?/ 移动端底部导�?| �?|
| 平台文件选择抽象（file_picker 13�?| �?Windows 已验�?|
| Rust 元数据探测（Lofty�? 种格式） | �?Windows 已验�?|
| MP3 / FLAC / M4A / OGG / OPUS / WAV / AAC 标签写入 + 封面读写 | �?真实样本测试 |
| 写入校验、冲突检测、备份、回�?| �?Windows 已验�?|
| SQLite 音乐库、增量扫描、搜�?排序/筛选、多字段聚合 | �?Windows 已验�?|
| 单曲标签编辑器、批量编辑、编辑历史回�?| �?Windows 已验�?|
| 在线元数据（MusicBrainz / Cover Art Archive�?| �?Phase 5 |
| Android APK / iOS unsigned app | �?GitHub Actions 构建（未在真机验证） |

> 说明：Windows 端已在真机实际构建与验证；Android APK �?iOS 未签�?app �?GitHub Actions 构建成功（见 [Actions](https://github.com/2744317644/MusicTag-Studio/actions)），但尚未在 Android/iOS 真机上做功能验证，不能标记为“已完成真机验证”。Windows �?8 项集成测试为真实 FFI + 真实文件 / 真实 SQLite 调用；Rust �?29 项测试（�?13 项真实格式写入测试）�?Flutter �?16 项组件测试全部通过�?

![MusicTag Studio Windows 主界面](docs/screenshots/windows-home.png)

## 直接运行（Windows 发布包）

已生成免安装包（�?MSVC 运行�?DLL）：

```
dist/MusicTagStudio-0.1.1-windows-x64/
dist/MusicTagStudio-0.1.1-windows-x64.zip
```

解压后保持目录完整，双击 `music_tag_studio.exe`�?*不要�?exe 单独拷出目录**，它依赖同目录的
`data\`、`flutter_windows.dll`、`music_core.dll`�?

如需重新打包�?

```powershell
powershell -ExecutionPolicy Bypass -File scripts/package_windows.ps1
```


## 目录结构

```
MusicTag/
├── apps/flutter_app/          # Flutter UI + 生成�?Rust 绑定
�?  ├── lib/app/               # 主题、路由、Shell
�?  ├── lib/core/              # 引擎接口、平台文件访�?
�?  ├── lib/features/          # home/library/search/batch/settings/diagnostics
�?  ├── lib/src/rust/          # flutter_rust_bridge 生成代码（勿手改�?
�?  ├── rust_builder/          # cargokit 插件工程
�?  ├── test/                  # 单元/Widget 测试
�?  └── integration_test/      # 真实 FFI 集成测试（Windows�?
├── crates/music_core/         # Rust 核心
�?  └── src/{api,error,formats,metadata,transaction,library}
├── docs/                      # 架构与阶段报�?
└── Cargo.toml                 # Rust workspace
```

## 环境要求

- Flutter 3.47+ / Dart 3.13+
- Rust 1.90+（MSVC toolchain�?
- Windows：Visual Studio 2022/2026 Build Tools + Windows SDK
- Android：Android SDK 35+、NDK、JDK 17（尚未在本机验证�?
- iOS：macOS + Xcode（无法在 Windows 验证�?

## 快速开始（Windows�?

```powershell
# Flutter 不在 PATH 时先加入
$env:Path = "E:\App\flutter\bin;$env:Path"

cd apps\flutter_app
flutter pub get
flutter run -d windows
```

首次构建会通过 cargokit 编译 `crates/music_core`。绑定由以下命令生成（修�?Rust `api.rs` 后执行）�?

```powershell
flutter_rust_bridge_codegen generate
# 工作目录：apps/flutter_app；flutter_rust_bridge.yaml 指向 ../../crates/music_core
```

## 测试

```powershell
# Rust�?3 个单元测�?+ 13 个真实格式写入测�?+ 3 个音乐库测试
cargo test -p music_core

# Flutter 静态检�?+ 单元/Widget 测试�?6 个）
cd apps\flutter_app
flutter analyze
flutter test

# Windows 真实 FFI 集成测试�? 个）：WAV 探测、哈希、MP3 写入、冲突拒绝�?
# 真实目录扫描/SQLite 搜索、编辑历史回滚、事务自检
flutter test integration_test/core_engine_test.dart -d windows
```

真实样本位于 `test_assets/samples/`（MP3/FLAC/M4A/OGG/OPUS/WAV/AAC + PNG/JPEG 封面），�?
`scripts/generate_test_assets.py` 生成；每个写入测试先把样本复制到临时目录，不会修改仓库样本�?

## 数据安全设计（已实现底层�?

所有标签写入必须经�?`transaction::replace_bytes_checked`�?

1. 记录原始文件 size / mtime / SHA-256�?
2. 同目录临时文件写入并 `fsync`�?
3. 校验临时文件哈希�?
4. 再次比对原文件快照，发现外部修改返回 `E_CONFLICT`�?
5. 重命名替换（Windows 重试），写后重新读取哈希�?
6. 失败时从同目录回滚副本恢复，可选持久备份�?

Phase 2 的标�?封面写入已复用该管线：先写同格式临时副本，再�?Lofty 重新读取逐字段与封面比对�?
全部通过后才替换原文件；失败不会触碰原文件�?

## Phase 3 本地音乐�?

- **数据库由 Rust 管理**：`rusqlite`（bundled SQLite），数据库位于应用支持目�?
  `library/music_library.sqlite3`，封面缓存位�?`library/artwork/`�?
- **表结�?*：`music_files`、`albums`、`artists`、`genres`、`folders`�?
  `file_artists`、`file_genres`、`favorites`、`scan_history`、`edit_history`�?
  `batch_jobs`、`online_cache`、`app_settings`，使�?`PRAGMA user_version` 迁移�?
- **增量扫描**：按 size + mtime 跳过未变化文件；`force` 可强制重读；扫描结束清理
  已删除文件；封面�?SHA-256 去重写入缓存�?
- **浏览与查�?*：All Songs 搜索/排序、专辑网格与曲目、艺术家/流派/文件夹聚合�?
  Recently Added/Edited、Favorites；分�?limit/offset�?
- **UI**：Home 显示真实统计与最近添加；桌面检查器显示选中曲目；导�?扫描显示真实
  统计报告�?
- **当前边界**：Android SAF / iOS security-scoped 文档尚未接入 Rust 扫描�?
  `edit_history` 已由 Phase 4 使用；`batch_jobs`、`online_cache` 表已建立但写入逻辑属于后续 Phase�?
- 完整说明�?[Phase 3 报告](docs/phase-3-report.md)�?

## Phase 4 标签编辑与批量工�?

- **单曲编辑�?*：`/editor/:fileId` 通过 Rust 读取真实标签，只提交改动字段；保存前展示字段差异�?
  写入使用同格式临时副本、哈希冲突检测、字�?封面回读验证，并始终生成备份�?
- **批量编辑**：`/batch` 支持最�?500 首选择�?4 个字段的按需覆盖/清空；预览走 Rust dry-run
  （真实解析、不写入），应用逐文件独立事务，失败不会中断其它文件�?
- **编辑历史**：每次成功写入记录事务号、后置哈希与备份；回滚前校验当前文件哈希，外部修改会
  �?`E_CONFLICT` 拒绝，避免覆盖用户之后的修改�?
- **封面**：在编辑器中导入/替换/移除封面（JPG/PNG，≤12 MB），沿用 Phase 2 的字节级验证�?
- 完整说明与真实测试记录见 [Phase 4 报告](docs/phase-4-report.md)�?

## Phase 2 写入能力

- **MP3**：ID3v2.4 默认，保留源文件 ID3v2.3；ID3v1-only 自动升级�?
- **FLAC**：Vorbis Comments；多值、Rating、BPM 文本�?
- **M4A**：ilst；多值与 Rating 可用；`covr` 不保存封面类�?描述（格式限制）�?
- 其余 OGG/OPUS/WAV/AAC 均可写入；APE 当前只读，写入会返回 `E_UNSUPPORTED_FORMAT`�?
- 未选择的字段不覆盖；未�?未修改标签项保留；自定义新键写入尚未开放�?

完整矩阵与边界见 [Phase 2 报告](docs/phase-2-report.md)�?

## 平台文件访问

`PlatformFileAccess` 抽象平台选择器：

- Windows：普通路径，直接交给 Rust�?
- Android：SAF `content://` URI，持久化授权�?
- iOS：Security-Scoped URL�?

当前 `file_picker` �?Android 可能只返回文�?URI 而没有文件系统路径；UI 会明确提示，并在 Phase 3 引入 `library_roots` 与平台层文档读取（不绕过授权）。这是已知边界，不是已完成能力�?

## 文档

- [架构设计](docs/architecture.md)
- [Phase 1 报告](docs/phase-1-report.md)
- [Phase 2 报告](docs/phase-2-report.md)
- [Phase 3 报告](docs/phase-3-report.md)
- [Phase 4 报告](docs/phase-4-report.md)
