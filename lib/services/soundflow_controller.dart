import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../l10n/app_strings.dart';
import '../models/app_settings.dart';
import '../models/listening_event.dart';
import '../models/playlist.dart';
import '../models/track.dart';
import 'analytics_service.dart';
import 'audio_player_handler.dart';
import 'cache_service.dart';
import 'database_service.dart';
import 'extractor_service.dart';
import 'native_bridge_service.dart';
import 'recommendation_service.dart';
import 'settings_service.dart';
import 'voice_command_service.dart';

class SoundFlowController {
  SoundFlowController({
    required DatabaseService databaseService,
    required SettingsService settingsService,
    required ExtractorService extractorService,
    required CacheService cacheService,
    required NativeBridgeService nativeBridge,
    required SoundFlowAudioHandler audioHandler,
    AnalyticsService? analyticsService,
    RecommendationService? recommendationService,
  })  : _db = databaseService,
        _prefs = settingsService,
        _extractor = extractorService,
        _cache = cacheService,
        _native = nativeBridge,
        _audio = audioHandler,
        _analytics = analyticsService ?? AnalyticsService(),
        _recommender = recommendationService ?? RecommendationService();

  final DatabaseService _db;
  final SettingsService _prefs;
  final ExtractorService _extractor;
  final CacheService _cache;
  final NativeBridgeService _native;
  final SoundFlowAudioHandler _audio;
  final AnalyticsService _analytics;
  final RecommendationService _recommender;
  final Uuid _uuid = const Uuid();

  final ValueNotifier<AppSettings> settingsNotifier =
      ValueNotifier(const AppSettings());
  final ValueNotifier<List<Track>> tracksNotifier = ValueNotifier(const []);
  final ValueNotifier<List<Playlist>> playlistsNotifier =
      ValueNotifier(const []);
  final ValueNotifier<int> cacheSizeBytesNotifier = ValueNotifier(0);
  final ValueNotifier<Map<String, double>> downloadProgressNotifier =
      ValueNotifier(const {});
  final ValueNotifier<Map<String, String>> downloadStagesNotifier =
      ValueNotifier(const {});
  final ValueNotifier<TasteProfile> tasteProfileNotifier =
      ValueNotifier(const TasteProfile());
  final ValueNotifier<List<RecommendedTrack>> recommendationsNotifier =
      ValueNotifier(const []);
  final ValueNotifier<bool> isLoadingRecommendationsNotifier =
      ValueNotifier(false);
  final ValueNotifier<List<RecommendedTrack>> searchResultsNotifier =
      ValueNotifier(const []);
  final ValueNotifier<bool> isSearchingNotifier = ValueNotifier(false);
  final ValueNotifier<SearchVariationFilter> searchFilterNotifier =
      ValueNotifier(SearchVariationFilter.allVariations);
  final ValueNotifier<String> searchQueryNotifier = ValueNotifier('');
  final ValueNotifier<bool> isExtractingNotifier = ValueNotifier(false);
  final ValueNotifier<bool> isUpdatingEngineNotifier = ValueNotifier(false);
  final ValueNotifier<String> extractorEngineNotifier =
      ValueNotifier('youtubedl-android (yt-dlp)');
  final ValueNotifier<bool> floatingOverlayRunningNotifier = ValueNotifier(false);
  final ValueNotifier<String> floatingOverlayStyleNotifier =
      ValueNotifier('card');
  final StreamController<String> notificationMessageController =
      StreamController<String>.broadcast();
  final StreamController<({Track track, String message})>
      downloadFailureController = StreamController.broadcast();

  StreamSubscription<String>? _shareSub;
  StreamSubscription<String>? _overlayActionSub;
  StreamSubscription<({String trackId, String stage, double progress})>?
      _dlProgressSub;
  int _lastOverlayPushMs = 0;

  SoundFlowAudioHandler get audio => _audio;
  AppStrings get strings => AppStrings(settingsNotifier.value.locale);
  Stream<VoiceEvent> get voiceEventStream => _native.voiceEventStream;

  Future<bool> startVoiceListening() {
    final localeTag = switch (settingsNotifier.value.locale) {
      AppLocale.uk => 'uk-UA',
      AppLocale.ru => 'ru-RU',
      AppLocale.en => 'en-US',
    };
    return _native.startVoiceRecognition(localeTag: localeTag);
  }

