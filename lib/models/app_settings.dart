import '../l10n/app_strings.dart';

enum AudioQualityPreset {
  economy64(64),
  high160(160);

  const AudioQualityPreset(this.kbps);
  final int kbps;

  static AudioQualityPreset fromKbps(int? value) {
    if (value == 64) return AudioQualityPreset.economy64;
    return AudioQualityPreset.high160;
  }
}

class AppSettings {
  const AppSettings({
    this.locale = AppLocale.uk,
    this.quality = AudioQualityPreset.high160,
    this.autoCache = true,
  });

  final AppLocale locale;
  final AudioQualityPreset quality;
  final bool autoCache;

  AppSettings copyWith({
    AppLocale? locale,
    AudioQualityPreset? quality,
    bool? autoCache,
  }) {
    return AppSettings(
      locale: locale ?? this.locale,
      quality: quality ?? this.quality,
      autoCache: autoCache ?? this.autoCache,
    );
  }
}
