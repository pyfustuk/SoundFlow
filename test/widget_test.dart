import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soundflow/l10n/app_strings.dart';
import 'package:soundflow/main.dart';
import 'package:soundflow/models/app_settings.dart';
import 'package:soundflow/models/listening_event.dart';
import 'package:soundflow/models/playlist.dart';
import 'package:soundflow/models/track.dart';
import 'package:soundflow/services/analytics_service.dart';
import 'package:soundflow/services/app_updater.dart';
import 'package:soundflow/services/audio_player_handler.dart';
import 'package:soundflow/services/cache_service.dart';
import 'package:soundflow/services/database_service.dart';
import 'package:soundflow/services/extractor_service.dart';
import 'package:soundflow/services/feedback_service.dart';
import 'package:soundflow/services/native_bridge_service.dart';
import 'package:soundflow/services/recommendation_service.dart';
import 'package:soundflow/services/settings_service.dart';
import 'package:soundflow/services/soundflow_controller.dart';
import 'package:soundflow/services/voice_command_service.dart';

class _InMemoryDatabaseService extends DatabaseService {
  final Map<String, Track> _tracks = {};
  final Map<String, Playlist> _playlists = {};
  final List<ListeningEvent> _history = [];

  @override
  Future<List<Track>> getAllTracks() async {
    final list = _tracks.values.toList()
      ..sort((a, b) => b.addedAt.compareTo(a.addedAt));
    return list;
  }

  @override
  Future<Track?> findTrackBySourceUrl(String sourceUrl) async {
    for (final t in _tracks.values) {
      if (t.sourceUrl == sourceUrl) return t;
    }
    return null;
  }

  @override
  Future<void> upsertTrack(Track track) async {
    _tracks[track.id] = track;
  }

  @override
  Future<void> deleteTrack(String trackId) async {
    _tracks.remove(trackId);
    for (final entry in _playlists.entries) {
      _playlists[entry.key] = entry.value.copyWith(
        trackIds: entry.value.trackIds.where((id) => id != trackId).toList(),
      );
    }
  }

  @override
  Future<List<Playlist>> getAllPlaylists() async {
    final list = _playlists.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<void> upsertPlaylist(Playlist playlist) async {
    _playlists[playlist.id] = playlist;
  }

  @override
  Future<void> addTrackToPlaylist(String playlistId, String trackId) async {
    final p = _playlists[playlistId];
    if (p != null && !p.trackIds.contains(trackId)) {
      _playlists[playlistId] = p.copyWith(
        trackIds: [...p.trackIds, trackId],
      );
    }
  }

  @override
  Future<void> removeTrackFromPlaylist(String playlistId, String trackId) async {
    final p = _playlists[playlistId];
    if (p != null) {
      _playlists[playlistId] = p.copyWith(
        trackIds: p.trackIds.where((id) => id != trackId).toList(),
      );
    }
  }

  @override
  Future<void> deletePlaylist(String playlistId) async {
    _playlists.remove(playlistId);
  }

  @override
  Future<void> clearAllOfflineCacheReferences() async {
    for (final entry in _tracks.entries) {
      _tracks[entry.key] = entry.value.copyWith(
        clearLocalAudioPath: true,
        clearLocalArtworkPath: true,
        fileSizeBytes: 0,
      );
    }
  }

  @override
  Future<void> reorderPlaylistTracks(
    String playlistId,
    List<String> orderedTrackIds,
  ) async {
    final p = _playlists[playlistId];
    if (p != null) {
      _playlists[playlistId] = p.copyWith(trackIds: orderedTrackIds);
    }
  }

  @override
  Future<void> recordListeningEvent(ListeningEvent event) async {
    _history.insert(0, event);
  }

  @override
  Future<List<ListeningEvent>> getListeningHistory({int limit = 250}) async {
    return _history.take(limit).toList();
  }
}

class _FakeRecommendationService extends RecommendationService {
  @override
  Future<List<RecommendedTrack>> generateRecommendations({
    required TasteProfile profile,
    required List<Track> libraryTracks,
    int limit = 16,
  }) async {
    return const [
      RecommendedTrack(
        url: 'https://www.youtube.com/watch?v=fresh123',
        title: 'Midnight Synthwave Drive',
        artist: 'Neon Pulse',
        durationMs: 195000,
        artworkUrl: null,
        reasonType: RecommendationReasonType.basedOnArtist,
        reasonArg: 'SoundFlow Lab',
      ),
    ];
  }

