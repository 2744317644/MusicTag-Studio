# MusicTag Studio 架构设计

版本：Phase 2 落地版（2026-12-04）
原则：Offline first · Local first · Cross platform · Data safety

## 1. 总体分层

```
Flutter UI (Material 3 / Riverpod / go_router)
        │  CoreEngine 抽象接口
        ▼
flutter_rust_bridge 2.13（生成 Dart ↔ Rust 绑定）
        │
        ▼
music_core (Rust crate)
  ├─ api          仅暴露 FFI DTO 与入口
  ├─ formats      扩展名 / Lofty FileType → AudioFormat
  ├─ metadata     Lofty Probe 读取；write 子模块负责校验写入
  ├─ library      rusqlite schema、增量扫描、聚合查询
  ├─ transaction  哈希、备份、临时写入、冲突检测、回滚
  └─ error        统一错误码（E_*）
        │
        ├─ 本地文件（Windows 路径 / SAF URI / Security-Scoped URL）
        └─ SQLite 音乐库（Rust rusqlite，可重建）
```

设计约束：

- 标签规则只存在于 Rust，Dart 不复制一套元数据逻辑。
- Rust 领域模块（formats/metadata/transaction）不依赖 Flutter，可 `cargo test` 独立验证。
- 生成目录 `apps/flutter_app/lib/src/rust/` 与 `crates/music_core/src/frb_generated.rs` 禁止手改。

## 2. FFI 表面（当前）

| 函数 | 同步 | 说明 |
| --- | --- | --- |
| `coreInfo()` | ✅ | 版本、引擎名、平台、架构、构建 profile |
| `formatCatalog()` | ✅ | 8 种格式的 id/label/extensions |
| `acceptedExtensions()` | ✅ | 文件选择器允许的扩展名 |
| `probeAudioFile(path)` | ❌ | 读取真实文件：技术属性、标签、封面、警告 |
| `inspectFile(path)` | ❌ | 文件快照：大小、mtime、SHA-256 |
| `saveTagEdit(request)` | ❌ | 真实标签/封面写入：临时副本 → 校验 → 事务替换 |
| `readArtwork(path, index)` | ❌ | 按索引读取封面原始字节 |
| `libraryScan(dbPath, rootPath, artworkDir, force)` | ❌ | 递归增量扫描并写入 SQLite |
| `libraryImportFiles(dbPath, paths, artworkDir)` | ❌ | 索引显式选择的文件 |
| `libraryStats / librarySongs / libraryAlbums / libraryArtists / libraryGenres / libraryFolders` | ✅ | 从 SQLite 查询统计、歌曲、聚合列表（limit/offset） |
| `libraryAlbumTracks / librarySetFavorite / libraryRemoveFolder` | ✅ | 专辑曲目、收藏切换、移除已索引文件夹 |
| `onlineCacheGet / onlineCachePut / onlineCacheClear` | ✅ | 在线元数据缓存读取、写入（带 TTL）、按前缀清理 |
| `runStorageSelfTest()` | ✅ | 在临时目录执行真实写入/校验/冲突回滚自检 |

错误以 `"E_XXX: message"` 字符串跨 FFI，Dart 侧可直接展示，后续可映射为本地化文案。

## 3. 元数据读取

`metadata::read_probe` 使用 Lofty `Probe::open(...).guess_file_type().read()`：

- 技术属性：时长、码率、采样率、位深、声道。
- 主标签（首个非空）：标题/艺术家/专辑/流派/年份/音轨/碟片/注释。
- 扩展字段：Album Artist、Composer、Conductor、Publisher、Copyright、Lyrics、ISRC、Grouping、Encoder、BPM、Compilation。
- 所有原始标签项按 `map_key` + `Debug key` 输出，未知字段不丢弃。
- 内嵌图片输出 MIME、类型、描述、字节数；不把大图跨 FFI 传给 UI。
- 警告：无标签、仅 ID3v1（建议升级到 ID3v2）。
- Rating 从 `Popularimeter` 读取（1–5 星）；BPM 同时兼容整数帧与 Vorbis 文本。

### 标签与封面写入（Phase 2）

`metadata::write::edit_tags` 的固定顺序：

1. 校验字段白名单与值（Rating 0–5、BPM 非负整数、年份四位）。
2. 快照 + 可选 `expected_sha256` 并发检查。
3. 复制原文件为同扩展名临时副本；原文件不打开写入。
4. 在副本上修改 Lofty 主标签（必要时创建 ID3v2）、替换/新增/删除封面。
5. 重新读取副本，逐字段与逐封面比对；失败则删除副本并返回错误。
6. `transaction::replace_bytes_checked` 安装副本（再次冲突检查、回滚副本、写后哈希）。
7. 最终重新读取目标文件，生成 `TagDiff` 返回。

