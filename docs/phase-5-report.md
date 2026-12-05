# Phase 5 报告：在线元数据（MusicBrainz + Cover Art Archive）

## 已完成内容

- **MusicBrainz 录音搜索**：按标题、艺术家、专辑构造 Lucene 查询，解析 `recordings`、
  `artist-credit`、首个 release、年份、时长、score，按匹配分数排序。
- **Cover Art Archive 封面**：读取 release 的图片列表，front 优先；下载前要求 HTTPS，
  限制 12 MB，并校验 PNG/JPEG 文件签名。
- **缓存**：Rust SQLite `online_cache` 新增 `cache_get/cache_put/cache_clear`，搜索缓存
  7 天、封面缓存 30 天；过期数据自动忽略，`prefix` 清理可清空单个 provider。
- **限速与错误**：所有请求至少间隔 1 秒；统一项目 User-Agent；503 与网络异常转为可读的
  `OnlineMetadataException`，不崩溃、不影响离线功能。
- **开关**：设置页新增 MusicBrainz 与 Cover Art Archive 独立开关，默认关闭，持久化到
  SharedPreferences；关闭后不会创建网络请求。
- **编辑器集成**：工具栏 “Find online metadata” 打开搜索对话框；选中结果后只回填标题、
  艺术家、专辑、年份、音轨等草稿字段，封面进入待保存状态，界面提示需人工确认后保存。
  在线结果不会自动写入文件。
- **Android**：主 manifest 增加 `INTERNET` 权限；iOS 无需额外 ATS 配置（全部 HTTPS）。

## 修改的文件

### Rust

- `crates/music_core/src/library/query.rs`：`cache_get` / `cache_put` / `cache_clear`。
- `crates/music_core/src/library/mod.rs`：导出缓存函数。
- `crates/music_core/src/api.rs`：`online_cache_get` / `online_cache_put` / `online_cache_clear`。
- `crates/music_core/tests/library.rs`：缓存往返、TTL 与按前缀清理测试。
- `crates/music_core/src/frb_generated.rs`：重新生成的 FFI 代码。

### Flutter

- `lib/data/online/online_metadata.dart`：模型、Dio HTTP 客户端、SQLite 缓存适配器、
  1 秒限速器、MusicBrainz/Cover Art Archive 服务。
- `lib/data/online/online_settings.dart`：开关状态与 SharedPreferences 持久化。
- `lib/data/online/online_providers.dart`：HTTP 客户端、服务、开关的 Riverpod provider。
- `lib/data/library_repository.dart`：新增 `cacheGet/cachePut/cacheClear`。
- `lib/features/tag_editor/metadata_search_dialog.dart`：搜索、候选列表、封面选择。
- `lib/features/tag_editor/tag_editor_page.dart`：在线搜索入口、草稿回填、封面待保存。
- `lib/features/settings/settings_page.dart`：在线 provider 开关与说明。
- `lib/src/rust/api.dart`、`frb_generated*.dart`：重新生成。
- `android/app/src/main/AndroidManifest.xml`：`INTERNET` 权限。
- `pubspec.yaml`：版本 `0.1.1+2`。

### 测试

- `test/online_metadata_test.dart`：搜索解析/排序/缓存、查询 URI、CAA 解析、封面校验、限速。
- `test/metadata_search_dialog_test.dart`：搜索、选择、返回草稿；错误留在对话框。
- `test/tag_editor_test.dart`：在线结果 staged 但不自动保存。
- `test/app_shell_test.dart`：开关持久化。
- `test/support/test_doubles.dart`：内存缓存实现。
- `integration_test/core_engine_test.dart`：真实 SQLite 缓存往返/清理。
- `integration_test/online_live_test.dart`：可选真实 MusicBrainz 搜索（`RUN_ONLINE=true`）。

## 执行的命令

```powershell
cargo fmt -p music_core
cargo test -p music_core
cd apps/flutter_app
flutter_rust_bridge_codegen generate
flutter analyze
flutter test
flutter test integration_test/core_engine_test.dart -d windows
flutter test integration_test/online_live_test.dart -d windows --dart-define=RUN_ONLINE=true
flutter build windows --release
```

## 测试结果

- Rust：**30 passed**（13 单元 + 4 音乐库 + 13 真实格式写入）。
- Flutter 静态检查：`No issues found!`
- Flutter 单元/Widget 测试：**25 passed**。
- Windows 真实 FFI 集成测试：**8 passed**（含 SQLite 缓存往返与清理）。
- 真实 MusicBrainz 联网测试：**1 passed**（搜索 “Yesterday” / The Beatles，返回真实候选）。
- Cover Art Archive 实网下载：**未通过本机网络验证**。`coverartarchive.org` 返回 307 指向
  `archive.org`，本机到该域名持续超时；解析、缓存与字节校验由单元测试覆盖，应用会显示
  可读错误并保持离线可用。

## 发布 v0.1.1

- 标签：`v0.1.1`，提交 `f208bdf`。
- GitHub Actions 运行 `47478076375`：Windows、Android、iOS 与 Release 全部成功。
- Release：https://github.com/2744317644/MusicTag-Studio/releases/tag/v0.1.1
- 资源 SHA-256：
  - `MusicTagStudio-0.1.1-windows-x64.zip`：`9e49a9b062242b3c3d985b6a6d7429999e8b92b5e553ab76522754ff5516cf30`
  - `MusicTagStudio-0.1.1-android.apk`：`40e945d53b0f52d688fcddd204b07afb51d0a7ec90c8e1d6566f5fc86ff4d3b9`
  - `MusicTagStudio-0.1.1-ios-unsigned.ipa`：`d0e9ac298303e15057f299307628a53952a0de5330c241f96dfe5e3b7d2e15c3`
- Android APK 由固定发布密钥签名，CI 校验证书 SHA-256 为
  `96f2045921399aee667167fa611c13c0ed8050a41fb2d3e74aad0c7010f47a5c`；iOS 包为
  `Payload/Runner.app` 结构，根目录不含 `_CodeSignature`，即未签名 IPA。

## 未完成内容

- 未做 Android/iOS 真机上的在线搜索与封面显示验证（本机无 Android SDK / macOS）。
- 未增加手动“重试”按钮；MusicBrainz 503 时需用户关闭再打开对话框重试。
- 未支持 release-group 封面回退（当 release 没有封面时，可尝试 release-group）。
- `batch_jobs` 断点续跑、SAF/security-scoped 文件访问仍属于后续阶段。

## 已知问题

1. **Cover Art Archive 网络依赖**：JSON 与图片最终位于 `archive.org`；在受限网络下会超时。
   这是外部可达性问题，不是解析错误；应用不会崩溃或阻塞标签编辑。
2. **限速**：仅做最小 1 秒间隔，没有指数退避；连续 503 时显示错误。
3. **匹配策略**：当前按 MusicBrainz score 排序，未做本地模糊匹配或专辑/艺术家实体合并；
   用户仍需人工确认每个字段。
4. **在线开关默认关闭**：符合离线优先原则；首次使用需在设置页开启。

## 下一阶段计划（Phase 6）

- 文件名模板与标签字段互转（`{artist} - {title}` 等），批量重命名预览与冲突策略。
- 封面批量补齐、字段规范化、大小写/空白清理。
- 重命名后的 SQLite 路径更新、编辑历史与回滚适配。
- 仍然保持本地优先、可预览、不覆盖未确认修改。