  @override
  void dispose() {}
}

class _FakeNativeBridge extends NativeBridgeService {
  _FakeNativeBridge({this.trackJson, this.playlistJson});

  final String? trackJson;
  final String? playlistJson;

  @override
  Future<String?> getInitialSharedText() async => null;

  @override
  Stream<String> get sharedTextStream => const Stream.empty();

  @override
  Stream<({String trackId, String stage, double progress})>
      get downloadProgressStream => const Stream.empty();

  @override
  Future<Map<String, dynamic>> getExtractorStatus() async {
    return {'ready': true, 'engine': 'youtubedl-android'};
  }

  @override
  Future<String?> extractTrackJson({
    required String url,
    required int maxBitrateKbps,
  }) async {
    return trackJson;
  }

  @override
  Future<String?> extractPlaylistJson({
    required String url,
    int limit = 60,
  }) async {
    return playlistJson;
  }

  @override
  Future<({String? filePath, String? error})> downloadAudioNative({
    required String trackId,
    required String url,
    required int maxBitrateKbps,
  }) async {
    return (filePath: null, error: null);
  }

  @override
  Future<({bool success, String status})> updateYoutubeDl() async {
    return (success: true, status: 'ALREADY_UP_TO_DATE');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ExtractorService unit tests', () {
    test('extracts URL from noisy share text and detects platforms', () {
      const shared =
          'Слухай цей трек на YouTube: https://youtu.be/dQw4w9WgXcQ?si=123!';
      final extracted = ExtractorService.extractUrlFromText(shared);
      expect(extracted, 'https://youtu.be/dQw4w9WgXcQ?si=123');
      expect(ExtractorService.detectPlatform(extracted!), 'YouTube');
      expect(
        ExtractorService.detectPlatform('https://soundcloud.com/a/b'),
        'SoundCloud',
      );
      expect(
        ExtractorService.isDirectAudioUrl('https://cdn.site.com/song.m4a'),
        isTrue,
      );
    });

    test('parses yt-dlp track JSON honoring 64 vs 160 kbps preference', () async {
      final sampleJson = jsonEncode({
        'title': 'Midnight Pulse',
        'uploader': 'Synth Artist',
        'duration': 185,
        'extractor_key': 'Soundcloud',
        'webpage_url': 'https://soundcloud.com/synth/midnight',
        'formats': [
          {
            'url': 'https://cdn.example.com/audio_64.m4a',
            'ext': 'm4a',
            'acodec': 'mp4a.40.2',
            'vcodec': 'none',
            'abr': 64,
          },
          {
            'url': 'https://cdn.example.com/audio_160.m4a',
            'ext': 'm4a',
            'acodec': 'mp4a.40.2',
            'vcodec': 'none',
            'abr': 160,
          },
        ],
      });

      final extractor = ExtractorService(
        nativeBridge: _FakeNativeBridge(trackJson: sampleJson),
        httpClient: MockClient((_) async => http.Response('', 200)),
      );

      final eco = await extractor.extractTrack(
        'https://soundcloud.com/synth/midnight',
        quality: AudioQualityPreset.economy64,
      );
      expect(eco.streamUrl, 'https://cdn.example.com/audio_64.m4a');
      expect(eco.platform, 'SoundCloud');
      expect(eco.durationMs, 185000);

      final high = await extractor.extractTrack(
        'https://soundcloud.com/synth/midnight',
        quality: AudioQualityPreset.high160,
      );
      expect(high.streamUrl, 'https://cdn.example.com/audio_160.m4a');
    });

    test('parses flat-playlist JSON cleanly for playlists', () async {
      final playlistJson = jsonEncode({
        'title': 'Chillwave Mix',
        'entries': [
          {
            'webpage_url': 'https://soundcloud.com/synth/track-1',
            'title': 'Track 1',
            'uploader': 'Artist A',
            'duration': 150,
          },
          {
            'webpage_url': 'https://soundcloud.com/synth/track-2',
            'title': 'Track 2',
            'uploader': 'Artist B',
            'duration': 210,
          },
        ],
      });

      final extractor = ExtractorService(
        nativeBridge: _FakeNativeBridge(playlistJson: playlistJson),
        httpClient: MockClient((_) async => http.Response('', 200)),
      );

      final info = await extractor.extractPlaylist(
        'https://soundcloud.com/synth/sets/chillwave',
      );
      expect(info.title, 'Chillwave Mix');
      expect(info.entries.length, 2);
      expect(info.entries.first.title, 'Track 1');
      expect(info.entries.first.durationMs, 150000);
    });
  });

