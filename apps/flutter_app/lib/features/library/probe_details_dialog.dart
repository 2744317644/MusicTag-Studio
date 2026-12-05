import 'package:flutter/material.dart';

import '../../core/utils/formatters.dart';
import '../../l10n/app_localizations.dart';
import '../../src/rust/api.dart' as rust;

class ProbeDetailsDialog extends StatelessWidget {
  const ProbeDetailsDialog({
    super.key,
    required this.probe,
    this.selectionCount = 1,
  });

  final rust.AudioProbe probe;
  final int selectionCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 780,
          maxHeight: MediaQuery.sizeOf(context).height * 0.84,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(26, 22, 18, 16),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      Icons.audio_file_rounded,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          probe.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${probe.formatLabel} · ${formatBytes(probe.fileSize)}'
                          '${selectionCount > 1 ? ' · $selectionCount files selected' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('Close'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(26, 20, 26, 24),
                children: [
                  if (probe.warnings.isNotEmpty) ...[
                    _WarningBanner(warnings: probe.warnings),
                    const SizedBox(height: 18),
                  ],
                  _SectionTitle(title: context.tr('Technical properties')),
                  const SizedBox(height: 12),
                  _InfoGrid(
                    entries: [
                      ('Duration', formatDuration(probe.durationMs)),
                      (
                        'Overall bitrate',
                        formatBitrate(probe.overallBitrateKbps),
                      ),
                      ('Audio bitrate', formatBitrate(probe.audioBitrateKbps)),
                      ('Sample rate', formatSampleRate(probe.sampleRateHz)),
                      (
                        'Bit depth',
                        probe.bitDepth == null ? '—' : '${probe.bitDepth} bit',
                      ),
                      (
                        'Channels',
                        probe.channels == null ? '—' : '${probe.channels}',
                      ),
                      (
                        'Tag types',
                        probe.tagTypes.isEmpty
                            ? 'None'
                            : probe.tagTypes.join(', '),
                      ),
                      ('Artwork', '${probe.artwork.length} picture(s)'),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _SectionTitle(title: context.tr('Tags')),
                  const SizedBox(height: 8),
                  _TagRow('Title', displayOrDash(probe.title)),
                  _TagRow('Artist', displayOrDash(probe.artist)),
                  _TagRow('Album', displayOrDash(probe.album)),
                  _TagRow('Album artist', displayOrDash(probe.albumArtist)),
                  _TagRow('Genre', displayOrDash(probe.genre)),
                  _TagRow('Year', probe.year?.toString() ?? '—'),
                  _TagRow(
                    'Track',
                    formatTrack(probe.trackNumber, probe.trackTotal),
                  ),
                  _TagRow(
                    'Disc',
                    formatTrack(probe.discNumber, probe.discTotal),
                  ),
                  _TagRow('Composer', displayOrDash(probe.composer)),
                  _TagRow('Conductor', displayOrDash(probe.conductor)),
                  _TagRow('Publisher', displayOrDash(probe.publisher)),
                  _TagRow('Copyright', displayOrDash(probe.copyright)),
                  _TagRow('BPM', probe.bpm?.toString() ?? '—'),
                  _TagRow('ISRC', displayOrDash(probe.isrc)),
                  _TagRow('Comment', displayOrDash(probe.comment)),
                  if (probe.artwork.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    _SectionTitle(title: context.tr('Embedded artwork')),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final picture in probe.artwork)
                          Chip(
                            avatar: const Icon(Icons.image_outlined, size: 18),
                            label: Text(
                              '${picture.pictureType} · ${picture.mimeType} · '
                              '${formatBytes(picture.byteLength)}',
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (probe.extraTags.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Theme(
                      data: theme.copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        childrenPadding: const EdgeInsets.only(bottom: 8),
                        title: Text(
                          'All raw tag entries (${probe.extraTags.length})',
                          style: theme.textTheme.titleSmall,
                        ),
                        children: [
                          for (final tag in probe.extraTags.take(120))
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 180,
                                    child: Text(
                                      tag.rawKey,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      tag.value,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (probe.extraTags.length > 120)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                'Only the first 120 entries are shown.',
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Text(
                    probe.path,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Read-only inspection. Tag writing arrives with the Phase 2 '
                    'engine and will use the same verified-write pipeline.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FilledButton.tonal(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(context.tr('Close')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        letterSpacing: 1.4,
        fontWeight: FontWeight.w700,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _InfoGrid extends StatelessWidget {
  const _InfoGrid({required this.entries});

  final List<(String, String)> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 600 ? 4 : 2;
        final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final entry in entries)
              Container(
                width: width,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.4,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.$1,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.$2,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _TagRow extends StatelessWidget {
  const _TagRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WarningBanner extends StatelessWidget {
  const _WarningBanner({required this.warnings});

  final List<String> warnings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            color: theme.colorScheme.onTertiaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final warning in warnings)
                  Text(
                    warning,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onTertiaryContainer,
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
