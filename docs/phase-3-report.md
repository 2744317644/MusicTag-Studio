# Phase 3 报告：本地音乐库

日期：2026-12-04
状态：**已完成（Windows 验证）**

## 1. 已完成内容

### 1.1 Rust 音乐库引擎

新增 `crates/music_core/src/library/`：

- `db.rs`：`rusqlite`（bundled SQLite）连接、WAL、外键、`PRAGMA user_version`
  迁移与 schema：
  `folders`、`albums`、`artists`、`genres`、`music_files`、`file_artists`、
  `file_genres`、`favorites`、`scan_history`、`edit_history`、`batch_jobs`、
  `online_cache`、`app_settings`。
- `scan.rs`：递归扫描、跳过隐藏/系统目录、按 size + mtime 增量跳过、`force`
  强制重读、读取 Lofty 元数据、专辑/艺术家/流派关联、SHA-256 封面缓存、
  清理已删除文件、写入扫描历史。
- `query.rs`：歌曲分页/搜索/排序/收藏过滤、专辑/艺术家/流派/文件夹聚合、
  专辑曲目、收藏切换、移除文件夹、统计信息。
- `api.rs`：新增 11 个 FFI 入口，DTO 与 Dart 绑定同步生成。

### 1.2 Flutter 音乐库 UI

- `data/library_repository.dart`：仓库抽象、Rust 实现、数据库路径 provider、
  扫描/导入/统计/列表 provider、选中歌曲与 revision 刷新机制。
- `features/library/song_list.dart`：歌曲行、封面、收藏、搜索、排序、列表。
- `features/library/library_page.dart`：All Songs 使用真实统计和列表。
- `features/library/collection_pages.dart`：专辑网格/详情、艺术家、流派、
  文件夹、Recently Added/Edited、Favorites。
- `features/library/import_actions.dart`：文件导入/目录扫描 → 真实 SQLite 写入
  → 进度反馈 → 结果报告 → 首个文件标签检查。
- `features/home/home_page.dart`：真实统计（曲目/专辑/艺术家/占用/收藏）与
  最近添加。
- `features/search/search_page.dart`：本地多字段搜索。
- `app/shell.dart`：桌面检查器显示选中曲目的封面、标签与技术属性、收藏操作。
- 路由：Albums 详情 `/albums/:id` 及全部集合页面接入真实页面。

### 1.3 测试

- Rust：新增 `tests/library.rs` 3 项测试，全部通过。
- Flutter：新增 `test/library_page_test.dart` 3 项 Widget 测试。
- Windows 集成测试：新增真实扫描/SQLite 搜索场景。

## 2. 修改的文件

### 新增

```
crates/music_core/src/library/{mod.rs,db.rs,scan.rs,query.rs}
crates/music_core/tests/library.rs
apps/flutter_app/lib/data/library_repository.dart
apps/flutter_app/lib/features/library/song_list.dart
apps/flutter_app/test/library_page_test.dart
docs/phase-3-report.md
```

### 修改

```
crates/music_core/Cargo.toml          rusqlite + walkdir
crates/music_core/src/lib.rs          pub mod library
crates/music_core/src/error.rs        Database(E_DATABASE)
crates/music_core/src/api.rs          11 个 library_* FFI + DTO
apps/flutter_app/lib/src/rust/*       重新生成的绑定
apps/flutter_app/lib/app/router.dart
apps/flutter_app/lib/app/shell.dart
apps/flutter_app/lib/features/home/home_page.dart
apps/flutter_app/lib/features/library/{library_page,collection_pages,import_actions}.dart
apps/flutter_app/lib/features/search/search_page.dart
apps/flutter_app/integration_test/core_engine_test.dart
apps/flutter_app/test/{app_shell_test,support/test_doubles}.dart
README.md
docs/architecture.md
```

## 3. 执行的命令

```powershell
cargo test -p music_core
cargo fmt -p music_core
cd apps/flutter_app
flutter_rust_bridge_codegen generate
flutter analyze
flutter test
flutter test integration_test/core_engine_test.dart -d windows
flutter build windows --release
powershell -ExecutionPolicy Bypass -File ../../scripts/package_windows.ps1
```

## 4. 测试结果

| 测试 | 数量 | 结果 |
| --- | --- | --- |
| Rust 单元测试 | 13 | 全部通过 |
| Rust 真实格式写入测试 | 11 | 全部通过 |
| Rust 音乐库测试 | 3 | 全部通过 |
| Flutter Widget/单元测试 | 14 | 全部通过 |
| Windows 真实 FFI 集成测试 | 7 | 全部通过 |

Windows 集成测试覆盖：

1. 引擎身份与 8 种格式目录。
2. 真实 WAV 探测（8 kHz/mono/16-bit）。
3. 文件 SHA-256 快照。
4. 真实 MP3 标签 + 封面写入并读回。
5. 过期哈希写入被 `E_CONFLICT` 拒绝且文件不变。
6. **真实扫描 `test_assets/samples` 到临时 SQLite：3 个文件入库、
   搜索 "silence" 命中 3 个、二次扫描跳过快照 3 个、收藏过滤生效。**
7. 事务存储自检全部通过。

`flutter analyze`：No issues found。

## 5. 未完成内容

- Android SAF / iOS Security-Scoped 文档尚未接入扫描；当前只接受真实文件系统路径。
- `edit_history`、`batch_jobs`、`online_cache` 表已建立，业务写入属于 Phase 4/5。
- 目录扫描没有取消按钮/进度百分比；当前是单次任务 + 结果统计。
- 歌曲列表固定加载前 200 条，尚无“加载更多”分页交互。
- 尚无重复文件检测、文件移动/重命名监听、全库自动重扫策略。
- 专辑/艺术家详情页目前以列表为主，未做 Apple Music 式沉浸式布局。

## 6. 已知问题

- 扫描是同步 Rust 逻辑，通过异步 FFI 调用执行；超大目录期间 Flutter 侧会显示
  不可取消的进度对话框。
- 重复文件目前按路径唯一，不按音频指纹去重。
- 艺术家聚合使用标签艺术家，未区分“专辑艺术家”页面（Phase 4/5 扩展）。
- M4A 封面类型/描述丢失属于格式限制（Phase 2 已知边界）。
- Windows 已验证；Android/iOS 仍未构建验证（缺 SDK/macOS）。

## 7. 下一阶段计划（Phase 4）

1. 单曲标签编辑器：表单、未保存状态、修改前后 diff、保存确认。
2. 批量编辑：多选、字段白名单、操作预览、只覆盖选中字段。
3. 封面编辑：读取/替换/删除/批量设置，写前预览。
4. 编辑历史/撤销：记录 `edit_history`，支持恢复。
5. 将 Phase 2 `saveTagEdit` 接入 UI 与库刷新。
6. 补充真实文件 Widget/集成测试，再构建 Windows 发布包。
