import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_strings.dart';
import '../models/app_settings.dart';

class SettingsService {
  static const _kLocale = 'soundflow_locale';
  static const _kQualityKbps = 'soundflow_quality_kbps';
  static const _kAutoCache = 'soundflow_auto_cache';

  Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return AppSettings(
      locale: AppLocale.fromCode(prefs.getString(_kLocale)),
      quality: AudioQualityPreset.fromKbps(prefs.getInt(_kQualityKbps)),
      autoCache: prefs.getBool(_kAutoCache) ?? true,
    );
  }

  Future<void> saveLocale(AppLocale locale) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLocale, locale.code);
  }

  Future<void> saveQuality(AudioQualityPreset quality) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kQualityKbps, quality.kbps);
  }

  Future<void> saveAutoCache(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoCache, enabled);
  }
}