  Future<void> stopVoiceListening() => _native.stopVoiceRecognition();

  Future<ParsedVoiceCommand> executeVoiceCommand(String spokenText) async {
    final parsed = VoiceCommandParser.parse(spokenText);
    switch (parsed.action) {
      case VoiceIntentAction.pause:
        await _audio.pause();
        notificationMessageController.add(strings.voicePaused);
        return parsed;
      case VoiceIntentAction.resume:
        await _audio.play();
        notificationMessageController.add(strings.voiceResumed);
        return parsed;
      case VoiceIntentAction.next:
        await _audio.skipToNext();
        return parsed;
      case VoiceIntentAction.previous:
        await _audio.skipToPrevious();
        return parsed;
      case VoiceIntentAction.search:
      case VoiceIntentAction.playFirst:
      case VoiceIntentAction.queueFirst:
        if (parsed.query.isEmpty) return parsed;
        await searchMusic(
          parsed.query,
          filter: parsed.filter,
          looksLikeLyrics: parsed.looksLikeLyrics,
        );
        final results = searchResultsNotifier.value;
        if (results.isNotEmpty) {
          if (parsed.action == VoiceIntentAction.playFirst) {
            await playRecommendation(results.first);
          } else if (parsed.action == VoiceIntentAction.queueFirst) {
            await queueRecommendation(results.first);
          }
        }
        return parsed;
    }
  }

  Future<void> initialize() async {
    settingsNotifier.value = await _prefs.load();
    _audio.onListeningSessionEnded = (track, playedMs, completed, skippedEarly) {
      unawaited(
        _recordPlaySession(
          track: track,
          playedMs: playedMs,
          completed: completed,
          skippedEarly: skippedEarly,
        ),
      );
    };
    await _audio.configureAudioSession();
    await reloadAll();

    // Check native yt-dlp readiness without blocking startup UI
    unawaited(_refreshEngineStatus());
    unawaited(refreshRecommendations());

    // Handle Android ACTION_SEND Share Intent (cold start + live stream)
    final initialShared = await _native.getInitialSharedText();
    if (initialShared != null && initialShared.isNotEmpty) {
      unawaited(handleSharedText(initialShared));
    }

    _shareSub?.cancel();
    _shareSub = _native.sharedTextStream.listen((shared) {
      unawaited(handleSharedText(shared));
    });

    _dlProgressSub?.cancel();
    _dlProgressSub = _native.downloadProgressStream.listen((event) {
      if (event.trackId.isNotEmpty &&
          downloadProgressNotifier.value.containsKey(event.trackId)) {
        _setDownloadProgress(
          event.trackId,
          event.progress,
          stage: event.stage,
        );
      }
    });

    _overlayActionSub?.cancel();
    _overlayActionSub = _native.overlayActionStream.listen((action) {
      switch (action) {
        case 'play_pause':
          if (_audio.isPlayingNotifier.value) {
            unawaited(_audio.pause());
          } else {
            unawaited(_audio.play());
          }
          break;
        case 'next':
          unawaited(_audio.skipToNext());
          break;
        case 'prev':
          unawaited(_audio.skipToPrevious());
          break;
        case 'close':
        case 'closed':
          floatingOverlayRunningNotifier.value = false;
          unawaited(_native.stopFloatingOverlay());
          break;
      }
    });

    _audio.currentTrackNotifier.addListener(_pushOverlayUpdateForce);
    _audio.isPlayingNotifier.addListener(_pushOverlayUpdateForce);
    _audio.repeatModeNotifier.addListener(_pushOverlayUpdateForce);
    _audio.loopedTrackIdsNotifier.addListener(_pushOverlayUpdateForce);
    _audio.positionNotifier.addListener(_pushOverlayUpdateThrottled);

    unawaited(_syncOverlayStatus());
  }

  Future<void> _syncOverlayStatus() async {
    final st = await _native.getOverlayStatus();
    floatingOverlayRunningNotifier.value = st.running;
  }

  String? _overlayLoopBadge() {
    switch (_audio.repeatModeNotifier.value) {
      case RepeatModeOption.one:
        return 'Повтор 1 треку';
      case RepeatModeOption.all:
        return 'Повтор плейлиста';
      case RepeatModeOption.selected:
        final n = _audio.loopedTrackIdsNotifier.value.length;
        return n > 0 ? 'Повтор ($n трек.)' : null;
      case RepeatModeOption.off:
        return null;
    }
  }

