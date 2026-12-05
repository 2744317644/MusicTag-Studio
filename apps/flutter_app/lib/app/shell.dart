import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/engine/core_engine.dart';
import '../core/utils/formatters.dart';
import '../data/library_repository.dart';
import '../features/library/song_list.dart';
import '../features/shared/empty_state.dart';
import '../l10n/app_localizations.dart';
import '../src/rust/api.dart' as rust;
import 'destinations.dart';

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.state, required this.child});

  final GoRouterState state;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 900) {
          return _DesktopShell(
            currentPath: state.uri.path,
            showInspector: constraints.maxWidth >= 1240,
            child: child,
          );
        }
        return _MobileShell(currentPath: state.uri.path, child: child);
      },
    );
  }
}

class _DesktopShell extends StatelessWidget {
  const _DesktopShell({
    required this.currentPath,
    required this.showInspector,
    required this.child,
  });

  final String currentPath;
  final bool showInspector;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: 252, child: _Sidebar(currentPath: currentPath)),
          VerticalDivider(
            width: 1,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
          Expanded(child: child),
          if (showInspector) ...[
            VerticalDivider(
              width: 1,
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(width: 320, child: _InspectorPanel()),
          ],
        ],
      ),
    );
  }
}

class _MobileShell extends StatelessWidget {
  const _MobileShell({required this.currentPath, required this.child});

  final String currentPath;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(child: child),
      bottomNavigationBar: NavigationBar(
        selectedIndex: mobileIndexForPath(currentPath),
        onDestinationSelected: (index) {
          context.go(mobileDestinations[index].path);
        },
        destinations: [
          for (final destination in mobileDestinations)
            NavigationDestination(
              icon: Icon(destination.icon),
              selectedIcon: Icon(destination.selectedIcon),
              label: context.tr(destination.label),
            ),
        ],
      ),
    );
  }
}

class _Sidebar extends ConsumerWidget {
  const _Sidebar({required this.currentPath});

  final String currentPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final info = ref.watch(coreInfoProvider);
    final sections = <String, List<AppDestination>>{};
    for (final destination in libraryDestinations) {
      final section = destination.section.isEmpty
          ? (sections.isEmpty ? 'Collection' : sections.keys.last)
          : destination.section;
      sections.putIfAbsent(section, () => []).add(destination);
    }

