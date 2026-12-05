import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme_mode.dart';
import '../../core/engine/core_engine.dart';
import '../../data/online/online_settings.dart';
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
        const PageHeader(
          eyebrow: 'System',
          title: 'Settings',
          subtitle: 'Engine, appearance, file access and online providers.',
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 44),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 880),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _AppearanceSection(),
                    SizedBox(height: 16),
                    _EngineSection(),
                    SizedBox(height: 16),
                    _FileAccessSection(),
                    SizedBox(height: 16),
                    _OnlineSection(),
                    SizedBox(height: 16),
                    _AboutSection(),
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
      title: 'Appearance',
      description: 'Material 3 theme with a light and a dark palette.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(
                value: ThemeMode.system,
                label: Text('System'),
                icon: Icon(Icons.brightness_auto_rounded, size: 18),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                label: Text('Light'),
                icon: Icon(Icons.light_mode_rounded, size: 18),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                label: Text('Dark'),
                icon: Icon(Icons.dark_mode_rounded, size: 18),
              ),
            ],
            selected: {mode},
            onSelectionChanged: (selection) {
              ref.read(themeModeProvider.notifier).select(selection.first);
            },
          ),
          const SizedBox(height: 10),
          Text(
            'Saved locally with shared_preferences. In-memory selection still '
            'works if preferences are unavailable.',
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
      title: 'Rust engine',
      description:
          'Lofty-backed metadata core, linked through flutter_rust_bridge.',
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
                    'Engine failed to initialise',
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
                _EngineFact(label: 'Version', value: info.version),
                _EngineFact(label: 'Bridge', value: info.engine),
                _EngineFact(
                  label: 'Platform',
                  value: '${info.platform} · ${info.architecture}',
                ),
                _EngineFact(label: 'Build', value: info.buildProfile),
              ],
            ),
            const SizedBox(height: 16),
            Text('Formats', style: theme.textTheme.labelLarge),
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
                  'Proves the transactional writer works on this device, using '
                  'a throwaway file.',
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
        SnackBar(content: Text('Self-test could not run: $error')),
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
      label: Text(_running ? 'Running…' : 'Run self-test'),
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
      title: 'File access',
      description:
          'Desktop uses real filesystem paths. Android and iOS import a '
          'managed copy into the app library so the Rust engine always works '
          'on a verified local file. Original documents are left untouched.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final row in const [
            ('Windows', 'Native file and folder pickers, drag & drop target.'),
            (
              'Android',
              'Storage Access Framework picker; selected files and folders are '
                  'copied into app-managed storage before indexing.',
            ),
            (
              'iOS',
              'UIDocumentPicker / Files with security-scoped access; selected '
                  'items are copied into app-managed storage before indexing.',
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
              label: const Text('Test picker & read tags'),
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
      title: 'Online metadata',
      description:
          'Optional MusicBrainz and Cover Art Archive lookups, off by default. '
          'Offline editing never waits for the network.',
      child: Column(
        children: [
          _ProviderSwitch(
            title: 'MusicBrainz',
            description:
                'Recording, artist, release and year search. One request per '
                'second with a descriptive User-Agent.',
            enabled: settings.musicBrainzEnabled,
            onChanged: (value) => ref
                .read(onlineSettingsProvider.notifier)
                .setMusicBrainzEnabled(value),
          ),
          const SizedBox(height: 8),
          _ProviderSwitch(
            title: 'Cover Art Archive',
            description:
                'Front cover lookup by MusicBrainz release ID, applied as '
                'embedded artwork.',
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
                  'Responses are cached in the local SQLite database for 7 days '
                  '(covers 30 days). Disable a provider and it is never contacted; '
                  'tag writing stays completely local.',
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
      title: 'About MusicTag Studio',
      description:
          'Local-first metadata, SQLite library and safe batch tooling.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Flutter (Material 3, Riverpod, go_router) on top of a Rust metadata '
            'core using Lofty. The SQLite library, verified tag/artwork writer, '
            'editor, batch tools and optional MusicBrainz matching are implemented.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                'App 0.1.2',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                info == null ? 'Engine unavailable' : 'Core ${info.version}',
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
