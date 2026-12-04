# Phase 2 报告 — 元数据引擎（MP3 / FLAC / M4A 写入）

日期：2026-12-04

范围：真实标签写入、封面读写、校验事务、逐格式测试、FFI 与 Windows 集成测试。
本阶段只交付“引擎”，单曲编辑器 UI 属于 Phase 4；所有写入结果均通过重新读取真实文件验证，不使用 Mock。

## 已完成内容

1. **Rust 写入引擎**（`crates/music_core/src/metadata/write.rs`）
   - 支持 MP3、FLAC、M4A 三种容器写入；其余格式明确返回 `E_UNSUPPORTED_FORMAT`，不静默降级。
   - 字段：Title、Artist、Album、Album Artist、Genre、Year、Track/Disc Number/Total、Composer、Conductor、Publisher、Copyright、Comment、Lyrics、BPM、ISRC、Compilation、Encoder、Grouping、Rating。
   - 多值字段：Artist、Album Artist、Genre、Composer、Comment；M4A 多值也已用真实样本验证。
   - ID3v2.4 为默认；源文件是 ID3v2.3 时保持 v2.3；仅有 ID3v1 的文件会新增 ID3v2 标签。
   - 未选择的字段不会被覆盖；未知/未修改标签项由 Lofty 原对象保留。
   - Rating 使用 `POPM` / `RATING` / `rate`，0 表示清除，1–5 星；非法值显式报错。
   - BPM：ID3/MP4 使用整数帧，Vorbis Comments 回退为文本 `BPM`，读取端两种都兼容。
2. **封面读写**
   - 读取：`readArtwork(path, index)` 返回原始字节，UI 不需要一次拉取全部大图。
   - 写入：`clear` / `remove` / `add` / `replace`；支持 PNG/JPEG、图片类型、描述；写入前按文件签名校验 MIME，声明与字节不一致时拒绝。
   - 已知格式边界：MP4 `covr` 不保存图片类型与描述，读回为 `Other` + 空描述；MP3/FLAC 保留。
3. **安全写入管线**
   - SHA-256 快照 → 同格式临时副本 → Lofty 修改并保存 → 重新读取并逐字段/逐封面比对 → `transaction::replace_bytes_checked` → 最终再读。
   - 支持 `expected_sha256` 乐观并发控制；文件被外部修改时返回 `E_CONFLICT`，原文件零字节变化（测试覆盖）。
   - 可选持久备份；备份内容哈希与实际原文件一致（测试覆盖）。
   - 临时文件损坏、字段无法写回、封面不一致都会在替换前失败，不触碰原文件。
4. **FFI**
   - 新增 `saveTagEdit(request)`、`readArtwork(path, index)`；`AudioProbe` 增加 `rating`。
   - 重新生成 flutter_rust_bridge 绑定（`lib/src/rust/*`、`frb_generated.rs`）。
   - `CoreEngine` 抽象与 `RustCoreEngine` 已接入两个新入口；Widget 测试替身同步更新。
5. **真实样本**
   - `scripts/generate_test_assets.py` 用 PyAV 生成 3 秒 44.1 kHz 立体声正弦波，得到真实 MP3 / FLAC / M4A，以及 600×600 PNG/JPEG 封面。
   - 每个测试把样本复制到临时目录后修改，不污染仓库内的样本。
6. **文档与构建**
   - Windows Release 重新构建成功，Phase 2 引擎已编入可执行文件。
   - README / 架构文档更新；本报告记录兼容矩阵和未完成项。

## 修改的文件

**Rust**
- `crates/music_core/src/api.rs`（写入/封面 DTO、`rating`、FFI 入口）
- `crates/music_core/src/metadata/mod.rs`（rating 读取、多值读取、接入 write 模块）
- `crates/music_core/src/metadata/write.rs`（新增，完整写入与校验）
- `crates/music_core/src/frb_generated.rs`（生成）
- `crates/music_core/src/transaction/mod.rs`（`cargo fmt` 格式化）
- `crates/music_core/tests/tag_write.rs`（新增，11 个真实格式测试）

**Flutter**
- `apps/flutter_app/lib/core/engine/core_engine.dart`（`saveTagEdit` / `readArtwork`）
- `apps/flutter_app/lib/src/rust/{api,frb_generated,frb_generated.io,frb_generated.web}.dart`（生成）
- `apps/flutter_app/test/support/test_doubles.dart`
- `apps/flutter_app/integration_test/core_engine_test.dart`（新增 2 个真实 FFI 写入/冲突测试）

**脚本 / 资产 / 文档**
- `scripts/generate_test_assets.py`
- `test_assets/samples/{silence.mp3,silence.flac,silence.m4a,cover.png,cover.jpg}`
- `README.md`、`docs/architecture.md`、`docs/phase-2-report.md`
- `.gitignore`（忽略本地 PyAV 依赖目录）

## 执行的命令

