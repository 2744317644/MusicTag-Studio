import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _musicBrainzKey = 'online.musicbrainz';
const _coverArtKey = 'online.cover_art';

class OnlineSettings {
  const OnlineSettings({
    this.musicBrainzEnabled = false,
    this.coverArtEnabled = false,
  });

  final bool musicBrainzEnabled;
  final bool coverArtEnabled;

  bool get anyEnabled => musicBrainzEnabled || coverArtEnabled;

  OnlineSettings copyWith({bool? musicBrainzEnabled, bool? coverArtEnabled}) {
    return OnlineSettings(
      musicBrainzEnabled: musicBrainzEnabled ?? this.musicBrainzEnabled,
      coverArtEnabled: coverArtEnabled ?? this.coverArtEnabled,
    );
  }
}

class OnlineSettingsController extends Notifier<OnlineSettings> {
  @override
  OnlineSettings build() {
    _restore();
    return const OnlineSettings();
  }

  Future<void> _restore() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      state = OnlineSettings(
        musicBrainzEnabled: preferences.getBool(_musicBrainzKey) ?? false,
        coverArtEnabled: preferences.getBool(_coverArtKey) ?? false,
      );
    } catch (_) {
      // The in-memory defaults keep online lookup usable without preferences.
    }
  }

  Future<void> setMusicBrainzEnabled(bool enabled) async {
    state = state.copyWith(musicBrainzEnabled: enabled);
    await _persist(_musicBrainzKey, enabled);
  }

  Future<void> setCoverArtEnabled(bool enabled) async {
    state = state.copyWith(coverArtEnabled: enabled);
    await _persist(_coverArtKey, enabled);
  }

  Future<void> _persist(String key, bool value) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(key, value);
    } catch (_) {
      // Preferences are optional; the session still keeps the new state.
    }
  }
}

final onlineSettingsProvider =
    NotifierProvider<OnlineSettingsController, OnlineSettings>(
      OnlineSettingsController.new,
    );
