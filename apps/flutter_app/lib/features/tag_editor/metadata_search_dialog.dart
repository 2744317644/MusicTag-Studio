import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/online/online_metadata.dart';
import '../../data/online/online_providers.dart';
import '../../data/online/online_settings.dart';
import '../../l10n/app_localizations.dart';

/// Searches MusicBrainz and optionally fetches a Cover Art Archive image.
/// Returns only a staged selection; nothing is written until the editor saves.
class MetadataSearchDialog extends ConsumerStatefulWidget {
  const MetadataSearchDialog({
    super.key,
    required this.initialTitle,
    required this.initialArtist,
    required this.initialAlbum,
  });

  final String initialTitle;
  final String initialArtist;
  final String initialAlbum;

  @override
  ConsumerState<MetadataSearchDialog> createState() =>
      _MetadataSearchDialogState();
}

class _MetadataSearchDialogState extends ConsumerState<MetadataSearchDialog> {
  late final TextEditingController _title = TextEditingController(
    text: widget.initialTitle,
  );
  late final TextEditingController _artist = TextEditingController(
    text: widget.initialArtist,
  );
  late final TextEditingController _album = TextEditingController(
    text: widget.initialAlbum,
  );

  bool _searching = false;
  bool _applying = false;
  String? _error;
  String? _coverError;
  List<OnlineTrackCandidate> _tracks = const [];
  OnlineTrackCandidate? _selected;
  List<OnlineCover> _covers = const [];
  int? _coverIndex;
  bool _loadingCovers = false;

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    _album.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final settings = ref.read(onlineSettingsProvider);
    if (!settings.musicBrainzEnabled) {
      setState(() {
        _error =
            'MusicBrainz is disabled in Settings. Enable it to search online.';
      });
      return;
    }
    if (_title.text.trim().isEmpty && _artist.text.trim().isEmpty) {
      setState(() => _error = 'Enter a title or an artist first.');
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
      _coverError = null;
      _tracks = const [];
      _selected = null;
      _covers = const [];
      _coverIndex = null;
    });
    try {
      final service = await ref.read(onlineMetadataServiceProvider.future);
      final result = await service.searchTracks(
        title: _title.text,
        artist: _artist.text,
        album: _album.text,
      );
      if (!mounted) return;
      setState(() {
        _tracks = result.tracks;
        _searching = false;
        if (result.tracks.isEmpty) {
          _error = 'No MusicBrainz recordings matched this search.';
        }
      });
    } on OnlineMetadataException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _searching = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Online metadata lookup failed. Your library is unchanged.';
        _searching = false;
      });
    }
  }

  Future<void> _selectTrack(OnlineTrackCandidate track) async {
    final settings = ref.read(onlineSettingsProvider);
    setState(() {
      _selected = track;
      _covers = const [];
      _coverIndex = null;
      _coverError = null;
      _loadingCovers = false;
    });
    final releaseId = track.releaseId;
    if (!settings.coverArtEnabled || releaseId == null || releaseId.isEmpty) {
      return;
    }
    setState(() => _loadingCovers = true);
    try {
      final service = await ref.read(onlineMetadataServiceProvider.future);
      final covers = await service.coversForRelease(releaseId);
      if (!mounted || _selected?.recordingId != track.recordingId) return;
      setState(() {
        _covers = covers;
        _coverIndex = covers.isEmpty ? null : 0;
        _loadingCovers = false;
      });
    } on OnlineMetadataException catch (error) {
      if (!mounted || _selected?.recordingId != track.recordingId) return;
      setState(() {
        _coverError = error.message;
        _loadingCovers = false;
      });
    } catch (_) {
      if (!mounted || _selected?.recordingId != track.recordingId) return;
      setState(() {
        _coverError = 'Cover lookup failed. You can still apply text fields.';
        _loadingCovers = false;
      });
    }
  }

  Future<void> _apply() async {
    final track = _selected;
    if (track == null) return;
    final settings = ref.read(onlineSettingsProvider);
    Uint8List? coverBytes;
    final coverIndex = _coverIndex;
    if (settings.coverArtEnabled &&
        coverIndex != null &&
        coverIndex >= 0 &&
        coverIndex < _covers.length) {
      setState(() {
        _applying = true;
        _coverError = null;
      });
      try {
        final service = await ref.read(onlineMetadataServiceProvider.future);
        coverBytes = await service.downloadCover(_covers[coverIndex].imageUrl);
      } on OnlineMetadataException catch (error) {
        if (!mounted) return;
        setState(() {
          _applying = false;
          _coverError = error.message;
        });
        return;
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _applying = false;
          _coverError = 'Could not download the selected cover. Deselect it to apply text only.';
        });
        return;
      }
    }
    if (!mounted) return;
    final fields = <String, String>{
      'title': track.title,
      if (track.artist.isNotEmpty) 'artist': track.artist,
      if (track.album != null && track.album!.isNotEmpty) 'album': track.album!,
      if (track.year != null) 'year': '${track.year}',
    };
    Navigator.of(context).pop(
      MetadataSelection(
        fields: fields,
        sourceUrl: 'https://musicbrainz.org/recording/${track.recordingId}',
        coverBytes: coverBytes,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = ref.watch(onlineSettingsProvider);
    return AlertDialog(
      insetPadding: const EdgeInsets.all(24),
      title: Row(
        children: [
          const Icon(Icons.travel_explore_rounded, size: 22),
          const SizedBox(width: 10),
          Text(context.tr('Find online metadata')),
        ],
      ),
      content: SizedBox(
        width: 760,
        height: 620,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr(
                'MusicBrainz supplies release metadata; Cover Art Archive supplies the front cover. Nothing is saved until you press Save in the editor.',
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (!settings.musicBrainzEnabled) ...[
              const SizedBox(height: 10),
              _Notice(
                icon: Icons.cloud_off_rounded,
                text: context.tr(
                  'Online metadata is disabled in Settings. Enable MusicBrainz to search; offline editing keeps working.',
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _title,
                    decoration: InputDecoration(
                      labelText: context.tr('Title'),
                      isDense: true,
                    ),
                    onSubmitted: (_) => _search(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _artist,
                    decoration: InputDecoration(
                      labelText: context.tr('Artist'),
                      isDense: true,
                    ),
                    onSubmitted: (_) => _search(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _album,
                    decoration: InputDecoration(
                      labelText: context.tr('Album (optional)'),
                      isDense: true,
                    ),
                    onSubmitted: (_) => _search(),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: _searching ? null : _search,
                  icon: _searching
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.search, size: 18),
                  label: Text(
                    _searching
                        ? context.tr('Searching...')
                        : context.tr('Search'),
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              _Notice(
                icon: Icons.info_outline_rounded,
                text: _error!,
                isError: true,
              ),
            ],
            const SizedBox(height: 14),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: 0.5,
                    ),
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: _buildResults(theme),
              ),
            ),
            if (_selected != null) ...[
              const SizedBox(height: 12),
              _buildCoverPicker(theme, settings),
            ],
            if (_coverError != null) ...[
              const SizedBox(height: 8),
              _Notice(
                icon: Icons.broken_image_outlined,
                text: _coverError!,
                isError: true,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _applying ? null : () => Navigator.of(context).pop(),
          child: Text(context.tr('Cancel')),
        ),
        FilledButton.icon(
          onPressed: _selected == null || _applying ? null : _apply,
          icon: _applying
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.download_done_rounded, size: 18),
          label: Text(_applying ? 'Preparing...' : 'Use selection'),
        ),
      ],
    );
  }

  Widget _buildResults(ThemeData theme) {
    if (_searching) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_tracks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Search MusicBrainz to see candidate recordings.\n'
            'Only the fields you apply are staged; every other tag is preserved.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 6),
      itemCount: _tracks.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final track = _tracks[index];
        final selected = _selected?.recordingId == track.recordingId;
        return ListTile(
          selected: selected,
          selectedTileColor: theme.colorScheme.primaryContainer.withValues(
            alpha: 0.28,
          ),
          leading: CircleAvatar(
            radius: 16,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            child: Text('${track.score}', style: theme.textTheme.labelSmall),
          ),
          title: Text(
            track.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            track.subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: selected
              ? const Icon(Icons.check_circle_rounded, size: 20)
              : null,
          onTap: _searching ? null : () => _selectTrack(track),
        );
      },
    );
  }

  Widget _buildCoverPicker(ThemeData theme, OnlineSettings settings) {
    if (!settings.coverArtEnabled) {
      return Text(
        'Cover Art Archive is disabled, so this selection will update text only.',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }
    if (_loadingCovers) {
      return Row(
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 10),
          Text(context.tr('Looking for covers on Cover Art Archive...')),
        ],
      );
    }
    if (_covers.isEmpty) {
      return Text(
        'No Cover Art Archive image is available for this release. '
        'Text fields can still be applied.',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }
    return Row(
      children: [
        Text(context.tr('Cover'), style: theme.textTheme.labelLarge),
        const SizedBox(width: 12),
        Expanded(
          child: SizedBox(
            height: 64,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _covers.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final cover = _covers[index];
                final selected = _coverIndex == index;
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _coverIndex = selected ? null : index;
                      _coverError = null;
                    });
                  },
                  child: Container(
                    width: 64,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: selected
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outlineVariant,
                        width: selected ? 2 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Image.network(
                      cover.thumbnailUrl ?? cover.imageUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Icon(
                        Icons.album_outlined,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        if (_coverIndex != null)
          TextButton(
            onPressed: () => setState(() {
              _coverIndex = null;
              _coverError = null;
            }),
            child: Text(context.tr('No cover')),
          ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text, this.isError = false});

  final IconData icon;
  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isError
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color:
            (isError
                    ? theme.colorScheme.errorContainer
                    : theme.colorScheme.surfaceContainerHighest)
                .withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
