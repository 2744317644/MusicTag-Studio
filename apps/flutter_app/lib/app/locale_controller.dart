import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _localePreferenceKey = 'app.locale';

/// `null` means "follow the operating system".
class LocaleController extends Notifier<Locale?> {
  @override
  Locale? build() {
    _restore();
    return null;
  }

  Future<void> _restore() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final stored = preferences.getString(_localePreferenceKey);
      if (stored == null || stored.isEmpty) return;
      if (stored == 'system') {
        state = null;
        return;
      }
      final parts = stored.split('-');
      state = Locale(parts.first, parts.length > 1 ? parts[1] : null);
    } catch (_) {
      // Preferences are optional; the system locale remains active.
    }
  }

  Future<void> select(Locale? locale) async {
    state = locale;
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(
        _localePreferenceKey,
        locale == null
            ? 'system'
            : locale.countryCode == null
            ? locale.languageCode
            : '${locale.languageCode}-${locale.countryCode}',
      );
    } catch (_) {
      // The in-memory choice still applies for this session.
    }
  }
}

final localeProvider = NotifierProvider<LocaleController, Locale?>(
  LocaleController.new,
);
