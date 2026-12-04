# Phase 1 报告 — 基础工程

日期：2026-12-04
范围：Flutter 三端工程、Rust workspace、FFI、主题、导航、平台文件选择、真实读取与事务自检。

## 已完成内容

1. **Flutter 工程**：`apps/flutter_app`（Windows / Android / iOS），Material 3，Riverpod 3，go_router 18，`file_picker` 13，Dio / Drift 依赖已就位。
2. **Rust 核心**：`crates/music_core`，Lofty 0.25.5；实现格式识别（MP3/FLAC/M4A/OGG/OPUS/WAV/APE/AAC）、真实元数据读取（技术属性 + 标准字段 + 原始标签 + 封面 + 警告）。
3. **FFI**：flutter_rust_bridge 2.13，cargokit 集成；6 个入口（`coreInfo`、`formatCatalog`、`acceptedExtensions`、`probeAudioFile`、`inspectFile`、`runStorageSelfTest`）。
4. **安全事务**：SHA-256 快照、同目录回滚副本、持久备份、临时文件写入 + fsync + 校验、外部修改冲突检测（`E_CONFLICT`）、rename 重试、写后校验与自动恢复。
5. **UI**：明暗主题 + 主题持久化、桌面三栏 Shell、移动端底部导航、Home / All Songs / 分类占位 / Search / Batch / Settings、真实引擎诊断与存储自检弹窗。
6. **平台文件访问**：`PlatformFileAccess` 抽象；Windows 已验证选择与读取；Android SAF / iOS Security-Scoped 已留出 URI 边界并明确提示，未伪装为完成。
7. **测试**：Rust 13 个单元测试、Flutter 11 个单元/Widget 测试、Windows 4 个真实 FFI 集成测试。
8. **文档**：README、架构设计、本报告。
9. **启动可靠性**：先 `runApp` 启动画面，再异步初始化 Rust（10 秒超时）。即使 FFI 加载失败或变慢，也会立即出现窗口，不再出现“进程在但窗口不可见”。Windows 标题修正为 `MusicTag Studio`；生成含 MSVC 运行时 DLL 的免安装 zip。

### Windows 免安装包

- `dist/MusicTagStudio-0.1.0-windows-x64/`
- `dist/MusicTagStudio-0.1.0-windows-x64.zip`（附 SHA-256）
- 必须保持整个目录完整，不能只拷贝 exe。


## 修改的文件（主要）

**Rust**
- `crates/music_core/src/lib.rs`
- `crates/music_core/src/api.rs`
- `crates/music_core/src/error.rs`
- `crates/music_core/src/formats/mod.rs`
- `crates/music_core/src/metadata/mod.rs`
- `crates/music_core/src/transaction/mod.rs`
- `crates/music_core/src/frb_generated.rs`（生成）
- `crates/music_core/Cargo.toml`

**Flutter**
- `apps/flutter_app/lib/main.dart`
- `apps/flutter_app/lib/app/{app,router,shell,theme,theme_mode,destinations}.dart`
- `apps/flutter_app/lib/core/engine/core_engine.dart`
- `apps/flutter_app/lib/core/platform/file_access.dart`
- `apps/flutter_app/lib/core/utils/formatters.dart`
- `apps/flutter_app/lib/features/home/home_page.dart`
- `apps/flutter_app/lib/features/library/{library_page,collection_pages,import_actions,probe_details_dialog}.dart`
- `apps/flutter_app/lib/features/search/search_page.dart`
- `apps/flutter_app/lib/features/batch/batch_page.dart`
- `apps/flutter_app/lib/features/settings/settings_page.dart`
- `apps/flutter_app/lib/features/diagnostics/storage_self_test_dialog.dart`
- `apps/flutter_app/lib/features/shared/{page_header,empty_state}.dart`
- `apps/flutter_app/lib/src/rust/*`（生成）
- `apps/flutter_app/test/{formatters_test,app_shell_test,probe_details_dialog_test}.dart`
- `apps/flutter_app/test/support/test_doubles.dart`
- `apps/flutter_app/integration_test/core_engine_test.dart`
- `apps/flutter_app/pubspec.yaml`、`analysis_options.yaml`
- `apps/flutter_app/windows/CMakeLists.txt`
- `apps/flutter_app/rust_builder/windows/CMakeLists.txt`
- `apps/flutter_app/rust_builder/cargokit/cmake/cargokit.cmake`
- `apps/flutter_app/flutter_rust_bridge.yaml`

**根目录**
- `Cargo.toml`、`README.md`、`.gitignore`、`docs/architecture.md`、`docs/phase-1-report.md`

## 执行的命令与结果

| 命令 | 结果 |
| --- | --- |
| `flutter analyze` | No issues found |
| `flutter test` | 11 passed |
| `cargo test -p music_core` | 13 passed, 0 failed |
| `flutter build windows --debug` | 成功，`build\windows\x64\runner\Debug\music_tag_studio.exe` |
| `flutter test integration_test/core_engine_test.dart -d windows` | 4 passed（真实 FFI/文件） |
| 启动发布版 exe | 窗口可见，标题 `MusicTag Studio`，进程稳定；PrintWindow 实际截图确认 UI 渲染 |

集成测试覆盖：
- 引擎身份与 8 种格式目录；
- 临时生成真实 PCM WAV（8 kHz/mono/16-bit/100 ms）→ Rust/Lofty 读取，时长/采样率/位深/声道正确；
- `inspectFile` 返回 64 位 SHA-256；
- `runStorageSelfTest` 全部步骤通过（写临时文件、替换、校验、冲突拒绝）。

## 未完成内容

- Android 构建验证：本机无 Android SDK；iOS：Windows 无法构建。**未验证，不标记完成。**
- 尚未持久化 SAF / iOS 目录授权；当前只支持 Windows 路径直接写入，移动端选择后读取路径受限。
- 音乐库索引、标签写入、封面写入、批量任务、在线服务均属后续阶段。
- 播放控制区仅预留，未实现。

## 已知问题

1. `file_picker` 13 在 Android 可能返回无文件系统路径的 `content://` URI，UI 已明确提示；需 Phase 3 平台通道解决。
2. `runStorageSelfTest` 为同步 FFI，会在 UI isolate 做短时文件 I/O；Phase 2 改为异步或 isolate。
3. flutter_rust_bridge 生成宏产生 `unexpected cfg condition name: frb_expand` 警告（上游已知，无功能影响）。
4. 生成代码时会把 `mod frb_generated;` 注入 `lib.rs`，已移到文档注释之后；重新生成后需检查位置，否则 `E0753`。
5. cargokit 对插件 symlink 相对路径解析失败，已用绝对 `MUSIC_CORE_MANIFEST_DIR` 修正；升级 cargokit 时需回归。
6. Windows 构建日志中 PowerShell 将 cargo stderr 显示为“SEVERE”，实际测试全部通过。

## 下一阶段计划（Phase 2）

1. 在 Rust 实现 MP3（ID3v2.3/2.4）、FLAC、M4A 的标签写入，复用 `replace_bytes_checked`。
2. 实现封面读取/写入/删除，多图片与类型保留。
3. 建立真实样本测试矩阵（含中文、Unicode、多值、未知帧保留）。
4. Flutter 单曲编辑器：读取、编辑、差异预览、保存/取消、撤销。
5. 每次写入后重新读取校验；失败自动回滚并报告。
6. 补充 OGG/OPUS/WAV/APE/AAC 写入矩阵，记录兼容边界。