  group('CacheService offline storage tests', () {
    test('downloads offline audio and computes cache size accurately', () async {
      final tempDir = await Directory.systemTemp.createTemp('soundflow_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final client = MockClient((req) async {
        return http.Response.bytes(List<int>.filled(4096, 7), 200);
      });

      final cache = CacheService(
        httpClient: client,
        rootDirProvider: () async => tempDir,
      );

      final track = Track(
        id: 't1',
        sourceUrl: 'https://cdn.example.com/track.m4a',
        title: 'Test Track',
        artist: 'Artist',
        durationMs: 120000,
        platform: 'Direct Audio',
        addedAt: 1000,
      );

      final cached = await cache.downloadTrackOffline(
        track,
        streamUrl: 'https://cdn.example.com/track.m4a',
        headers: const {},
      );

      expect(cached.isOffline, isTrue);
      expect(cached.fileSizeBytes, 4096);
      expect(await cache.getCacheSizeBytes(), 4096);

      await cache.clearCache();
      expect(await cache.getCacheSizeBytes(), 0);
    });

    test('offline track plays from local file with zero network access', () async {
      final tempDir = Directory.systemTemp.createTempSync('sf_offline_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final localFile = File('${tempDir.path}/offline_song.m4a');
      localFile.writeAsBytesSync([0, 1, 2, 3, 4, 5]);

      final handler = SoundFlowAudioHandler(
        resolveFreshTrack: (_, {skipFastInnerTube = false}) =>
            throw StateError('Network must not be called!'),
        headlessForTest: true,
      );
      final offlineTrack = Track(
        id: 'off1',
        sourceUrl: 'https://youtube.com/watch?v=off1',
        title: 'Offline Song',
        artist: 'Artist',
        durationMs: 90000,
        localAudioPath: localFile.path,
        fileSizeBytes: 6,
        platform: 'YouTube',
        addedAt: 1000,
      );

      await handler.setQueueAndPlay([offlineTrack], 0);
      expect(handler.currentTrackNotifier.value?.id, 'off1');
      expect(handler.playbackErrorNotifier.value, isNull);
      await handler.disposeHandler();
    });

    test('AnalyticsService ranks completed artists higher than skipped tracks', () {
      final now = DateTime.now().millisecondsSinceEpoch;
      final analytics = AnalyticsService();
      final profile = analytics.buildTasteProfile(
        history: [
          ListeningEvent(
            trackId: 't1',
            title: 'Cyber Synthwave Dream',
            artist: 'Kavinsky',
            platform: 'YouTube',
            playedMs: 210000,
            durationMs: 210000,
            completed: true,
            skippedEarly: false,
            playedAt: now - 1000,
          ),
          ListeningEvent(
            trackId: 't2',
            title: 'Random Track',
            artist: 'Skipped Artist',
            platform: 'YouTube',
            playedMs: 5000,
            durationMs: 180000,
            completed: false,
            skippedEarly: true,
            playedAt: now - 2000,
          ),
        ],
        libraryTracks: const [],
      );

      expect(profile.topArtist, 'Kavinsky');
      expect(profile.completionRatePercent, 50);
      expect(profile.topKeywords, contains('synthwave'));
    });

    test('AudioHandler queue supports playNext, addToQueue, reorder, remove', () async {
      final handler = SoundFlowAudioHandler(
        resolveFreshTrack: (t, {skipFastInnerTube = false}) async => t,
        headlessForTest: true,
      );

      Track mk(String id) => Track(
            id: id,
            sourceUrl: 'local://$id',
            title: 'Track $id',
            artist: 'Artist',
            durationMs: 100000,
            platform: 'Local',
            addedAt: 1000,
          );

      await handler.setQueueAndPlay([mk('1'), mk('2')], 0);
      await handler.addToQueue(mk('3'));
      await handler.playNext(mk('next'));

      expect(
        handler.queueTracksNotifier.value.map((t) => t.id).toList(),
        ['1', 'next', '2', '3'],
      );

      handler.reorderQueue(3, 1);
      expect(
        handler.queueTracksNotifier.value.map((t) => t.id).toList(),
        ['1', '3', 'next', '2'],
      );

      await handler.removeFromQueue(2);
      expect(
        handler.queueTracksNotifier.value.map((t) => t.id).toList(),
        ['1', '3', '2'],
      );

      handler.clearUpcomingQueue();
      expect(handler.queueTracksNotifier.value.map((t) => t.id).toList(), ['1']);
      await handler.disposeHandler();
    });
  });