MP3 默认 ID3v2.4，源标签是 v2.3 时沿用 v2.3；ID3v1-only 文件会新增 v2 标签。
MP4 `covr` 不保存图片类型/描述，因此 M4A 读回为 `Other` + 空描述，这是格式边界并在测试中断言。

### 格式兼容边界（Lofty 0.25.5）

MP3 / FLAC / M4A / OGG / OPUS / WAV / APE / AAC 均可读取；写入已开放 MP3、FLAC、M4A、OGG、OPUS、WAV、AAC 七种真实样本验证的格式，APE 在 `edit_tags` 入口返回 `E_UNSUPPORTED_FORMAT`。部分容器对非主标签标准只读（例如 FLAC 内嵌 ID3v2），任何不支持字段都显式报错，不静默丢弃。完整矩阵见 `docs/phase-2-report.md`。

## 4. 安全写入事务

`transaction::replace_bytes_checked(path, bytes, expected)`：

1. 拒绝符号链接；校验目标存在且为普通文件。
2. 记录原文件快照（size / mtime / SHA-256）。
3. 同目录创建回滚副本；可选持久备份（默认开启，写入后校验哈希）。
4. 写临时文件 → `sync_all` → 重读哈希校验。
5. 再次快照原文件；与调用方 `expected` 不一致 → `E_CONFLICT`（防止覆盖外部修改）。
6. rename 替换（Windows 对 PermissionDenied / Interrupted 重试 4 次）。
7. 写后重新读取目标哈希；不一致则用回滚副本恢复并返回 `E_VERIFICATION`。
8. 返回 `TransactionReport`（transaction_id、字节数、SHA-256、备份路径、verified）。

平台没有原子 rename 时，同目录回滚副本 + 写后校验作为回退；任何中间失败都不留下半写文件。

### 4.1 批量编辑、编辑器与历史（Phase 4）

- 编辑器只提交与磁盘不同的字段；保存前展示 diff，保存时把当前 SHA-256 作为 `expected`。
- 批量编辑使用同一 `edit_tags`：dry-run 只调用 `preview_updates` 计算 diff，不写临时文件；
  应用时逐文件独立事务，失败不影响后续文件，报告聚合成功/失败与 diff。
- `edit_history` 记录事务号、后置 SHA-256、字段 JSON、备份路径；回滚要求当前哈希与后置哈希
  一致，否则 `E_CONFLICT`，然后调用事务层从备份恢复并重新索引。
- UI 的撤销/重做是编辑器内草稿级操作；历史回滚是写入后、跨会话的磁盘级操作，两者不混淆。

## 5. 平台文件访问

Dart `PlatformFileAccess` 统一选择器，返回 `PickedAudioFile{uri, name, path?, sizeBytes}`：

- Windows：选择器返回普通路径，Rust 直接读写。
- Android：Storage Access Framework 文档 URI，需要持久化授权；`path == null` 时 UI 明确提示，Phase 3 通过平台通道读取文档描述符（不绕过 SAF）。
- iOS：UIDocumentPicker + Security-Scoped Resource；Phase 3 在 Swift 平台插件中配对 `startAccessingSecurityScopedResource` / `stop...`，禁止假设普通路径可用。

已知限制：本阶段只实现“选择 + 读取标签”，尚未持久化目录授权；批量写入前必须完成授权生命周期管理。

## 6. 数据库（Phase 3 已实现）

SQLite 由 Rust `rusqlite`（bundled）管理，与音乐文件分离，可随时重建：

- `folders`：已扫描根目录与最后扫描时间。
- `music_files`：路径/格式/大小/mtime、标签快照、专辑外键、封面缓存路径、收藏。
- `albums`、`artists`、`genres` + `file_artists` / `file_genres` 多值关联。
- `favorites`、`scan_history`、`edit_history`（Phase 4 使用，schema v2 含 `after_sha256` /
  `status` / `undone_at`）；`online_cache` 由 Phase 5 使用（key/payload/expires_at）；
  `batch_jobs`、`app_settings` 表已建立，业务写入留给后续 Phase。
- `PRAGMA user_version` 迁移；`foreign_keys=ON`、WAL、busy_timeout。