  void _pushOverlayUpdateForce() => _pushOverlayUpdate(force: true);

  void _pushOverlayUpdateThrottled() => _pushOverlayUpdate(force: false);

  void _pushOverlayUpdate({required bool force}) {
    if (!floatingOverlayRunningNotifier.value) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && (now - _lastOverlayPushMs) < 700) return;
    _lastOverlayPushMs = now;
    final t = _audio.currentTrackNotifier.value;
    final dur = _audio.durationNotifier.value.inMilliseconds;
    final pos = _audio.positionNotifier.value.inMilliseconds;
    final progress = dur > 0 ? ((pos / dur) * 1000).round().clamp(0, 1000) : 0;
    unawaited(
      _native.updateFloatingOverlay(
        title: t?.title ?? 'SoundFlow',
        artist: t?.artist ?? '',
        isPlaying: _audio.isPlayingNotifier.value,
        progress: progress,
        style: floatingOverlayStyleNotifier.value,
        loopBadge: _overlayLoopBadge(),
      ),
    );
  }

  Future<bool> toggleFloatingOverlay({String? style}) async {
    if (style != null) floatingOverlayStyleNotifier.value = style;
    if (floatingOverlayRunningNotifier.value && style == null) {
      await _native.stopFloatingOverlay();
      floatingOverlayRunningNotifier.value = false;
      return false;
    }
    final status = await _native.getOverlayStatus();
    if (!status.permission) {
      await _native.requestOverlayPermission();
      notificationMessageController.add(
        'Надайте дозвіл «Поверх інших вікон» і увімкніть оверлей ще раз',
      );
      return false;
    }
    final t = _audio.currentTrackNotifier.value;
    final dur = _audio.durationNotifier.value.inMilliseconds;
    final pos = _audio.positionNotifier.value.inMilliseconds;
    final progress = dur > 0 ? ((pos / dur) * 1000).round().clamp(0, 1000) : 0;
    final ok = await _native.startFloatingOverlay(
      title: t?.title ?? 'SoundFlow',
      artist: t?.artist ?? 'Готово до відтворення',
      isPlaying: _audio.isPlayingNotifier.value,
      progress: progress,
      style: floatingOverlayStyleNotifier.value,
    );
    floatingOverlayRunningNotifier.value = ok;
    if (ok) _pushOverlayUpdateForce();
    return ok;
  }

  Future<void> setFloatingOverlayStyle(String style) async {
    floatingOverlayStyleNotifier.value = style;
    if (floatingOverlayRunningNotifier.value) {
      _pushOverlayUpdateForce();
    }
  }

  Future<bool> openExternalUrl(String url) => _native.openUrl(url);

  Future<void> _refreshEngineStatus() async {
    await _extractor.checkNativeStatus();
    extractorEngineNotifier.value = _extractor.activeEngineName;
  }

  Future<void> reloadAll() async {
    tracksNotifier.value = await _db.getAllTracks();
    playlistsNotifier.value = await _db.getAllPlaylists();
    cacheSizeBytesNotifier.value = await _cache.getCacheSizeBytes();
    final history = await _db.getListeningHistory();
    tasteProfileNotifier.value = _analytics.buildTasteProfile(
      history: history,
      libraryTracks: tracksNotifier.value,
    );
  }

  Future<void> _recordPlaySession({
    required Track track,
    required int playedMs,
    required bool completed,
    required bool skippedEarly,
  }) async {
    await _db.recordListeningEvent(
      ListeningEvent(
        trackId: track.id,
        title: track.title,
        artist: track.artist,
        platform: track.platform,
        playedMs: playedMs,
        durationMs: track.durationMs,
        completed: completed,
        skippedEarly: skippedEarly,
        playedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    final history = await _db.getListeningHistory();
    tasteProfileNotifier.value = _analytics.buildTasteProfile(
      history: history,
      libraryTracks: tracksNotifier.value,
    );
  }

  Future<void> refreshRecommendations() async {
    if (isLoadingRecommendationsNotifier.value) return;
    isLoadingRecommendationsNotifier.value = true;
    try {
      final recs = await _recommender.generateRecommendations(
        profile: tasteProfileNotifier.value,
        libraryTracks: tracksNotifier.value,
      );
      recommendationsNotifier.value = recs;
    } catch (_) {
    } finally {
      isLoadingRecommendationsNotifier.value = false;
    }
  }

  Future<void> searchMusic(
    String query, {
    SearchVariationFilter? filter,
    bool looksLikeLyrics = false,
  }) async {
    final trimmed = query.trim();
    searchQueryNotifier.value = trimmed;
    if (filter != null) {
      searchFilterNotifier.value = filter;
    }
    if (trimmed.isEmpty) {
      searchResultsNotifier.value = const [];
      return;
    }

    isSearchingNotifier.value = true;
    try {
      final results = await _recommender.searchTracksWithVariations(
        query: trimmed,
        filter: searchFilterNotifier.value,
        looksLikeLyrics: looksLikeLyrics,
      );
      searchResultsNotifier.value = results;
    } catch (e) {
      notificationMessageController.add(e.toString());
    } finally {
      isSearchingNotifier.value = false;
    }
  }

  Future<void> setSearchFilter(SearchVariationFilter filter) async {
    searchFilterNotifier.value = filter;
    if (searchQueryNotifier.value.isNotEmpty) {
      await searchMusic(searchQueryNotifier.value, filter: filter);
    }
  }

  void clearSearch() {
    searchQueryNotifier.value = '';
    searchResultsNotifier.value = const [];
  }

  Future<Track> saveRecommendationToLibrary(
    RecommendedTrack rec, {
    bool downloadOffline = true,
  }) async {
    final canonicalUrl = ExtractorService.canonicalizeSourceUrl(rec.url);
    final existing = await _db.findTrackBySourceUrl(canonicalUrl) ??
        await _db.findTrackBySourceUrl(rec.url);
    if (existing != null) {
      if (downloadOffline && !existing.isOffline) {
        unawaited(downloadTrackOffline(existing));
      }
      return existing;
    }

    final track = Track(
      id: _uuid.v4(),
      sourceUrl: canonicalUrl,
      title: rec.title,
      artist: rec.artist,
      durationMs: rec.durationMs,
      artworkUrl: rec.artworkUrl,
      qualityKbps: settingsNotifier.value.quality.kbps,
      platform: 'YouTube',
      addedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await _db.upsertTrack(track);
    tracksNotifier.value = [
      track,
      ...tracksNotifier.value.where((t) => t.id != track.id),
    ];
    recommendationsNotifier.value = recommendationsNotifier.value
        .where((r) => r.url != rec.url)
        .toList();
    notificationMessageController.add(strings.trackAdded(track.title));

    if (downloadOffline) {
      unawaited(downloadTrackOffline(track));
    }
    return track;
  }

  Future<void> playRecommendation(RecommendedTrack rec) async {
    final track = await saveRecommendationToLibrary(
      rec,
      downloadOffline: false,
    );
    await _audio.setQueueAndPlay([track], 0);
  }

  Future<void> queueRecommendation(RecommendedTrack rec) async {
    final track = await saveRecommendationToLibrary(
      rec,
      downloadOffline: false,
    );
    await _audio.addToQueue(track);
    notificationMessageController.add(strings.addedToQueue);
  }

  Future<void> setLocale(AppLocale locale) async {
    await _prefs.saveLocale(locale);
    settingsNotifier.value = settingsNotifier.value.copyWith(locale: locale);
  }

  Future<void> setQuality(AudioQualityPreset quality) async {
    await _prefs.saveQuality(quality);
    settingsNotifier.value = settingsNotifier.value.copyWith(quality: quality);
  }

  Future<void> setAutoCache(bool enabled) async {
    await _prefs.saveAutoCache(enabled);
    settingsNotifier.value =
        settingsNotifier.value.copyWith(autoCache: enabled);
  }

  Future<void> handleSharedText(String shared) async {
    final url = ExtractorService.extractUrlFromText(shared);
    if (url == null) return;
    try {
      await addTrackFromUrl(url);
    } catch (e) {
      notificationMessageController.add(e.toString());
    }
  }

  Future<Track> addTrackFromUrl(String rawUrl) async {
    isExtractingNotifier.value = true;
    try {
      final quality = settingsNotifier.value.quality;
      final info = await _extractor.extractTrack(rawUrl, quality: quality);
      final canonicalUrl =
          ExtractorService.canonicalizeSourceUrl(info.sourceUrl);

      final existing = await _db.findTrackBySourceUrl(canonicalUrl) ??
          await _db.findTrackBySourceUrl(info.sourceUrl) ??
          await _db.findTrackBySourceUrl(rawUrl.trim());
      final trackId = existing?.id ?? _uuid.v4();
      final track = Track(
        id: trackId,
        sourceUrl: existing?.sourceUrl ?? canonicalUrl,
        streamUrl: info.streamUrl,
        streamHeaders: info.streamHeaders,
        streamExpiresAt: info.streamExpiresAt,
        title: info.title,
        artist: info.artist.isEmpty ? strings.unknownArtist : info.artist,
        durationMs: info.durationMs,
        artworkUrl: info.artworkUrl ?? existing?.artworkUrl,
        localArtworkPath: existing?.localArtworkPath,
        localAudioPath: existing?.localAudioPath,
        fileSizeBytes: existing?.fileSizeBytes ?? 0,
        qualityKbps: info.qualityKbps,
        platform: info.platform,
        addedAt: existing?.addedAt ?? DateTime.now().millisecondsSinceEpoch,
      );

      await _db.upsertTrack(track);
      await reloadAll();
      notificationMessageController.add(strings.trackAdded(track.title));

      if (settingsNotifier.value.autoCache && !track.isOffline) {
        unawaited(downloadTrackOffline(track));
      }

      return track;
    } finally {
      isExtractingNotifier.value = false;
    }
  }

  Future<Track> refreshTrackStream(
    Track track, {
    bool skipFastInnerTube = false,
  }) async {
    final info = await _extractor.extractTrack(
      track.sourceUrl,
      quality: settingsNotifier.value.quality,
      skipFastInnerTube: skipFastInnerTube,
    );
    final updated = track.copyWith(
      streamUrl: info.streamUrl,
      streamHeaders: info.streamHeaders,
      streamExpiresAt: info.streamExpiresAt,
      artworkUrl: info.artworkUrl ?? track.artworkUrl,
      qualityKbps: info.qualityKbps,
    );
    unawaited(_db.upsertTrack(updated));
    tracksNotifier.value = tracksNotifier.value
        .map((t) => t.id == updated.id ? updated : t)
        .toList();
    return updated;
  }

  Future<void> updateDownloadEngine() async {
    if (isUpdatingEngineNotifier.value) return;
    isUpdatingEngineNotifier.value = true;
    try {
      final res = await _native.updateYoutubeDl();
      await _refreshEngineStatus();
      if (!res.success) {
        notificationMessageController.add(res.status);
      } else if (res.status == 'ALREADY_UP_TO_DATE') {
        notificationMessageController.add(strings.engineUpToDate);
      } else {
        notificationMessageController.add(strings.engineUpdated);
      }
    } finally {
      isUpdatingEngineNotifier.value = false;
    }
  }

  Future<Track?> downloadTrackForPlaybackFallback(Track track) async {
    // Clear expired/403 streamUrl so CacheService goes straight to native yt-dlp without retrying a 403 URL.
    await downloadTrackOffline(track.copyWith(clearStreamUrl: true), skipFastLookup: true);
    final all = await _db.getAllTracks();
    for (final t in all) {
      if (t.id == track.id && t.isOffline) return t;
    }
    return null;
  }

  Future<void> downloadTrackOffline(
    Track track, {
    bool skipFastLookup = false,
  }) async {
    if (downloadProgressNotifier.value.containsKey(track.id)) return;
    _setDownloadProgress(track.id, 0.0, stage: 'extracting');
    try {
      var activeTrack = track;
      var extension = 'm4a';
      if (!skipFastLookup &&
          (activeTrack.isStreamExpired || activeTrack.streamUrl == null)) {
        if (ExtractorService.isYouTubeUrl(activeTrack.sourceUrl)) {
          // Ultra-fast direct InnerTube lookup (~0.35s) so download starts immediately without booting Python.
          final fast = await _extractor.extractYouTubeInnerTubeFast(
            activeTrack.sourceUrl,
            quality: settingsNotifier.value.quality,
          );
          if (fast != null) {
            extension = fast.extension;
            activeTrack = activeTrack.copyWith(
              streamUrl: fast.streamUrl,
              streamHeaders: fast.streamHeaders,
              streamExpiresAt: fast.streamExpiresAt,
              qualityKbps: fast.qualityKbps,
            );
          }
        } else {
          try {
            final info = await _extractor.extractTrack(
              activeTrack.sourceUrl,
              quality: settingsNotifier.value.quality,
            );
            extension = info.extension;
            activeTrack = activeTrack.copyWith(
              streamUrl: info.streamUrl,
              streamHeaders: info.streamHeaders,
              streamExpiresAt: info.streamExpiresAt,
              qualityKbps: info.qualityKbps,
            );
          } catch (_) {
            // CacheService will use native yt-dlp directly.
          }
        }
      }

      final cached = await _cache.downloadTrackOffline(
        activeTrack,
        streamUrl: activeTrack.streamUrl ?? '',
        headers: activeTrack.streamHeaders,
        extension: extension,
        onProgress: (p) => _setDownloadProgress(
          track.id,
          p,
          stage: p >= 1.0 ? 'done' : 'downloading',
        ),
      );

      await _db.upsertTrack(cached);
      _audio.updateTrackInQueue(cached);
      await reloadAll();
      if (!notificationMessageController.isClosed) {
        notificationMessageController.add(strings.downloadComplete);
      }
    } catch (e) {
      final shortReason = e
          .toString()
          .replaceFirst('HttpException: ', '')
          .replaceFirst('Exception: ', '');
      if (!downloadFailureController.isClosed) {
        downloadFailureController.add((
          track: track,
          message: '${strings.downloadFailedReason(track.title)}: $shortReason',
        ));
      }
    } finally {
      _removeDownloadProgress(track.id);
    }
  }

  Future<void> removeOfflineCopy(Track track) async {
    await _cache.deleteTrackFiles(track);
    final updated = track.copyWith(
      clearLocalAudioPath: true,
      clearLocalArtworkPath: true,
      fileSizeBytes: 0,
    );
    await _db.upsertTrack(updated);
    _audio.updateTrackInQueue(updated);
    await reloadAll();
  }

  Future<void> deleteTrack(Track track) async {
    await _cache.deleteTrackFiles(track);
    await _db.deleteTrack(track.id);
    await reloadAll();
  }

  Future<Playlist> createPlaylist(String name) async {
    final playlist = Playlist(
      id: _uuid.v4(),
      name: name.trim(),
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    await _db.upsertPlaylist(playlist);
    await reloadAll();
    return playlist;
  }

  Future<Playlist> importPlaylistFromUrl(String rawUrl) async {
    isExtractingNotifier.value = true;
    try {
      final info = await _extractor.extractPlaylist(rawUrl);
      final importedIds = <String>[];
      final quality = settingsNotifier.value.quality;

      for (final entry in info.entries) {
        final canonicalUrl = ExtractorService.canonicalizeSourceUrl(entry.url);
        var existing = await _db.findTrackBySourceUrl(canonicalUrl) ??
            await _db.findTrackBySourceUrl(entry.url);
        if (existing == null) {
          existing = Track(
            id: _uuid.v4(),
            sourceUrl: canonicalUrl,
            title: entry.title,
            artist:
                entry.artist.isEmpty ? strings.unknownArtist : entry.artist,
            durationMs: entry.durationMs,
            artworkUrl: entry.artworkUrl,
            qualityKbps: quality.kbps,
            platform: ExtractorService.detectPlatform(canonicalUrl),
            addedAt: DateTime.now().millisecondsSinceEpoch,
          );
          await _db.upsertTrack(existing);
        }
        importedIds.add(existing.id);
      }

      final playlist = Playlist(
        id: _uuid.v4(),
        name: info.title,
        sourceUrl: info.sourceUrl,
        artworkUrl: info.artworkUrl,
        trackIds: importedIds,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      );
      await _db.upsertPlaylist(playlist);
      await reloadAll();

      notificationMessageController.add(
        strings.playlistImported(playlist.name, importedIds.length),
      );
      return playlist;
    } finally {
      isExtractingNotifier.value = false;
    }
  }

  Future<void> addTrackToPlaylist(String playlistId, String trackId) async {
    await _db.addTrackToPlaylist(playlistId, trackId);
    await reloadAll();
    notificationMessageController.add(strings.addedToPlaylist);
  }

  Future<void> addTracksToPlaylist(
    String playlistId,
    Iterable<String> trackIds,
  ) async {
    final ids = trackIds.toList();
    if (ids.isEmpty) return;
    for (final id in ids) {
      await _db.addTrackToPlaylist(playlistId, id);
    }
    await reloadAll();
    notificationMessageController.add('Додано треків: ${ids.length}');
  }

  Future<void> addRecommendationToPlaylist(
    String playlistId,
    RecommendedTrack rec,
  ) async {
    final track = await saveRecommendationToLibrary(
      rec,
      downloadOffline: settingsNotifier.value.autoCache,
    );
    await _db.addTrackToPlaylist(playlistId, track.id);
    await reloadAll();
    notificationMessageController.add(strings.addedToPlaylist);
  }

  Future<void> removeTrackFromPlaylist(
      String playlistId, String trackId) async {
    await _db.removeTrackFromPlaylist(playlistId, trackId);
    await reloadAll();
  }

  Future<void> reorderPlaylistTracks(
    String playlistId,
    List<String> orderedTrackIds,
  ) async {
    await _db.reorderPlaylistTracks(playlistId, orderedTrackIds);
    await reloadAll();
  }

  Future<void> deletePlaylist(String playlistId) async {
    await _db.deletePlaylist(playlistId);
    await reloadAll();
  }

  Future<void> importLocalMediaFiles() async {
    isExtractingNotifier.value = true;
    try {
      final picked = await _native.pickLocalMediaFiles();
      if (picked.isEmpty) return;

      final now = DateTime.now().millisecondsSinceEpoch;
      var index = 0;
      for (final item in picked) {
        final track = Track(
          id: item.id.isNotEmpty ? item.id : _uuid.v4(),
          sourceUrl: 'local://${item.id}',
          title: item.title,
          artist:
              item.artist.isEmpty ? strings.localFileLabel : item.artist,
          durationMs: item.durationMs,
          localArtworkPath: item.artworkPath,
          localAudioPath: item.path,
          fileSizeBytes: item.fileSizeBytes,
          qualityKbps: 160,
          platform: strings.localFileLabel,
          addedAt: now + index,
        );
        await _db.upsertTrack(track);
        index++;
      }

      await reloadAll();
      notificationMessageController.add(
        strings.importedLocalTracks(picked.length),
      );
    } finally {
      isExtractingNotifier.value = false;
    }
  }

  Future<void> clearAllCache() async {
    await _cache.clearCache();
    await _db.clearAllOfflineCacheReferences();
    await reloadAll();
    notificationMessageController.add(strings.cacheCleared);
  }

  void _setDownloadProgress(
    String trackId,
    double progress, {
    String? stage,
  }) {
    final next = Map<String, double>.from(downloadProgressNotifier.value);
    next[trackId] = progress;
    downloadProgressNotifier.value = next;

    if (stage != null) {
      final stages = Map<String, String>.from(downloadStagesNotifier.value);
      stages[trackId] = stage;
      downloadStagesNotifier.value = stages;
    }
  }

  void _removeDownloadProgress(String trackId) {
    if (downloadFailureController.isClosed) return;
    final next = Map<String, double>.from(downloadProgressNotifier.value);
    next.remove(trackId);
    downloadProgressNotifier.value = next;

    final stages = Map<String, String>.from(downloadStagesNotifier.value);
    stages.remove(trackId);
    downloadStagesNotifier.value = stages;
  }

  Future<void> dispose() async {
    _audio.currentTrackNotifier.removeListener(_pushOverlayUpdateForce);
    _audio.isPlayingNotifier.removeListener(_pushOverlayUpdateForce);
    _audio.repeatModeNotifier.removeListener(_pushOverlayUpdateForce);
    _audio.loopedTrackIdsNotifier.removeListener(_pushOverlayUpdateForce);
    _audio.positionNotifier.removeListener(_pushOverlayUpdateThrottled);
    await _overlayActionSub?.cancel();
    await _shareSub?.cancel();
    await _dlProgressSub?.cancel();
    await notificationMessageController.close();
    await downloadFailureController.close();
    _extractor.dispose();
    _recommender.dispose();
    await _audio.disposeHandler();
  }
}
