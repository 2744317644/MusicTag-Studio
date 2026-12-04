# MusicTag Studio

面向音乐收藏者的跨平台专业音乐标签编辑器与本地音乐库管理软件。

- **Flutter + Dart**：Material 3、Riverpod、go_router，Windows / Android / iOS 共享 UI 代码。
- **Rust `music_core`**：通过 `flutter_rust_bridge` 提供元数据读取、文件事务与校验写入。
- **SQLite（规划中）**：Phase 3 建立本地音乐库索引。
- **Offline first**：导入、浏览、标签读取/编辑、封面与批量操作不依赖网络。

## 当前状态

**Phase 1（基础工程）已完成，Windows 端已实际构建与验证。**

| 能力 | 状态 |
| --- | --- |
| Flutter 三端工程与 Rust workspace | ✅ |
| flutter_rust_bridge FFI（6 个真实入口） | ✅ Windows 已验证 |
| Material 3 明暗主题、桌面三栏 / 移动端底部导航 | ✅ |
| 平台文件选择抽象（file_picker 13） | ✅ Windows 已验证 |
| Rust 元数据探测（Lofty，8 种格式） | ✅ Windows 已验证 |
| 文件事务自检（哈希、临时文件、冲突检测、回滚） | ✅ Windows 已验证 |
| 音乐库索引、标签写入、在线元数据 | ⏳ Phase 2–5 |
| Android / iOS 构建验证 | ⏳ 缺少 Android SDK / macOS |

> 说明：Android 与 iOS 工程和 FFI 接入已生成，但此开发机没有 Android SDK 与 macOS，尚未构建验证，不能标记为“已完成”。Windows 的 4 项集成测试为真实 FFI + 真实文件调用。

![MusicTag Studio Windows 主界面](docs/screenshots/windows-home.png)

## 直接运行（Windows 发布包）

已生成免安装包（含 MSVC 运行时 DLL）：

```
dist/MusicTagStudio-0.1.0-windows-x64/
dist/MusicTagStudio-0.1.0-windows-x64.zip
```

解压后保持目录完整，双击 `music_tag_studio.exe`。**不要把 exe 单独拷出目录**，它依赖同目录的
`data\`、`flutter_windows.dll`、`music_core.dll`。

如需重新打包：

```powershell
powershell -ExecutionPolicy Bypass -File scripts/package_windows.ps1
```


## 目录结构

```
MusicTag/
├── apps/flutter_app/          # Flutter UI + 生成的 Rust 绑定
│   ├── lib/app/               # 主题、路由、Shell
│   ├── lib/core/              # 引擎接口、平台文件访问
│   ├── lib/features/          # home/library/search/batch/settings/diagnostics
│   ├── lib/src/rust/          # flutter_rust_bridge 生成代码（勿手改）
│   ├── rust_builder/          # cargokit 插件工程
│   ├── test/                  # 单元/Widget 测试
│   └── integration_test/      # 真实 FFI 集成测试（Windows）
├── crates/music_core/         # Rust 核心
│   └── src/{api,error,formats,metadata,transaction}
├── docs/                      # 架构与阶段报告
└── Cargo.toml                 # Rust workspace
```

## 环境要求

- Flutter 3.47+ / Dart 3.13+
- Rust 1.90+（MSVC toolchain）
- Windows：Visual Studio 2022/2026 Build Tools + Windows SDK
- Android：Android SDK 35+、NDK、JDK 17（尚未在本机验证）
- iOS：macOS + Xcode（无法在 Windows 验证）

## 快速开始（Windows）

```powershell
# Flutter 不在 PATH 时先加入
$env:Path = "E:\App\flutter\bin;$env:Path"

cd apps\flutter_app
flutter pub get
flutter run -d windows
```

首次构建会通过 cargokit 编译 `crates/music_core`。绑定由以下命令生成（修改 Rust `api.rs` 后执行）：

```powershell
flutter_rust_bridge_codegen generate
# 工作目录：apps/flutter_app；flutter_rust_bridge.yaml 指向 ../../crates/music_core
```

## 测试

```powershell
# Rust 单元测试（13 个）
cargo test -p music_core

# Flutter 静态检查 + 单元/Widget 测试（11 个）
cd apps\flutter_app
flutter analyze
flutter test

# Windows 真实 FFI 集成测试（4 个）：临时生成 WAV、探测、哈希、事务自检
flutter test integration_test/core_engine_test.dart -d windows
```

## 数据安全设计（已实现底层）

所有标签写入必须经过 `transaction::replace_bytes_checked`：

1. 记录原始文件 size / mtime / SHA-256；
2. 同目录临时文件写入并 `fsync`；
3. 校验临时文件哈希；
4. 再次比对原文件快照，发现外部修改返回 `E_CONFLICT`；
5. 重命名替换（Windows 重试），写后重新读取哈希；
6. 失败时从同目录回滚副本恢复，可选持久备份。

Phase 2 的标签写入将复用该管线，不另写一套 Dart 写入逻辑。

## 平台文件访问

`PlatformFileAccess` 抽象平台选择器：

- Windows：普通路径，直接交给 Rust。
- Android：SAF `content://` URI，持久化授权。
- iOS：Security-Scoped URL。

当前 `file_picker` 在 Android 可能只返回文档 URI 而没有文件系统路径；UI 会明确提示，并在 Phase 3 引入 `library_roots` 与平台层文档读取（不绕过授权）。这是已知边界，不是已完成能力。

## 文档

- [架构设计](docs/architecture.md)
- [Phase 1 报告](docs/phase-1-report.md)