扫描语义：递归跳过隐藏目录/`@eaDir` 等系统目录；按 size + mtime 增量跳过；
`force` 强制重读；读取 `metadata::read_probe` 后 upsert 专辑/艺术家/流派；
首张封面按 SHA-256 缓存；扫描后删除根目录下已不存在的记录。
查询使用白名单排序字段、LIKE 多字段搜索、limit/offset 分页。

数据库位置由 Flutter 通过 `path_provider` 解析：应用支持目录下
`library/music_library.sqlite3` 与 `library/artwork/`，再作为路径传入 Rust。

## 7. 在线服务（Phase 5 已实现）

网络层在 Dart（Dio），离线标签引擎保持无网络依赖；缓存写入 Rust 管理的 SQLite：

- `MusicBrainzMetadataService`：录音搜索（标题/艺术家/专辑）、按 score 排序；封面列表来自
  Cover Art Archive；`DioOnlineHttpClient` 统一 User-Agent、超时、503/断网可读错误。
- `RequestThrottle` 保证请求间隔 ≥ 1 秒；搜索缓存 7 天、封面缓存 30 天，键为
  `mb:search:*` / `caa:release:*`，经 `onlineCacheGet/Put/Clear` 落到 `online_cache`。
- 设置页可分别关闭 MusicBrainz 与 Cover Art Archive，默认关闭；关闭时不发起网络请求。
- 选择结果只回填编辑器草稿并标记未保存，必须人工保存才进入已验证写入管线。
- 封面下载限制 HTTPS、≤12 MB，并校验 PNG/JPEG 文件签名。

已知边界：`coverartarchive.org` 会 307 重定向到 `archive.org`，部分网络不可达；应用会
显示错误并保持离线可用，不做静默失败。

## 8. UI 结构

- 桌面 ≥900px：左侧导航（252px）+ 内容 + 右侧检查器（≥1240px）。
- 移动：NavigationBar（Home / Library / Search / Batch / Settings）。
- 主题：Material 3，seed `#7C5CFF`，深浅色持久化到 SharedPreferences。
- 页面：Home（真实统计/最近添加）、All Songs（搜索/排序）、Albums（网格+详情）、
  Artists/Genres/Folders/Recently Added/Recently Edited/Favorites、Search（本地索引）、
  Batch、Settings；桌面检查器显示选中曲目与技术属性。
- Settings 内置真实诊断：引擎信息、格式目录、文件选择 + 标签读取、存储安全自检。

## 9. 分阶段路线

| Phase | 内容 | 验收 |
| --- | --- | --- |
| 1 ✅ | 工程、FFI、主题、导航、文件选择、读取/事务验证 | Windows 构建 + 真实集成测试 |
| 2 ✅ | MP3/FLAC/M4A 标签写入、封面读写、格式矩阵测试（后扩展至 7 种） | 30 Rust（13 写入）+ 8 Windows FFI 测试，真实文件改后重读一致 |
| 3 ✅ | 导入、扫描、SQLite 索引、聚合、搜索 | 30 Rust + 8 Windows FFI 测试；真实样本建库并检索 |
| 4 ✅ | 单曲/批量编辑、封面、dry-run 预览、历史回滚 | 30 Rust（13 写入）+ 8 Windows FFI + 25 Widget；真实编辑/回滚 |
| 5 ✅ | MusicBrainz / Cover Art Archive、匹配、缓存、限速、开关 | 单元/Widget + 真实联网搜索；断网不影响核心 |
| 6 | 文件名↔标签、批量重命名、规范化 | 预览 + 冲突策略 |
| 7 | 三端文件访问、权限失效、后台恢复、长任务 | 三端实机验证 |
| 8 | 自动化/UI/完整性/性能测试、安装包、发布文档 | 三端可构建发布 |

## 10. 已知风险

- Android SAF 与 iOS Security-Scoped 路径不能直接交给 Rust，需要平台通道传递文件描述符或临时物化副本；Phase 3 的扫描入口目前只接受真实文件系统路径，SAF URI 会明确提示，必须在 Phase 7 完成授权与读取层。
- Lofty 对个别格式的标签标准存在只读边界；当前已用真实样本建立 MP3/FLAC/M4A/OGG/OPUS/WAV/AAC 七种写入矩阵，APE 只读。
- 大文件/大封面跨 FFI 传输需分块或文件句柄方案，当前只传元数据。
- Cover Art Archive 的图片/JSON 最终位于 `archive.org`；该域名在部分网络不可达，必须保留离线路径与明确错误提示。
- Windows 构建依赖 cargokit 的绝对 manifest 路径修正（见 `windows/CMakeLists.txt`），升级插件时需回归。
