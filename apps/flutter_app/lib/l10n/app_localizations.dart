import 'package:flutter/material.dart';

/// Lightweight English/Simplified-Chinese localizations.
///
/// English source strings double as keys. This keeps call sites readable and
/// guarantees a safe English fallback if a phrase has not been translated yet.
class AppLocalizations {
  const AppLocalizations(this.locale);

  final Locale locale;

  static const supportedLocales = <Locale>[Locale('en'), Locale('zh')];

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  bool get isChinese => locale.languageCode == 'zh';

  String tr(String english) => isChinese ? (_zh[english] ?? english) : english;

  String trArgs(String english, Map<String, Object> arguments) {
    var result = tr(english);
    for (final entry in arguments.entries) {
      result = result.replaceAll('{${entry.key}}', '${entry.value}');
    }
    return result;
  }

  static AppLocalizations of(BuildContext context) =>
      Localizations.of<AppLocalizations>(context, AppLocalizations) ??
      const AppLocalizations(Locale('en'));

  static const Map<String, String> _zh = <String, String>{
    // Navigation and shell
    'Home': '首页',
    'All Songs': '全部歌曲',
    'Albums': '专辑',
    'Artists': '艺术家',
    'Genres': '流派',
    'Folders': '文件夹',
    'Recently Added': '最近添加',
    'Recently Edited': '最近编辑',
    'Favorites': '收藏',
    'Batch Edit': '批量编辑',
    'Batch': '批量',
    'Search': '搜索',
    'Settings': '设置',
    'Overview': '概览',
    'Collection': '音乐库',
    'Tools': '工具',
    'System': '系统',
    'Library': '音乐库',
    'Inspector': '详情',
    'Engine': '引擎',
    'Formats': '格式',
    'No track selected': '未选择歌曲',
    'Select a song in your library to inspect and edit its tags here.':
        '在音乐库中选择一首歌曲，即可在此查看并编辑标签。',
    'Rust core online': 'Rust 核心已连接',
    'Unavailable': '不可用',
    'Rust engine unavailable': 'Rust 引擎不可用',
    'Safe writes': '安全写入',
    'Replacements are verified byte-for-byte and keep a rollback copy.':
        '替换前进行逐字节校验，并保留可回滚副本。',
    'Clear': '清除',
    'Edit tags': '编辑标签',
    'Format': '格式',
    'Duration': '时长',
    'Bitrate': '码率',
    'Sample rate': '采样率',
    'Year': '年份',
    'Track': '音轨',
    'Genre': '流派',
    'Add favorite': '添加收藏',
    'Remove favorite': '取消收藏',

    // Workspace
    'File': '文件',
    'Edit': '编辑',
    'View': '视图',
    'Toggle theme': '切换主题',
    'Help': '帮助',
    'Open folder...': '打开文件夹…',
    'Import files...': '导入文件…',
    'Select all': '全选',
    'Clear selection': '清除选择',
    'Set front cover': '设置封面',
    'Rename': '重命名',
    'Normalize': '规范化',
    'Front cover': '封面',
    'Rename from tags': '按标签重命名',
    'Normalize text': '文本规范化',
    'Tag sources': '标签源',
    'Open folder': '打开文件夹',
    'Open a music folder to begin': '打开一个音乐文件夹开始',
    'Files are listed directly from the folder. Tags, covers and lyrics stay on this device.':
        '直接列出文件夹中的文件。标签、封面和歌词都保存在本机。',
    'Filter title, artist, album...': '过滤标题、艺术家、专辑…',
    'Scanning folder and reading tags...': '正在扫描文件夹并读取标签…',
    'Scanned {total} files: {added} added, {updated} updated, {skipped} unchanged.':
        '已扫描 {total} 个文件：新增 {added}，更新 {updated}，未变化 {skipped}。',
    'Could not open folder: {error}': '无法打开文件夹：{error}',
    'Could not load songs: {error}': '无法加载歌曲：{error}',
    'Select a track to edit its tags': '选择一首歌曲以编辑标签',
    'Save tags': '保存标签',
    'Folder': '文件夹',
    'Album artist': '专辑艺术家',
    'This platform did not provide a readable folder path.':
        '此平台没有提供可读取的文件夹路径。',
    '{count} selected': '已选 {count} 首',
    '{count} tracks': '{count} 首',

    // Home
    'Your music, your rules.': '你的音乐，由你掌控。',
    'A private, offline-first workspace for the tags, covers and files you already own.':
        '一个私有、离线优先的工作空间，管理你已有的标签、封面和文件。',
    'Import music': '导入音乐',
    'Add folder': '添加文件夹',
    'Tracks': '歌曲',
    'On disk': '占用空间',
    'Recently added': '最近添加',
    'View all': '查看全部',
    'Your library is waiting': '音乐库正等待你的加入',
    'Import audio files or add a folder. The Rust engine reads real tags and indexes them into a local SQLite library.':
        '导入音频文件或添加文件夹。Rust 引擎会读取真实标签并建立本地 SQLite 索引。',
    'Read tags before\nyou touch anything.': '先读取标签，\n再安全修改。',
    'No account. No upload. No lock-in.': '无需账号，不上传，不被锁定。',
    'Rust tag engine': 'Rust 标签引擎',
    'One metadata model for MP3, FLAC, M4A, OGG, OPUS, WAV, APE and AAC.':
        '统一处理 MP3、FLAC、M4A、OGG、OPUS、WAV、APE 和 AAC 的元数据。',
    'Safe by design': '安全优先',
    'Temp-file validation, hash checks and rollback copies before a file is replaced.':
        '替换文件前进行临时文件校验、哈希检查和回滚副本。',
    'Works offline': '离线可用',
    'Your library, tags and covers never depend on a server or an account.':
        '音乐库、标签和封面不依赖服务器或账号。',
    'Rust engine failed to load': 'Rust 引擎加载失败',

    // Library
    'Your local index is empty. Import files or scan a folder.':
        '本地索引为空。请导入文件或扫描文件夹。',
    'Reading your local index…': '正在读取本地索引…',
    'Your local index could not be opened.': '无法打开本地索引。',
    'No indexed songs yet': '尚无已索引歌曲',
    'Import music files or add a folder to build the local SQLite library. Nothing is uploaded, and the index can always be rebuilt from your files.':
        '导入音乐文件或添加文件夹以建立本地 SQLite 音乐库。不会上传任何内容，索引随时可由文件重建。',
    'Search titles, artists, albums…': '搜索标题、艺术家、专辑…',
    'Sort': '排序',
    'Title': '标题',
    'Artist': '艺术家',
    'Album': '专辑',
    'Added': '添加时间',
    'Edited': '编辑时间',
    'Library unavailable': '音乐库不可用',
    'No tracks yet': '暂无歌曲',
    'Import music or add a folder to build your local library.':
        '导入音乐或添加文件夹以建立本地音乐库。',

    // Batch, search, settings
    'Previewing changes…': '正在预览更改…',
    'Writing tags safely…': '正在安全写入标签…',
    'Find tracks in your local library first.': '先在本地音乐库中查找歌曲。',
    'Appearance': '外观',
    'Rust engine': 'Rust 引擎',
    'File access': '文件访问',
    'Online metadata': '在线元数据',
    'About': '关于',
    'Version': '版本',
    'Bridge': '桥接',
    'Platform': '平台',
    'Build': '构建',
    'Language': '语言',
    'System default': '跟随系统',
    'English': 'English',
    'Simplified Chinese': '简体中文',
    'Theme': '主题',
    'Light': '浅色',
    'Dark': '深色',
    'Choose the interface language. "System" follows the operating system.':
        '选择界面语言。“跟随系统”将使用操作系统语言。',
    'The choice is saved on this device and applied immediately.':
        '所选语言保存在本机并立即生效。',
    'Material 3 theme with a light and a dark palette.':
        'Material 3 主题，提供浅色和深色配色。',
    'Saved locally with shared_preferences. In-memory selection still works if preferences are unavailable.':
        '通过 shared_preferences 保存在本地。若偏好设置不可用，本次会话内仍会生效。',
    'Lofty-backed metadata core, linked through flutter_rust_bridge.':
        '基于 Lofty 的元数据核心，通过 flutter_rust_bridge 接入。',
    'Engine failed to initialise': '引擎初始化失败',
    'Proves the transactional writer works on this device, using a throwaway file.':
        '使用临时文件验证事务写入器在本设备上正常工作。',
    'Run self-test': '运行自检',
    'Running…': '正在运行…',
    'Self-test could not run: {error}': '无法运行自检：{error}',
    'Native file and folder pickers, drag & drop target.': '原生文件和文件夹选择器，支持拖放。',
    'Storage Access Framework picker; selected files and folders are copied into app-managed storage before indexing.':
        '使用存储访问框架选择器；选中的文件和文件夹会先复制到应用管理的存储中再建立索引。',
    'UIDocumentPicker / Files with security-scoped access; selected items are copied into app-managed storage before indexing.':
        '使用 UIDocumentPicker / 文件应用的安全作用域访问；选中的项目会先复制到应用管理的存储中再建立索引。',
    'Desktop uses real filesystem paths. Android and iOS import a managed copy into the app library so the Rust engine always works on a verified local file. Original documents are left untouched.': '桌面端使用真实文件路径。Android 和 iOS 会将副本导入应用音乐库，确保 Rust 引擎始终处理经过验证的本地文件，原文件不会被修改。',
    'Test picker & read tags': '测试选择器并读取标签',
    'Recording, artist, release and year search. One request per second with a descriptive User-Agent.':
        '搜索录音、艺术家、发行版和年份。每秒最多一个请求，并附带说明性 User-Agent。',
    'Front cover lookup by MusicBrainz release ID, applied as embedded artwork.':
        '通过 MusicBrainz 发行版 ID 查找正面封面，并写入内嵌封面。',
    'Responses are cached in the local SQLite database for 7 days (covers 30 days). Disable a provider and it is never contacted; tag writing stays completely local.':
        '响应会缓存到本地 SQLite 数据库 7 天（封面 30 天）。停用某个提供商后不会再访问它；标签写入始终完全在本地完成。',
    'About MusicTag Studio': '关于 MusicTag Studio',
    'Local-first metadata, SQLite library and safe batch tooling.':
        '本地优先的元数据、SQLite 音乐库和安全批量工具。',
    'Flutter (Material 3, Riverpod, go_router) on top of a Rust metadata core using Lofty. The SQLite library, verified tag/artwork writer, editor, batch tools and optional MusicBrainz matching are implemented.': 'Flutter（Material 3、Riverpod、go_router）结合基于 Lofty 的 Rust 元数据核心。已实现 SQLite 音乐库、可验证的标签/封面写入、编辑器、批量工具和可选的 MusicBrainz 匹配。',
    'Engine unavailable': '引擎不可用',
    'Track number': '音轨号',
    'Track total': '音轨总数',
    'Disc number': '碟号',
    'Disc total': '碟总数',
    'Composer': '作曲',
    'Conductor': '指挥',
    'Publisher': '发行方',
    'Copyright': '版权',
    'Grouping': '分组',
    'Encoded by': '编码者',
    'Comment': '备注',
    'Lyrics': '歌词',
    'Separate multiple artists with ;': '多个艺术家请用 ; 分隔',
    'Save': '保存',
    'Saving...': '正在保存…',
    'Unsaved': '未保存',
    'Back': '返回',
    'Find online metadata': '查找在线元数据',
    'Undo': '撤销',
    'Redo': '重做',
    'Edit history': '编辑历史',
    'Writes are verified byte-for-byte': '每次写入都经过逐字节验证',
    'Basic information': '基本信息',
    'Only changed fields are written.': '仅写入更改过的字段。',
    'Numbering': '编号',
    'Track and disc positions. Empty clears the value.': '音轨和碟片位置。留空将清除该值。',
    'Credits & flags': '参与人员与标记',
    'Composer, rights and technical metadata.': '作曲、版权和技术元数据。',
    'Compilation': '合辑',
    'Marks this track as part of a compilation.': '将此曲目标记为合辑的一部分。',
    'Rating': '评分',
    'Notes': '备注',
    'Comments and synchronized lyrics.': '评论和同步歌词。',
    'Cover art': '封面',
    'Front cover · JPG or PNG': '正面封面 · JPG 或 PNG',
    'Add cover': '添加封面',
    'Replace cover': '替换封面',
    'Other tags in this file': '文件中的其他标签',
    '{count} additional entries are preserved untouched. Custom-key writing is not enabled yet.':
        '另有 {count} 个条目原样保留。暂不支持写入自定义键。',
    '{count} embedded pictures · first is shown': '内嵌 {count} 张图片 · 显示第一张',
    'Save these changes?': '保存这些更改？',
    'Only the fields below are written. All other tags and unknown frames are preserved.':
        '仅写入以下字段，其他标签和未知帧会原样保留。',
    'A verified backup is created before the file is replaced.':
        '替换文件前会创建经过验证的备份。',
    'Cancel': '取消',
    'Save changes': '保存更改',
    'No changes to save.': '没有需要保存的更改。',
    'clear': '清除',
    'Save failed: {error}': '保存失败：{error}',
    'Cover images must be smaller than 12 MB.': '封面图片必须小于 12 MB。',
    'Edit reverted from the verified backup.': '已从经过验证的备份恢复此次编辑。',
    'Revert failed: {error}': '恢复失败：{error}',
    'No saved edits for this file yet.': '此文件还没有已保存的编辑记录。',
    'Close': '关闭',
    'Revert this edit?': '恢复此次编辑？',
    'Revert': '恢复',
    'Discard unsaved changes?': '放弃未保存的更改？',
    'Keep editing': '继续编辑',
    'Discard': '放弃',
    'Back to library': '返回音乐库',
    'Scan finished with issues': '扫描完成，但存在问题',
    'Library updated': '音乐库已更新',
    'Scanned': '已扫描',
    'Updated': '更新',
    'Skipped': '跳过',
    'Removed': '移除',
    'Failed': '失败',
    '{ms} ms': '{ms} 毫秒',
    'Finished in {ms} ms.': '耗时 {ms} 毫秒。',
    'Done': '完成',
    'Select at least one track.': '请至少选择一首曲目。',
    'Choose at least one field to change.': '请至少选择一个要更改的字段。',
    '{field} must be a number.': '{field} 必须是数字。',
    'Apply to {count} tracks?': '应用到 {count} 首曲目？',
    'Only these fields will be written. Every file gets an independent verified transaction and a backup.':
        '仅写入这些字段。每个文件都有独立的事务验证和备份。',
    'Apply': '应用',
    'The picker returned document URIs without filesystem paths.':
        '选择器返回了没有文件系统路径的文档 URI。',
    'No readable audio files were returned by the picker.': '选择器没有返回可读取的音频文件。',
    'The platform could not materialize the selected files.': '平台无法复制选中的文件。',
    'Could not import the selected files: {error}': '无法导入选中的文件：{error}',
    'Indexed, but could not read the selected file: {error}':
        '已建立索引，但无法读取选中的文件：{error}',
    'Indexing {count} files…': '正在为 {count} 个文件建立索引…',
    'Imported {count} managed copies. The original files were not modified.':
        '已导入 {count} 个托管副本，原文件未被修改。',
    'Importing a managed copy of the selected folder…': '正在导入所选文件夹的托管副本…',
    'No readable audio files were found in that folder.': '该文件夹中没有可读取的音频文件。',
    'Indexing {count} managed files…': '正在为 {count} 个托管文件建立索引…',
    'Imported {count} managed copies from that folder. The original files were not modified.':
        '已从该文件夹导入 {count} 个托管副本，原文件未被修改。',
    'Scanning {path}…': '正在扫描 {path}…',
    'Could not scan the folder: {error}': '无法扫描文件夹：{error}',
    'Cover art: remove': '封面：移除',
    'Cover art: {op}': '封面：{op}',
    'The pre-edit backup will be restored after verifying the file has not changed since the edit.':
        '确认文件在编辑后未被修改，然后恢复编辑前的备份。',
    'This editor has changes that have not been written to the file.':
        '编辑器中的更改尚未写入文件。',
    'Remove': '移除',
    'File not found': '找不到文件',
    'Error: {error}': '错误：{error}',
    'Cover images must be 12 MB or smaller.': '封面图片必须小于 12 MB。',
    'Choose a PNG or JPEG image.': '请选择 PNG 或 JPEG 图片。',
    'Set front cover on {count} file(s)?': '为 {count} 个文件设置正面封面？',
    'Existing front covers are replaced; other artwork types are kept. Each file is written with its own verified transaction and backup.':
        '现有正面封面会被替换，其他类型封面保留。每个文件都使用独立的事务校验和备份。',
    'Apply cover': '应用封面',
    'Front cover applied': '正面封面已应用',
    'Cover pass finished': '封面处理完成',
    '{count} of {total} file(s) updated.': '已更新 {count}/{total} 个文件。',
    'Could not apply the cover: {error}': '无法应用封面：{error}',
    'Batch operation failed: {error}': '批量操作失败：{error}',
    'Looking for covers on Cover Art Archive...': '正在 Cover Art Archive 查找封面…',
    'Cover': '封面',
    'No cover': '无封面',
    'Batch tools': '批量工具',
    'Filename': '文件名',
    'Chinese': '中文',
    'Export embedded lyrics as .lrc files, or import .lrc files with the same base name as each song.':
        '将内嵌歌词导出为 .lrc，或导入与歌曲同名的 .lrc 文件。',
    'Export lyrics': '导出歌词',
    'Import LRC folder': '导入 LRC 文件夹',
    'Extract the first embedded picture of each song. Files are named after artist and album, and never overwrite an existing file.':
        '提取每首歌的第一张内嵌图片，按艺术家和专辑命名，不会覆盖已有文件。',
    'Extract covers': '提取封面',
    'Write tags from the file name. Supported tokens: %artist%, %title%, %album%, %albumartist%, %track%, %year%, %genre%.': '从文件名写入标签。支持 %artist%、%title%、%album%、%albumartist%、%track%、%year%、%genre%。',
    'Filename template': '文件名模板',
    '{name} does not match this template.': '{name} 与模板不匹配。',
    'Preview: {fields}': '预览：{fields}',
    'Write filename to tags': '文件名写入标签',
    'Convert common Chinese characters in title, artist, album, album artist, genre, composer and comment. This is character-level conversion, not regional word localisation.':
        '转换标题、艺术家、专辑、专辑艺术家、流派、作曲家和注释中的常用繁简体字符。这是字符级转换，不是地区用词本地化。',
    'Simplified': '简体',
    'Traditional': '繁体',
    'Convert to Simplified': '转换为简体',
    'Convert to Traditional': '转换为繁体',
    '{succeeded} succeeded · {failed} failed':
        '成功 {succeeded} 首 · 失败 {failed} 首',
    'This platform returned a document URI without a filesystem path. Use a desktop folder for local batch files.':
        '此平台返回了没有文件系统路径的文档 URI。本地批量文件请使用桌面文件夹。',
    'Lyrics & LRC': '歌词与 LRC',
    'Filename to tags': '文件名写入标签',
    'Traditional / Simplified': '繁简转换',
    'Auto-match tags': '自动匹配标签',
    'MusicBrainz is disabled. Enable it in Settings → Online metadata before auto-matching.':
        'MusicBrainz 未启用。请先在“设置 → 在线元数据”中开启。',
    'Searching MusicBrainz... {done}/{total}':
        '正在搜索 MusicBrainz… {done}/{total}',
    'Review the matches. {matched} of {total} tracks have a candidate.':
        '请检查匹配结果。{total} 首中有 {matched} 首找到候选。',
    'No candidate': '无候选',
    'Choose match': '选择匹配',
    'Apply {count}': '应用 {count} 首',
    '{written} track(s) updated, {failed} failed.':
        '已更新 {written} 首，失败 {failed} 首。',
    'Clear tags?': '清除标签？',
    'All writable tags will be removed from {count} file(s). A verified backup is created before each write.':
        '将清除 {count} 个文件的所有可写标签。每次写入前都会创建校验备份。',
    'Clear tags': '清除标签',
    'Clear tags...': '清除标签…',
    'Cleared tags: {succeeded} succeeded, {failed} failed.':
        '清除完成：成功 {succeeded} 首，失败 {failed} 首。',
    'Could not clear tags: {error}': '无法清除标签：{error}',
  };
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'en' || locale.languageCode == 'zh';

  @override
  Future<AppLocalizations> load(Locale locale) async =>
      AppLocalizations(locale);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

extension AppLocalizationsContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);

  String tr(String english) => l10n.tr(english);

  String trArgs(String english, Map<String, Object> arguments) =>
      l10n.trArgs(english, arguments);
}
