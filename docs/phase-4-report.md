# Phase 4 报告：标签编辑、批量操作与历史回滚

## 目标

在 Phase 2 的真实写入引擎与 Phase 3 的 SQLite 音乐库之上，交付可实际使用的单曲标签编辑器、
批量编辑器、封面编辑与可验证的编辑历史/回滚，并保持“未修改字段不覆盖、失败不损坏原文件”。

## 已完成内容

### 单曲标签编辑器

- 路由 `/editor/:fileId`，从 SQLite 取路径，再由 Rust 重新读取标签与 SHA-256。
- 编辑字段：Title、Artist、Album、Album Artist、Genre、Year、Track/Disc 编号与总数、
  Composer、Conductor、Publisher、Copyright、Grouping、ISRC、BPM、Encoder、Comment、
  Lyrics、Compilation、Rating(0–5)。
- 保存只发送与磁盘值不同的字段；清空字段发送空值。
- 保存前弹出真实字段 diff；保存后使用 Rust 的冲突检测、临时副本、回读验证与备份。
- 封面：读取内嵌封面、JPG/PNG 导入（≤12 MB）、替换、移除，沿用字节级验证。
- 撤销/重做编辑栈、未保存状态标记、离开前确认；只读额外标签展示且不隐式丢弃。

### 批量编辑

- `/batch` 最多选择 500 首；按字段勾选，未勾选字段绝不写入。
- 预览为 Rust dry-run：照常解析/校验/计算 diff，但不写文件。
- 应用逐文件独立事务：单个失败不影响其余文件，报告成功/失败与每项 diff。
- 成功后写入历史并刷新 SQLite 索引；空值表示清空。

### 编辑历史与回滚

- `edit_history` 新增 `after_sha256`、`status`、`undone_at`，数据库版本迁移到 v2。
- 记录事务号、后置 SHA-256、字段 JSON 与备份路径。
- 回滚要求当前文件 SHA-256 等于记录的后置哈希，否则返回 `E_CONFLICT`，绝不覆盖后续外部修改。
- 回滚通过事务层安全替换，并重新索引。

### 引擎与安全边界

- Rust 新增 `batch_edit`、`preview_updates`、`library_record_edit`、`library_edit_history`、
  `library_undo_edit`、`library_song`，FFI 入口共 24 个。
- 批量写入沿用 Phase 2 管线：同目录临时副本 → 格式/标签回读 → 冲突检测 → 原子替换 →
  再次校验；失败时恢复回滚副本。
- 未知标签帧/未选中字段保持原样；M4A `covr` 仍受容器限制（图片类型/描述不可保留）。

## 修改的文件

Rust：

- `crates/music_core/src/metadata/batch.rs`（新增）
- `crates/music_core/src/metadata/write.rs`（preview_updates 等）
- `crates/music_core/src/library/history.rs`（新增）
- `crates/music_core/src/library/db.rs`（schema v2 迁移）
- `crates/music_core/src/library/query.rs`、`mod.rs`
- `crates/music_core/src/api.rs`、`frb_generated.rs`
- `crates/music_core/tests/tag_write.rs`

Flutter：

- `apps/flutter_app/lib/features/tag_editor/tag_editor_page.dart`（新增）
- `apps/flutter_app/lib/features/batch/batch_page.dart`（重写）
- `apps/flutter_app/lib/data/library_repository.dart`
- `apps/flutter_app/lib/core/engine/core_engine.dart`（inspectFile）
- `apps/flutter_app/lib/app/router.dart`、`app/shell.dart`
- `apps/flutter_app/lib/src/rust/*`（重新生成）
- 测试：`test/tag_editor_test.dart`、`test/batch_page_test.dart`、
  `test/support/test_doubles.dart`、`integration_test/core_engine_test.dart`

文档与脚本：`README.md`、`docs/architecture.md`、`docs/phase-4-report.md`、
`scripts/package_windows.ps1`（自动定位 Flutter）。

## 执行的命令与结果

```text
cargo test -p music_core
  → 13 unit + 3 library + 13 tag_write = 29 passed

cargo fmt -p music_core

flutter_rust_bridge_codegen generate
  → bindings include batchEdit / librarySong / libraryRecordEdit /
    libraryEditHistory / libraryUndoEdit

flutter analyze
  → No issues found

flutter test
  → 16 passed

flutter test integration_test/core_engine_test.dart -d windows
  → 8 passed（含真实 MP3 编辑 + 历史回滚）

flutter build windows --release
  → success

scripts/package_windows.ps1
  → zip SHA256 0D832BF968DE032A1B1B2101F54F38E208A63177CEC2DEE8C62DFC9A71F9D76E
```

发布包启动验证：进程存活、窗口标题 `MusicTag Studio`。

## 未完成内容

- Android / iOS 仍未构建验证（本机缺少 Android SDK 与 macOS）。
- 在线元数据（MusicBrainz / Cover Art Archive）属于 Phase 5。
- 文件名 ↔ 标签模板、批量重命名、批量封面属于 Phase 6。
- 自定义任意 key 的写入仍未开放（避免静默丢弃/映射错误）。
- `batch_jobs` 未用于持久化批处理断点；批量为同步逐文件执行。

## 已知问题 / 边界

- M4A `covr` 无法保留图片类型与描述，读回为 `Other`；已在验证逻辑中按格式放宽。
- OGG/OPUS/WAV/AAC 已扩展为可写（真实样本验证）；APE 当前只读，写入返回 `E_UNSUPPORTED_FORMAT`。
- 批量操作逐文件执行，超大库的批处理可能耗时；UI 已禁用重复提交并显示进度。
- 编辑器保存后重新读取标签；若外部程序在保存瞬间改写文件，冲突检测会拒绝并保留原文件。

## 下一阶段计划（Phase 5）

1. Rust 在线模块：MusicBrainz / Cover Art Archive 客户端、User-Agent、超时、重试、限流。
2. SQLite `online_cache` 读写与离线降级。
3. 匹配候选评分、字段差异预览、用户确认后写入。
4. Flutter 在线搜索/匹配页面与封面选择；断网不影响本地库。
