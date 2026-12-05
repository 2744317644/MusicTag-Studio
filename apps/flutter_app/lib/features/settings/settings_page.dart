import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/locale_controller.dart';
import '../../app/theme_mode.dart';
import '../../core/engine/core_engine.dart';
import '../../data/online/online_settings.dart';
import '../../l10n/app_localizations.dart';
import '../diagnostics/storage_self_test_dialog.dart';
import '../library/import_actions.dart';
import '../shared/page_header.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          eyebrow: context.tr('System'),
          title: context.tr('Settings'),
          subtitle: context.tr(
            'Engine, appearance, file access and online providers.',
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 44),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 880),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _AppearanceSection(),
                    const SizedBox(height: 16),
                    const _LanguageSection(),
                    const SizedBox(height: 16),
                    const _EngineSection(),
                    const SizedBox(height: 16),
                    const _FileAccessSection(),
                    const SizedBox(height: 16),
                    const _OnlineSection(),
                    const SizedBox(height: 16),
                    const _AboutSection(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String description;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.24,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(
                    alpha: 0.6,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _AppearanceSection extends ConsumerWidget {
  const _AppearanceSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final mode = ref.watch(themeModeProvider);
    return _SettingsCard(
      icon: Icons.palette_outlined,
      title: context.tr('Appearance'),
      description: context.tr(
        'Material 3 theme with a light and a dark palette.',
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<ThemeMode>(
            segments: [
              ButtonSegment(
                value: ThemeMode.system,
                label: Text(context.tr('System')),
                icon: const Icon(Icons.brightness_auto_rounded, size: 18),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                label: Text(context.tr('Light')),
                icon: const Icon(Icons.light_mode_rounded, size: 18),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                label: Text(context.tr('Dark')),
                icon: const Icon(Icons.dark_mode_rounded, size: 18),
              ),
            ],
            selected: {mode},
            onSelectionChanged: (selection) {
              ref.read(themeModeProvider.notifier).select(selection.first);
            },
          ),
          const SizedBox(height: 10),
          Text(
            context.tr(
              'Saved locally with shared_preferences. In-memory selection still '
              'works if preferences are unavailable.',
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _LanguageSection extends ConsumerWidget {
  const _LanguageSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final current = ref.watch(localeProvider)?.languageCode ?? 'system';
    return _SettingsCard(
      icon: Icons.translate_rounded,
      title: context.tr('Language'),
      description: context.tr(
        'Choose the interface language. "System" follows the operating system.',
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<String>(
            segments: [
              ButtonSegment(
                value: 'system',
                label: Text(context.tr('System default')),
                icon: const Icon(Icons.settings_suggest_outlined, size: 18),
              ),
              const ButtonSegment(value: 'en', label: Text('English')),
              const ButtonSegment(value: 'zh', label: Text('简体中文')),
            ],
            selected: {current},
            onSelectionChanged: (selection) {
              final value = selection.first;
              ref
                  .read(localeProvider.notifier)
                  .select(value == 'system' ? null : Locale(value));
            },
          ),
          const SizedBox(height: 10),
          Text(
            context.tr(
              'The choice is saved on this device and applied immediately.',
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _EngineSection extends ConsumerWidget {
  const _EngineSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final info = ref.watch(coreInfoProvider);
    final formats = ref.watch(engineFormatsProvider);
    final initError = ref.watch(engineInitErrorProvider);

    return _SettingsCard(
      icon: Icons.memory_rounded,
      title: context.tr('Rust engine'),
      description: context.tr(
        'Lofty-backed metadata core, linked through flutter_rust_bridge.',
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (initError != null)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('Engine failed to initialise'),
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.onErrorContainer,
                    ),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    '$initError',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onErrorContainer,
                    ),
                  ),
                ],
              ),
            )
          else if (info != null) ...[
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _EngineFact(label: context.tr('Version'), value: info.version),
                _EngineFact(label: context.tr('Bridge'), value: info.engine),
                _EngineFact(
                  label: context.tr('Platform'),
                  value: '${info.platform} · ${info.architecture}',
                ),
                _EngineFact(
                  label: context.tr('Build'),
                  value: info.buildProfile,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(context.tr('Formats'), style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final format in formats)
                  Tooltip(
                    message: format.extensions
                        .map((extension) => '.$extension')
                        .join(', '),
                    child: Chip(
                      label: Text(format.label),
                      labelStyle: theme.textTheme.labelSmall,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  context.tr(
                    'Proves the transactional writer works on this device, using '
                    'a throwaway file.',
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              _SelfTestButton(enabled: initError == null),
            ],
          ),
        ],
      ),
    );
  }
}

class _EngineFact extends StatelessWidget {
  const _EngineFact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              letterSpacing: 1,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(value, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}

class _SelfTestButton extends ConsumerStatefulWidget {
  const _SelfTestButton({required this.enabled});

  final bool enabled;

  @override
  ConsumerState<_SelfTestButton> createState() => _SelfTestButtonState();
}

class _SelfTestButtonState extends ConsumerState<_SelfTestButton> {
  bool _running = false;

  Future<void> _run() async {
    setState(() => _running = true);
    try {
      final report = await Future(
        () => ref.read(coreEngineProvider).runStorageSelfTest(),
      );
      if (!mounted) return;
      setState(() => _running = false);
      await showDialog<void>(
        context: context,
        builder: (_) => StorageSelfTestDialog(report: report),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.trArgs('Self-test could not run: {error}', {
              'error': error,
            }),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: widget.enabled && !_running ? _run : null,
      icon: _running
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.verified_user_outlined, size: 18),
      label: Text(
        _running ? context.tr('Running…') : context.tr('Run self-test'),
      ),
    );
  }
}

class _FileAccessSection extends ConsumerWidget {
  const _FileAccessSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return _SettingsCard(
      icon: Icons.folder_open_rounded,
      title: context.tr('File access'),
      description: context.tr(
        'Desktop uses real filesystem paths. Android and iOS import a '
        'managed copy into the app library so the Rust engine always works '
        'on a verified local file. Original documents are left untouched.',
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final row in [
            (
              context.tr('Windows'),
              context.tr('Native file and folder pickers, drag & drop target.'),
            ),
            (
              context.tr('Android'),
              context.tr(
                'Storage Access Framework picker; selected files and folders are '
                'copied into app-managed storage before indexing.',
              ),
            ),
            (
              context.tr('iOS'),
              context.tr(
                'UIDocumentPicker / Files with security-scoped access; selected '
                'items are copied into app-managed storage before indexing.',
              ),
            ),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 78,
                    child: Text(
                      row.$1,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      row.$2,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => pickAndInspectAudio(context, ref),
              icon: const Icon(Icons.file_open_outlined, size: 18),
              label: Text(context.tr('Test picker & read tags')),
            ),
          ),
        ],
      ),
    );
  }
}

class _OnlineSection extends ConsumerWidget {
  const _OnlineSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(onlineSettingsProvider);
    return _SettingsCard(
      icon: Icons.cloud_outlined,
      title: context.tr('Online metadata'),
      description: context.tr(
        'Optional MusicBrainz and Cover Art Archive lookups, off by default. '
        'Offline editing never waits for the network.',
      ),
      child: Column(
        children: [
          _ProviderSwitch(
            title: context.tr('MusicBrainz'),
            description: context.tr(
              'Recording, artist, release and year search. One request per '
              'second with a descriptive User-Agent.',
            ),
            enabled: settings.musicBrainzEnabled,
            onChanged: (value) => ref
                .read(onlineSettingsProvider.notifier)
                .setMusicBrainzEnabled(value),
          ),
          const SizedBox(height: 8),
          _ProviderSwitch(
            title: context.tr('Cover Art Archive'),
            description: context.tr(
              'Front cover lookup by MusicBrainz release ID, applied as '
              'embedded artwork.',
            ),
            enabled: settings.coverArtEnabled,
            onChanged: (value) => ref
                .read(onlineSettingsProvider.notifier)
                .setCoverArtEnabled(value),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 15,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  context.tr(
                    'Responses are cached in the local SQLite database for 7 days '
                    '(covers 30 days). Disable a provider and it is never contacted; '
                    'tag writing stays completely local.',
                  ),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProviderSwitch extends StatelessWidget {
  const _ProviderSwitch({
    required this.title,
    required this.description,
    required this.enabled,
    required this.onChanged,
  });

  final String title;
  final String description;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Switch(value: enabled, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _AboutSection extends ConsumerWidget {
  const _AboutSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final info = ref.watch(coreInfoProvider);
    return _SettingsCard(
      icon: Icons.graphic_eq_rounded,
      title: context.tr('About MusicTag Studio'),
      description: context.tr(
        'Local-first metadata, SQLite library and safe batch tooling.',
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.tr(
              'Flutter (Material 3, Riverpod, go_router) on top of a Rust metadata '
              'core using Lofty. The SQLite library, verified tag/artwork writer, '
              'editor, batch tools and optional MusicBrainz matching are implemented.',
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                'App 0.1.9',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                info == null
                    ? context.tr('Engine unavailable')
                    : 'Core ${info.version}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