| 命令 | 结果 |
| --- | --- |
| `cargo fmt -p music_core` | 通过 |
| `cargo test -p music_core` | 13 单元 + 11 写入测试，全部通过 |
| `flutter_rust_bridge_codegen generate` | Done（重新生成绑定） |
| `flutter analyze` | No issues found |
| `flutter test` | 11 个单元/Widget 测试通过 |
| `flutter test integration_test/core_engine_test.dart -d windows` | 6 个真实 FFI 测试通过 |
| `flutter build windows --release` | 成功（47.9s） |
| `scripts/package_windows.ps1` | 成功，生成 Phase 2 免安装包（SHA-256 `259139C9...F1B12F`） |

## 测试结果

**Rust（24 个）**

- 13 个单元测试：格式识别、扩展名、WAV 探测、文件不存在/非音频拒绝、事务哈希/冲突/回滚等。
- 11 个真实文件测试：
  1. MP3 全字段 + 中文/Unicode + 多值 + 封面新增
  2. FLAC 多值与未修改 Vorbis 字段保留
  3. M4A 封面新增/替换/清除
  4. 过期哈希被拒绝且原文件不变
  5. 不支持的 OGG 写入被拒绝
  6. 未知字段值被拒绝
  7. 可选备份内容与原文件一致
  8. ID3v2.3 文件写后仍为 v2.3
  9. ID3v1-only 文件升级为 ID3v2
  10. 未选择字段、ID3 未知帧、封面保留
  11. 三种格式的统一核心字段往返（含 Rating）；M4A 多值艺术家由同一组多值测试覆盖。

**Flutter / FFI（17 个）**

- 11 个 Widget/单元测试：桌面/移动 Shell、主题切换、格式化、探测详情、存储自检。
- 6 个 Windows 集成测试：
  - 引擎身份 + 8 格式目录
  - 真实 WAV 探测
  - SHA-256 快照
  - 真实 MP3 写入（中文标题、多艺术家、专辑/音轨/年份、PNG 封面），写后 FFI 重读一致
  - 过期哈希拒绝（`E_CONFLICT`）且原文件不变
  - 真实事务自检

## 格式兼容矩阵（Phase 2 写入）

| 格式 | 写入 | 多值 | Rating | BPM | 封面类型/描述 | 备注 |
| --- | --- | --- | --- | --- | --- | --- |
| MP3 | ✅ ID3v2.4 / 保留 v2.3 | ✅ | ✅ POPM | ✅ 整数帧 | ✅ | ID3v1-only 自动升级；未知帧保留 |
| FLAC | ✅ Vorbis Comments | ✅ | ✅ RATING | ✅ 文本 BPM | ✅ | 未修改字段保留 |
| M4A | ✅ ilst | ✅ | ✅ rate | ✅ tmpo | ❌ 读回 Other/空描述 | MP4 covr 规范限制 |
| OGG / OPUS / WAV / APE / AAC | 只读 | — | — | — | — | 待后续阶段补齐写入矩阵 |

## 未完成内容

- OGG、OPUS、WAV、APE、AAC 的写入：当前明确拒绝，不是“已支持”。
- 新增任意自定义标签键（如用户自定义 `MY_FIELD`）：Lofty 的高层 `ItemKey` 没有任意键写入 API；当前只保证未修改项保留。需要按容器做底层帧/Vorbis/ilst 写入，计划在 Phase 4/6 与自定义字段 UI 一起设计。
- 单曲编辑器 UI、封面预览、差异对比 UI：Phase 4。
- 大封面/大文件跨 FFI 的分块或文件句柄方案：当前封面字节一次返回，后续按需优化。
- Android / iOS 构建与 SAF / Security-Scoped 写入：本机缺 Android SDK 与 macOS，未验证。

## 已知问题

1. `runStorageSelfTest` 仍是同步 FFI；Phase 2 新写入入口 `saveTagEdit` 为异步，不会阻塞 UI isolate。自检会在后续改为异步。
2. MP4 封面类型/描述无法保留（格式限制，已在测试中明确断言，不假装成功）。
3. 生成代码会产生 `unexpected cfg condition name: frb_expand` 警告；上游已知，无功能影响。
4. MP3 同时存在 ID3v2 与 ID3v1 时，写入只更新主标签；旧 ID3v1 可能保留旧值。后续编辑器需要提供“清理旧版标签”选项。
5. PowerShell 将 cargo 的 stderr 警告显示为错误并以 1 退出；以 `test result: ok` 为准，测试本身没有失败。

## 下一阶段计划（Phase 3）

1. Drift/SQLite schema 与迁移：music_files、albums、artists、genres、artworks、folders、scan_history、edit_history、batch_jobs、online_cache、favorites、app_settings。
2. 文件夹/多文件导入与增量扫描（mtime + size，必要时哈希），检测外部修改。
3. 专辑/艺术家/流派聚合，All Songs / Albums / Artists 等真实列表，搜索、排序、筛选、虚拟滚动。
4. 扫描结果接入真实 Rust 探测；封面缩略图缓存。
5. 为扫描、增量、聚合、迁移编写可重复测试，并用真实样本目录验证。