    return Container(
      color: theme.colorScheme.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        theme.colorScheme.primary,
                        theme.colorScheme.tertiary,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.graphic_eq_rounded,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MusicTag',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    Text(
                      'STUDIO',
                      style: theme.textTheme.labelSmall?.copyWith(
                        letterSpacing: 2.4,
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 9,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              children: [
                for (final entry in sections.entries) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 16, 12, 6),
                    child: Text(
                      context.tr(entry.key).toUpperCase(),
                      style: theme.textTheme.labelSmall?.copyWith(
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.8,
                        ),
                      ),
                    ),
                  ),
                  for (final destination in entry.value)
                    _SidebarTile(
                      destination: destination,
                      selected: currentPath == destination.path,
                    ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer.withValues(
                  alpha: 0.28,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.offline_bolt_rounded,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      info == null
                          ? context.tr('Rust engine unavailable')
                          : '${context.tr('Local engine')} · v${info.version}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarTile extends StatelessWidget {
  const _SidebarTile({required this.destination, required this.selected});

  final AppDestination destination;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Material(
        color: selected
            ? theme.colorScheme.primaryContainer.withValues(alpha: 0.55)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: () => context.go(destination.path),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  selected ? destination.selectedIcon : destination.icon,
                  size: 20,
                  color: selected
                      ? theme.colorScheme.onPrimaryContainer
                      : theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    context.tr(destination.label),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? theme.colorScheme.onPrimaryContainer
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectedTrack extends ConsumerWidget {
  const _SelectedTrack({required this.song});

  final rust.SongRow song;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cover = song.artworkPath == null ? null : File(song.artworkPath!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: cover != null && cover.existsSync()
                ? Image.file(cover, fit: BoxFit.cover)
                : Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          theme.colorScheme.primaryContainer,
                          theme.colorScheme.tertiaryContainer,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: Icon(
                      Icons.album_rounded,
                      size: 74,
                      color: theme.colorScheme.onPrimaryContainer.withValues(
                        alpha: 0.5,
                      ),
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          songDisplayTitle(song),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          [song.artist, song.album].whereType<String>().join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            IconButton.filledTonal(
              tooltip: context.tr(
                song.isFavorite ? 'Remove favorite' : 'Add favorite',
              ),
              onPressed: () async {
                final repository = await ref.read(
                  libraryRepositoryProvider.future,
                );
                repository.setFavorite(song.id, !song.isFavorite);
                ref.read(libraryRevisionProvider.notifier).bump();
              },
              icon: Icon(
                song.isFavorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                size: 19,
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () =>
                  ref.read(selectedSongProvider.notifier).select(null),
              child: Text(context.tr('Clear')),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _InspectorRow(
          label: context.tr('Format'),
          value: song.formatId.toUpperCase(),
        ),
        _InspectorRow(
          label: context.tr('Duration'),
          value: formatDuration(
            song.durationMs == null ? null : BigInt.from(song.durationMs!),
          ),
        ),
        _InspectorRow(
          label: context.tr('Bitrate'),
          value: formatBitrate(song.bitrateKbps),
        ),
        _InspectorRow(
          label: context.tr('Sample rate'),
          value: formatSampleRate(song.sampleRateHz),
        ),
        if (song.year != null)
          _InspectorRow(label: context.tr('Year'), value: '${song.year}'),
        if (song.trackNumber != null)
          _InspectorRow(
            label: context.tr('Track'),
            value: '${song.trackNumber}',
          ),
        if (song.genre != null)
          _InspectorRow(label: context.tr('Genre'), value: song.genre!),
        const SizedBox(height: 8),
        SelectableText(
          song.path,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () => context.push('/editor/${song.id}'),
            icon: const Icon(Icons.edit_outlined),
            label: Text(context.tr('Edit tags')),
          ),
        ),
      ],
    );
  }
}

class _InspectorRow extends StatelessWidget {
  const _InspectorRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _InspectorPanel extends ConsumerWidget {
  const _InspectorPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final info = ref.watch(coreInfoProvider);
    final formats = ref.watch(engineFormatsProvider);
    final song = ref.watch(selectedSongProvider);

    return Container(
      color: theme.colorScheme.surface,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('Inspector'),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Icon(
                  Icons.tune_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (song == null) ...[
              AspectRatio(
                aspectRatio: 1,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        theme.colorScheme.primaryContainer.withValues(
                          alpha: 0.5,
                        ),
                        theme.colorScheme.tertiaryContainer.withValues(
                          alpha: 0.35,
                        ),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Icon(
                    Icons.album_rounded,
                    size: 74,
                    color: theme.colorScheme.onPrimaryContainer.withValues(
                      alpha: 0.45,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                context.tr('No track selected'),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              Text(
                context.tr(
                  'Select a song in your library to inspect and edit its tags here.',
                ),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
            ] else
              _SelectedTrack(song: song),
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 18),
            Text(context.tr('Engine'), style: theme.textTheme.labelLarge),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.4,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: info == null
                              ? theme.colorScheme.error
                              : const Color(0xFF2FBF71),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          info == null
                              ? context.tr('Unavailable')
                              : context.tr('Rust core online'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (info != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'v${info.version} · ${info.platform}/${info.architecture}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (formats.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(context.tr('Formats'), style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final format in formats)
                    Chip(
                      label: Text(format.id.toUpperCase()),
                      labelStyle: theme.textTheme.labelSmall,
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            const Divider(),
            const SizedBox(height: 16),
            EmptyState(
              compact: true,
              icon: Icons.verified_user_outlined,
              title: context.tr('Safe writes'),
              message: context.tr(
                'Replacements are verified byte-for-byte and keep a rollback copy.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
