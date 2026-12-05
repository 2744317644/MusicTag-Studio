import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/engine/core_engine.dart';
import '../../core/utils/formatters.dart';
import '../../data/library_repository.dart';
import '../../l10n/app_localizations.dart';
import '../../src/rust/api.dart' as rust;
import '../shared/empty_state.dart';
import '../shared/page_header.dart';
import '../library/import_actions.dart';
import '../library/song_list.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(coreInfoProvider);
    final initError = ref.watch(engineInitErrorProvider);
    final formats = ref.watch(engineFormatsProvider);

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            eyebrow: 'MusicTag Studio',
            title: context.tr('Your music, your rules.'),
            subtitle: context.tr(
              'A private, offline-first workspace for the tags, covers and '
              'files you already own.',
            ),
            actions: [
              FilledButton.icon(
                onPressed: () => pickAndInspectAudio(context, ref),
                icon: const Icon(Icons.upload_file_rounded, size: 18),
                label: Text(context.tr('Import music')),
              ),
              OutlinedButton.icon(
                onPressed: () => pickMusicFolder(context, ref),
                icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                label: Text(context.tr('Add folder')),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 44),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _HeroCard(formats: formats.length, info: info),
                const SizedBox(height: 22),
                const _FeatureRow(),
                const SizedBox(height: 30),
                const _LibraryPulse(),
                const SizedBox(height: 30),
                const _RecentSection(),
                if (initError != null) ...[
                  const SizedBox(height: 20),
                  _EngineErrorCard(error: initError),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LibraryPulse extends ConsumerWidget {
  const _LibraryPulse();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final stats = ref.watch(statsProvider);
    return stats.when(
      loading: () => const SizedBox.shrink(),
      error: (error, _) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.errorContainer.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          '${context.tr('Library index unavailable')}: $error',
          style: theme.textTheme.bodySmall,
        ),
      ),
      data: (value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.3,
          ),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Wrap(
          spacing: 28,
          runSpacing: 14,
          children: [
            _PulseMetric(
              label: context.tr('Tracks'),
              value: '${value.trackCount}',
            ),
            _PulseMetric(
              label: context.tr('Albums'),
              value: '${value.albumCount}',
            ),
            _PulseMetric(
              label: context.tr('Artists'),
              value: '${value.artistCount}',
            ),
            _PulseMetric(
              label: context.tr('On disk'),
              value: formatBytes(value.totalBytes),
            ),
            _PulseMetric(
              label: context.tr('Favorites'),
              value: '${value.favoriteCount}',
            ),
          ],
        ),
      ),
    );
  }
}

class _PulseMetric extends StatelessWidget {
  const _PulseMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _RecentSection extends ConsumerWidget {
  const _RecentSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final page = ref.watch(
      songsProvider(const SongsQuery(sort: 'added', limit: 5)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                context.tr('Recently added'),
                style: theme.textTheme.titleMedium,
              ),
            ),
            TextButton(
              onPressed: () => context.go('/library'),
              child: Text(context.tr('View all')),
            ),
          ],
        ),
        const SizedBox(height: 6),
        page.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (error, _) => Text('$error'),
          data: (data) {
            if (data.items.isEmpty) {
              return Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.28,
                  ),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: EmptyState(
                  icon: Icons.auto_awesome_motion_rounded,
                  title: context.tr('Your library is waiting'),
                  message: context.tr(
                    'Import audio files or add a folder. The Rust engine '
                    'reads real tags and indexes them into a local SQLite '
                    'library.',
                  ),
                  actions: [
                    FilledButton.tonalIcon(
                      onPressed: () => pickAndInspectAudio(context, ref),
                      icon: const Icon(Icons.file_open_outlined, size: 18),
                      label: Text(context.tr('Import music')),
                    ),
                  ],
                ),
              );
            }
            return Container(
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.22,
                ),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                children: [for (final song in data.items) SongTile(song: song)],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.formats, required this.info});

  final int formats;
  final rust.CoreInfo? info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final showArt = constraints.maxWidth >= 620;
        return Container(
          padding: EdgeInsets.all(showArt ? 30 : 24),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                theme.colorScheme.primary,
                Color.lerp(
                  theme.colorScheme.primary,
                  theme.colorScheme.tertiary,
                  0.55,
                )!,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(28),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'LOCAL ENGINE ${info == null ? '' : 'v${info!.version}'}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.72),
                        letterSpacing: 1.6,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      context.tr('Read tags before\nyou touch anything.'),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: Colors.white,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      context.trArgs(
                        '{count} audio formats recognised by Lofty, wrapped in a '
                        'Rust core that verifies every write byte-for-byte.',
                        {'count': formats},
                      ),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white.withValues(alpha: 0.82),
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Icon(
                          Icons.shield_outlined,
                          size: 16,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            context.tr('No account. No upload. No lock-in.'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (showArt) ...[
                const SizedBox(width: 26),
                const _CoverCluster(),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _CoverCluster extends StatelessWidget {
  const _CoverCluster();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 190,
      height: 160,
      child: Stack(
        children: [
          Positioned(
            right: 0,
            top: 0,
            child: Transform.rotate(
              angle: 0.09,
              child: _cover(
                const LinearGradient(
                  colors: [Color(0xFF14121C), Color(0xFF3E3358)],
                ),
                Icons.nightlife_rounded,
              ),
            ),
          ),
          Positioned(
            left: 4,
            bottom: 0,
            child: Transform.rotate(
              angle: -0.08,
              child: _cover(
                const LinearGradient(
                  colors: [Color(0xFFF0C9A8), Color(0xFFC77D5C)],
                ),
                Icons.wb_twilight_rounded,
                dark: true,
              ),
            ),
          ),
          Positioned(
            left: 56,
            top: 26,
            child: Transform.rotate(
              angle: 0.02,
              child: _cover(
                const LinearGradient(
                  colors: [Color(0xFFCFE3FF), Color(0xFF6A8FBF)],
                ),
                Icons.waves_rounded,
                dark: true,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cover(Gradient gradient, IconData icon, {bool dark = false}) {
    return Container(
      width: 108,
      height: 108,
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 24,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Icon(
        icon,
        size: 40,
        color: dark ? const Color(0xAA1A1720) : Colors.white70,
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = constraints.maxWidth >= 760
            ? (constraints.maxWidth - 24) / 3
            : constraints.maxWidth;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: itemWidth,
              child: _FeatureCard(
                icon: Icons.graphic_eq_rounded,
                title: context.tr('Rust tag engine'),
                body: context.tr(
                  'One metadata model for MP3, FLAC, M4A, OGG, OPUS, WAV, '
                  'APE and AAC.',
                ),
              ),
            ),
            SizedBox(
              width: itemWidth,
              child: _FeatureCard(
                icon: Icons.verified_user_outlined,
                title: context.tr('Safe by design'),
                body: context.tr(
                  'Temp-file validation, hash checks and rollback copies '
                  'before a file is replaced.',
                ),
              ),
            ),
            SizedBox(
              width: itemWidth,
              child: _FeatureCard(
                icon: Icons.cloud_off_rounded,
                title: context.tr('Works offline'),
                body: context.tr(
                  'Your library, tags and covers never depend on a server '
                  'or an account.',
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              size: 20,
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(
                  body,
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
    );
  }
}

class _EngineErrorCard extends StatelessWidget {
  const _EngineErrorCard({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, color: theme.colorScheme.error),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('Rust engine failed to load'),
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                SelectableText('$error', style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