  group('SoundFlow UI & controller widget tests', () {
    testWidgets(
        'renders 4 tabs including Spotify Feed, offline badge, language switching, miniplayer and full player',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final tempDir = Directory.systemTemp.createTempSync('sf_ui_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final offlineFile = File('${tempDir.path}/t_offline.m4a');
      offlineFile.writeAsBytesSync([1, 2, 3, 4]);

      final db = _InMemoryDatabaseService();
      await tester.runAsync(() async {
        await db.upsertTrack(
          Track(
            id: 't_offline',
            sourceUrl: 'https://youtube.com/watch?v=abc123',
            streamUrl: 'https://audio.example.com/stream.m4a',
            title: 'Neon Horizon',
            artist: 'SoundFlow Lab',
            durationMs: 204000,
            localAudioPath: offlineFile.path,
            fileSizeBytes: 1024 * 1024 * 3,
            platform: 'YouTube',
            addedAt: 2000,
          ),
        );
      });

      final cache = CacheService(
        rootDirProvider: () async => tempDir,
        httpClient: MockClient((_) async => http.Response('', 404)),
      );
      final native = _FakeNativeBridge();
      final extractor = ExtractorService(
        nativeBridge: native,
        httpClient: MockClient((_) async => http.Response('', 404)),
      );

      late SoundFlowController controller;
      final audioHandler = SoundFlowAudioHandler(
        cacheService: cache,
        resolveFreshTrack: (t, {skipFastInnerTube = false}) async => t,
        headlessForTest: true,
      );

      controller = SoundFlowController(
        databaseService: db,
        settingsService: SettingsService(),
        extractorService: extractor,
        cacheService: cache,
        nativeBridge: native,
        audioHandler: audioHandler,
        recommendationService: _FakeRecommendationService(),
      );
      addTearDown(() => controller.dispose());

      await tester.runAsync(() async {
        await controller.initialize();
        await controller.refreshRecommendations();
      });
      await tester.pumpWidget(SoundFlowApp(controller: controller));
      await tester.pump();

      // 4 bottom tabs in Ukrainian
      expect(find.text('Пошук'), findsOneWidget);
      expect(find.text('Медіатека'), findsOneWidget);
      expect(find.text('Плейлисти'), findsOneWidget);
      expect(find.text('Налаштування'), findsOneWidget);

      // Search & Variations tab has no broken analytics card and shows library-based recommendations
      expect(find.text('Аналітика смаку'), findsNothing);
      expect(find.text('Варіації та схоже до ваших треків'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Midnight Synthwave Drive'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Midnight Synthwave Drive'), findsOneWidget);

      // Switch to Library tab and verify offline badge
      await tester.tap(find.text('Медіатека'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      expect(find.text('Офлайн'), findsOneWidget);

      // Start playback and verify Spotify-style MiniPlayerBar appears
      await tester.runAsync(() => controller.audio.setQueueAndPlay(
            controller.tracksNotifier.value,
            0,
          ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 280));
      expect(find.text('Neon Horizon'), findsWidgets);

      // Tap Settings tab and switch language to English
      await tester.tap(find.text('Налаштування'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 260));
      await tester.scrollUntilVisible(
        find.text('Економія трафіку (64 kbps)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Економія трафіку (64 kbps)'), findsOneWidget);

      await tester.runAsync(() => controller.setLocale(AppLocale.en));
      await tester.pump();

      expect(find.text('Discover'), findsOneWidget);
      expect(find.text('Library'), findsOneWidget);
      expect(find.text('Playlists'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);

      // Tap mini-player to open FullPlayerScreen and check speed controls
      await tester.tap(find.text('Neon Horizon').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Saved offline'), findsOneWidget);
      expect(find.text('1.0x'), findsOneWidget);
      expect(find.text('1.2x'), findsOneWidget);
    });

    test('RecommendationService detects Hardtekk, Remix, Slowed, and Sped Up variations', () {
      expect(
        RecommendationService.detectVariation('Track Name (Hardtekk Remix)'),
        TrackVariationBadge.hardtekk,
      );
      expect(
        RecommendationService.detectVariation('Song - Slowed & Reverb'),
        TrackVariationBadge.slowed,
      );
      expect(
        RecommendationService.detectVariation('Song (Nightcore / Sped Up)'),
        TrackVariationBadge.spedUp,
      );
      expect(
        RecommendationService.detectVariation('Song (Phonk Bass Boosted)'),
        TrackVariationBadge.bass,
      );
      expect(
        RecommendationService.detectVariation('Song (VIP Remix)'),
        TrackVariationBadge.remix,
      );
      expect(
        RecommendationService.detectVariation('Song Official Audio'),
        TrackVariationBadge.original,
      );
    });

    test('Playlists preserve tracks across updates and support direct add from search/recommendations', () async {
      SharedPreferences.setMockInitialValues({'auto_cache': false});
      final db = _InMemoryDatabaseService();
      final prefs = SettingsService();
      final native = _FakeNativeBridge();
      final extractor = ExtractorService(
        nativeBridge: native,
        httpClient: MockClient((_) async => http.Response('', 200)),
      );
      final cache = CacheService(
        httpClient: MockClient((_) async => http.Response.bytes([1, 2, 3], 200)),
        rootDirProvider: () async => Directory.systemTemp,
      );
      final audioHandler = SoundFlowAudioHandler(
        resolveFreshTrack: (t, {skipFastInnerTube = false}) async => t,
        headlessForTest: true,
      );
      final controller = SoundFlowController(
        databaseService: db,
        settingsService: prefs,
        extractorService: extractor,
        cacheService: cache,
        nativeBridge: native,
        audioHandler: audioHandler,
      );
      addTearDown(() => controller.dispose());
      await controller.initialize();

      final pl = await controller.createPlaylist('Gym Hardtekk');
      const rec = RecommendedTrack(
        url: 'https://youtu.be/dQw4w9WgXcQ?si=share123',
        title: 'Hardtekk Test',
        artist: 'Artist',
        durationMs: 180000,
        artworkUrl: null,
        reasonType: RecommendationReasonType.freshPick,
        reasonArg: '',
      );

      await controller.addRecommendationToPlaylist(pl.id, rec);
      expect(controller.playlistsNotifier.value.first.trackIds.length, 1);

      // Canonical URL deduplication keeps the same track id in the playlist
      final savedAgain = await controller.saveRecommendationToLibrary(
        const RecommendedTrack(
          url: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
          title: 'Hardtekk Test',
          artist: 'Artist',
          durationMs: 180000,
          artworkUrl: null,
          reasonType: RecommendationReasonType.freshPick,
          reasonArg: '',
        ),
        downloadOffline: false,
      );
      expect(
        controller.playlistsNotifier.value.first.trackIds,
        contains(savedAgain.id),
      );
    });

    test('ExtractorService fast InnerTube resolver picks audio/mp4 and skips LOGIN_REQUIRED', () async {
      var calls = 0;
      final mockHttp = MockClient((req) async {
        if (req.method == 'HEAD') {
          return http.Response('', 200);
        }
        if (req.url.path.contains('visitor_id')) {
          return http.Response(
            jsonEncode({
              'responseContext': {'visitorData': 'Cgt0ZXN0X3Zpc2l0b3I%3D'},
            }),
            200,
          );
        }
        calls++;
        if (calls == 1) {
          return http.Response(
            jsonEncode({'playabilityStatus': {'status': 'LOGIN_REQUIRED'}}),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'playabilityStatus': {'status': 'OK'},
            'videoDetails': {
              'title': 'Fast Track',
              'author': 'Fast Artist',
              'lengthSeconds': '195',
              'thumbnail': {
                'thumbnails': [
                  {'url': 'https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg'}
                ],
              },
            },
            'streamingData': {
              'adaptiveFormats': [
                {
                  'itag': 137,
                  'mimeType': 'video/mp4; codecs="avc1"',
                  'bitrate': 2500000,
                  'url': 'https://rr1.googlevideo.com/video',
                },
                {
                  'itag': 249,
                  'mimeType': 'audio/webm; codecs="opus"',
                  'bitrate': 58000,
                  'url': 'https://rr1.googlevideo.com/audio_64',
                },
                {
                  'itag': 140,
                  'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                  'bitrate': 130000,
                  'url': 'https://rr1.googlevideo.com/audio_140',
                },
              ],
            },
          }),
          200,
        );
      });

      final extractor = ExtractorService(
        nativeBridge: _FakeNativeBridge(),
        httpClient: mockHttp,
      );
      final res = await extractor.extractYouTubeInnerTubeFast(
        'https://youtu.be/dQw4w9WgXcQ',
        quality: AudioQualityPreset.high160,
      );
      expect(res, isNotNull);
      expect(res!.streamUrl, 'https://rr1.googlevideo.com/audio_140');
      expect(res.extension, 'm4a');
      expect(res.title, 'Fast Track');
      expect(res.durationMs, 195000);
      expect(res.streamHeaders['User-Agent'], isNotEmpty);
    });

    test('VoiceCommandParser parses playback, play/queue, variations, and sung lyrics', () {
      final pauseCmd = VoiceCommandParser.parse('пауза');
      expect(pauseCmd.action, VoiceIntentAction.pause);

      final playHardtekk = VoiceCommandParser.parse('Включи метаморфозис хардтек');
      expect(playHardtekk.action, VoiceIntentAction.playFirst);
      expect(playHardtekk.filter, SearchVariationFilter.hardtekk);
      expect(playHardtekk.query, 'метаморфозис хардтек');

      final queueSlowed = VoiceCommandParser.parse('В чергу phonk повільніше');
      expect(queueSlowed.action, VoiceIntentAction.queueFirst);
      expect(queueSlowed.filter, SearchVariationFilter.slowed);

      final lyrics = VoiceCommandParser.parse(
        'знайди пісню де співають never gonna give you up',
      );
      expect(lyrics.action, VoiceIntentAction.search);
      expect(lyrics.looksLikeLyrics, isTrue);
      expect(lyrics.query, 'never gonna give you up');
    });

    test('AppUpdater compares semantic versions accurately', () {
      expect(AppUpdater.isVersionNewer('2.1.0', '2.0.0'), isTrue);
      expect(AppUpdater.isVersionNewer('v2.0.1', '2.0.0'), isTrue);
      expect(AppUpdater.isVersionNewer('2.0.0', '2.0.0'), isFalse);
      expect(AppUpdater.isVersionNewer('1.9.9', '2.0.0'), isFalse);
    });

    test('FeedbackService builds clean GitHub issue URI with diagnostics', () {
      final uri = FeedbackService.buildGithubIssueUri(
        category: FeedbackCategory.bug,
        rating: 4,
        message: 'Тестовий баг',
        appVersion: '2.0.0',
        deviceModel: 'Pixel 8',
        sdkInt: 34,
      );
      expect(uri.host, 'github.com');
      expect(uri.path, '/pyfustuk/SoundFlow/issues/new');
      expect(uri.queryParameters['labels'], 'bug');
      expect(uri.queryParameters['body'], contains('SoundFlow v2.0.0'));
      expect(uri.queryParameters['body'], contains('Pixel 8'));
    });

    test('SoundFlowAudioHandler supports custom selected-tracks loop subset', () async {
      final handler = SoundFlowAudioHandler(
        resolveFreshTrack: (t, {bool skipFastInnerTube = false}) async => t,
        headlessForTest: true,
      );
      final tracks = [
        const Track(
          id: 't1',
          sourceUrl: 'https://youtu.be/1',
          title: 'One',
          artist: 'A',
          durationMs: 10000,
          qualityKbps: 160,
          platform: 'YouTube',
          addedAt: 1,
        ),
        const Track(
          id: 't2',
          sourceUrl: 'https://youtu.be/2',
          title: 'Two',
          artist: 'A',
          durationMs: 10000,
          qualityKbps: 160,
          platform: 'YouTube',
          addedAt: 2,
        ),
        const Track(
          id: 't3',
          sourceUrl: 'https://youtu.be/3',
          title: 'Three',
          artist: 'A',
          durationMs: 10000,
          qualityKbps: 160,
          platform: 'YouTube',
          addedAt: 3,
        ),
      ];
      await handler.playLoopedTracks(tracks, {'t1', 't3'});
      expect(handler.repeatModeNotifier.value, RepeatModeOption.selected);
      expect(handler.currentTrackNotifier.value?.id, 't1');
      await handler.skipToNext();
      expect(handler.currentTrackNotifier.value?.id, 't3');
      await handler.skipToNext();
      expect(handler.currentTrackNotifier.value?.id, 't1');
      await handler.disposeHandler();
    });
  });
}
