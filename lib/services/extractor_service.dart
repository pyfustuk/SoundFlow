import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../models/app_settings.dart';
import 'native_bridge_service.dart';

class ExtractedTrackInfo {
  const ExtractedTrackInfo({
    required this.sourceUrl,
    required this.streamUrl,
    required this.title,
    required this.artist,
    required this.durationMs,
    required this.platform,
    required this.qualityKbps,
    this.streamHeaders = const {},
    this.artworkUrl,
    this.streamExpiresAt,
    this.extension = 'm4a',
  });

  final String sourceUrl;
  final String streamUrl;
  final Map<String, String> streamHeaders;
  final String title;
  final String artist;
  final int durationMs;
  final String? artworkUrl;
  final String platform;
  final int qualityKbps;
  final int? streamExpiresAt;
  final String extension;
}

class ExtractedPlaylistEntry {
  const ExtractedPlaylistEntry({
    required this.url,
    required this.title,
    required this.artist,
    required this.durationMs,
    this.artworkUrl,
  });

  final String url;
  final String title;
  final String artist;
  final int durationMs;
  final String? artworkUrl;
}

class ExtractedPlaylistInfo {
  const ExtractedPlaylistInfo({
    required this.title,
    required this.sourceUrl,
    required this.entries,
    this.artworkUrl,
  });

  final String title;
  final String sourceUrl;
  final String? artworkUrl;
  final List<ExtractedPlaylistEntry> entries;
}

class ExtractorService {
  ExtractorService({
    NativeBridgeService? nativeBridge,
    http.Client? httpClient,
    YoutubeExplode? youtubeExplode,
  })  : _native = nativeBridge ?? NativeBridgeService(),
        _http = httpClient ?? http.Client(),
        _yt = youtubeExplode ?? YoutubeExplode();

  final NativeBridgeService _native;
  final http.Client _http;
  final YoutubeExplode _yt;

  String activeEngineName = 'youtubedl-android + youtube_explode_dart';

  static final RegExp _urlRegex = RegExp(
    r'https?://[^\s<>"\]\)]+',
    caseSensitive: false,
  );

  static String? extractUrlFromText(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final match = _urlRegex.firstMatch(trimmed);
    if (match == null) return null;
    var url = match.group(0)!;
    while (url.endsWith('.') || url.endsWith(',') || url.endsWith('!')) {
      url = url.substring(0, url.length - 1);
    }
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) return null;
    return uri.toString();
  }

  static String canonicalizeSourceUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (isYouTubeUrl(trimmed)) {
      final vid = VideoId.parseVideoId(trimmed);
      if (vid != null && vid.isNotEmpty) {
        return 'https://www.youtube.com/watch?v=$vid';
      }
    }
    return trimmed;
  }

  static bool isYouTubeUrl(String url) {
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    return host.contains('youtube.com') ||
        host.contains('youtu.be') ||
        host.contains('music.youtube.com');
  }

  static bool isDirectAudioUrl(String url) {
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    const exts = ['.mp3', '.m4a', '.opus', '.ogg', '.aac', '.wav', '.flac'];
    return exts.any(path.endsWith);
  }

  static String detectPlatform(String url, [String? extractorKey]) {
    if (extractorKey != null && extractorKey.trim().isNotEmpty) {
      final k = extractorKey.toLowerCase();
      if (k.contains('youtube')) return 'YouTube';
      if (k.contains('soundcloud')) return 'SoundCloud';
      if (k.contains('tiktok')) return 'TikTok';
      if (k.contains('instagram')) return 'Instagram';
      return extractorKey;
    }
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    if (host.contains('youtube') || host.contains('youtu.be')) {
      return 'YouTube';
    }
    if (host.contains('soundcloud')) return 'SoundCloud';
    if (host.contains('tiktok')) return 'TikTok';
    if (host.contains('instagram')) return 'Instagram';
    if (isDirectAudioUrl(url)) return 'Direct Audio';
    return host.isEmpty ? 'Web' : host.replaceFirst('www.', '');
  }

  Future<Map<String, dynamic>> checkNativeStatus() async {
    final status = await _native.getExtractorStatus();
    if (status['ready'] == true) {
      activeEngineName = 'youtubedl-android (yt-dlp) + YouTube fallback';
    } else {
      activeEngineName = 'youtube_explode_dart + Direct Audio';
    }
    return status;
  }

  Future<ExtractedTrackInfo> extractTrack(
    String rawInput, {
    required AudioQualityPreset quality,
    bool skipFastInnerTube = false,
  }) async {
    final url = extractUrlFromText(rawInput);
    if (url == null) {
      throw const FormatException('Invalid URL');
    }

    if (isDirectAudioUrl(url)) {
      return _extractDirectAudio(url, quality: quality);
    }

    // Check if Content-Type header says audio/* even without file extension (skip for known YouTube URLs to save 300ms)
    if (!isYouTubeUrl(url)) {
      try {
        final headResp = await _http
            .head(Uri.parse(url))
            .timeout(const Duration(seconds: 4));
        final ct = (headResp.headers['content-type'] ?? '').toLowerCase();
        if (ct.startsWith('audio/')) {
          return _extractDirectAudio(url, quality: quality, contentType: ct);
        }
      } catch (_) {
        // Proceed to platform extractors
      }
    }

    // 1. Ultra-fast direct YouTube InnerTube path (~0.4s, verified with 50ms HEAD so ExoPlayer never hits 403).
    if (!skipFastInnerTube && isYouTubeUrl(url)) {
      final fast = await extractYouTubeInnerTubeFast(url, quality: quality);
      if (fast != null) {
        return fast;
      }
    }

    // 2. Universal native engine: youtubedl-android (yt-dlp + QuickJS JS signature solver).
    final rawJson = await _native.extractTrackJson(
      url: url,
      maxBitrateKbps: quality.kbps,
    );
    if (rawJson != null && rawJson.trim().isNotEmpty) {
      final parsed = _parseYtdlpTrackJson(rawJson, url, quality);
      if (parsed != null) {
        return parsed;
      }
    }

    // 3. Fallback for YouTube when native engine is unavailable (e.g. unit tests).
    if (isYouTubeUrl(url)) {
      try {
        return await _extractWithYoutubeExplode(url, quality: quality)
            .timeout(const Duration(seconds: 12));
      } catch (_) {}
    }

    throw Exception('Unable to extract audio stream for $url');
  }

  Future<ExtractedPlaylistInfo> extractPlaylist(String rawInput) async {
    final url = extractUrlFromText(rawInput);
    if (url == null) {
      throw const FormatException('Invalid URL');
    }

    // Fast path for YouTube playlists in pure Dart (with yt-dlp fallback on error)
    if (isYouTubeUrl(url)) {
      final uri = Uri.parse(url);
      final listId = uri.queryParameters['list'];
      if (listId != null && listId.isNotEmpty) {
        try {
          final playlist = await _yt.playlists
              .get(listId)
              .timeout(const Duration(seconds: 12));
          final videos = await _yt.playlists
              .getVideos(listId)
              .take(60)
              .toList()
              .timeout(const Duration(seconds: 18));
          if (videos.isNotEmpty) {
            final entries = videos
                .map(
                  (v) => ExtractedPlaylistEntry(
                    url: 'https://www.youtube.com/watch?v=${v.id.value}',
                    title: v.title,
                    artist: v.author,
                    durationMs: v.duration?.inMilliseconds ?? 0,
                    artworkUrl: v.thumbnails.highResUrl,
                  ),
                )
                .toList();
            return ExtractedPlaylistInfo(
              title: playlist.title,
              sourceUrl: url,
              artworkUrl:
                  entries.isNotEmpty ? entries.first.artworkUrl : null,
              entries: entries,
            );
          }
        } catch (_) {
          // Fall through to yt-dlp --flat-playlist
        }
      }
    }

    // Universal playlist extraction (SoundCloud sets, YouTube, etc.) via yt-dlp
    final rawJson = await _native.extractPlaylistJson(url: url, limit: 60);
    if (rawJson != null && rawJson.trim().isNotEmpty) {
      final parsed = _parseYtdlpPlaylistJson(rawJson, url);
      if (parsed != null && parsed.entries.isNotEmpty) {
        return parsed;
      }
    }

    throw Exception('Playlist not found or unsupported URL');
  }

  ExtractedTrackInfo _extractDirectAudio(
    String url, {
    required AudioQualityPreset quality,
    String? contentType,
  }) {
    final uri = Uri.parse(url);
    final lastSegment = uri.pathSegments.isNotEmpty
        ? Uri.decodeComponent(uri.pathSegments.last)
        : 'Audio Track';
    final dotIndex = lastSegment.lastIndexOf('.');
    final title = dotIndex > 0 ? lastSegment.substring(0, dotIndex) : lastSegment;
    var ext = dotIndex > 0 ? lastSegment.substring(dotIndex + 1).toLowerCase() : 'mp3';
    if (contentType != null) {
      if (contentType.contains('mp4') || contentType.contains('m4a')) {
        ext = 'm4a';
      } else if (contentType.contains('opus')) {
        ext = 'opus';
      } else if (contentType.contains('ogg')) {
        ext = 'ogg';
      }
    }

    return ExtractedTrackInfo(
      sourceUrl: url,
      streamUrl: url,
      title: title.isEmpty ? 'Direct Audio' : title,
      artist: uri.host.replaceFirst('www.', ''),
      durationMs: 0,
      platform: 'Direct Audio',
      qualityKbps: quality.kbps,
      extension: ext,
    );
  }

  ExtractedTrackInfo? _parseYtdlpTrackJson(
    String rawJson,
    String fallbackUrl,
    AudioQualityPreset quality,
  ) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return null;

      String? streamUrl = decoded['url'] as String?;
      var ext = (decoded['ext'] as String?) ?? 'm4a';
      Map<String, String> headers = _readHeaders(decoded['http_headers']);

      // Prefer pure audio format entry if root json holds requested_formats
      final reqFormats = decoded['requested_formats'];
      if ((streamUrl == null || streamUrl.isEmpty) && reqFormats is List) {
        for (final f in reqFormats) {
          if (f is Map && (f['acodec'] ?? 'none') != 'none') {
            final vcodec = (f['vcodec'] ?? 'none').toString();
            if (vcodec == 'none' || streamUrl == null) {
              streamUrl = f['url'] as String?;
              ext = (f['ext'] as String?) ?? ext;
              final fh = _readHeaders(f['http_headers']);
              if (fh.isNotEmpty) headers = fh;
              if (vcodec == 'none') break;
            }
          }
        }
      }

      if (streamUrl == null || streamUrl.isEmpty) {
        final formats = decoded['formats'];
        if (formats is List) {
          final audioOnly = formats.whereType<Map>().where((f) {
            final ac = (f['acodec'] ?? 'none').toString();
            final vc = (f['vcodec'] ?? 'none').toString();
            final u = f['url'] as String?;
            return u != null && u.isNotEmpty && ac != 'none' && vc == 'none';
          }).toList();
          if (audioOnly.isNotEmpty) {
            audioOnly.sort((a, b) {
              final abrA = (a['abr'] as num?)?.toDouble() ?? 0;
              final abrB = (b['abr'] as num?)?.toDouble() ?? 0;
              if (quality == AudioQualityPreset.economy64) {
                return (abrA - 64).abs().compareTo((abrB - 64).abs());
              }
              return abrB.compareTo(abrA);
            });
            final chosen = audioOnly.first;
            streamUrl = chosen['url'] as String?;
            ext = (chosen['ext'] as String?) ?? ext;
            final fh = _readHeaders(chosen['http_headers']);
            if (fh.isNotEmpty) headers = fh;
          }
        }
      }

      if (streamUrl == null || streamUrl.isEmpty) return null;

      final title = ((decoded['track'] as String?)?.trim().isNotEmpty == true
              ? decoded['track'] as String
              : (decoded['title'] as String?)) ??
          'Audio';
      final artist = ((decoded['artist'] as String?)?.trim().isNotEmpty == true
              ? decoded['artist'] as String
              : (decoded['uploader'] as String?) ??
                  (decoded['channel'] as String?)) ??
          '';
      final durationSec = (decoded['duration'] as num?)?.toDouble() ?? 0;
      final thumb = _pickThumbnail(decoded);
      final platform = detectPlatform(
        fallbackUrl,
        decoded['extractor_key'] as String?,
      );
      final canonicalUrl =
          (decoded['webpage_url'] as String?) ?? fallbackUrl;

      // Stream URLs from platforms typically stay fresh ~4 hours.
      final expiresAt = DateTime.now()
          .add(const Duration(hours: 4))
          .millisecondsSinceEpoch;

      return ExtractedTrackInfo(
        sourceUrl: canonicalUrl,
        streamUrl: streamUrl,
        streamHeaders: headers,
        title: title.trim(),
        artist: artist.trim(),
        durationMs: (durationSec * 1000).round(),
        artworkUrl: thumb,
        platform: platform,
        qualityKbps: quality.kbps,
        streamExpiresAt: expiresAt,
        extension: ext == 'webm' ? 'opus' : ext,
      );
    } catch (_) {
      return null;
    }
  }

  ExtractedPlaylistInfo? _parseYtdlpPlaylistJson(
    String rawJson,
    String fallbackUrl,
  ) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return null;
      final title = (decoded['title'] as String?) ?? 'Imported Playlist';
      final rawEntries = decoded['entries'];
      if (rawEntries is! List) return null;

      final entries = <ExtractedPlaylistEntry>[];
      for (final item in rawEntries) {
        if (item is! Map) continue;
        final itemUrl = (item['webpage_url'] as String?) ??
            (item['url'] as String?) ??
            ((item['id'] is String && isYouTubeUrl(fallbackUrl))
                ? 'https://www.youtube.com/watch?v=${item['id']}'
                : null);
        if (itemUrl == null || itemUrl.isEmpty) continue;
        final durSec = (item['duration'] as num?)?.toDouble() ?? 0;
        entries.add(
          ExtractedPlaylistEntry(
            url: itemUrl,
            title: (item['title'] as String?) ?? 'Track',
            artist: (item['uploader'] as String?) ??
                (item['channel'] as String?) ??
                '',
            durationMs: (durSec * 1000).round(),
            artworkUrl: _pickThumbnail(Map<String, dynamic>.from(item)),
          ),
        );
      }

      return ExtractedPlaylistInfo(
        title: title,
        sourceUrl: fallbackUrl,
        artworkUrl: entries.isNotEmpty ? entries.first.artworkUrl : null,
        entries: entries,
      );
    } catch (_) {
      return null;
    }
  }

  static const List<({String clientId, Map<String, dynamic> client})>
      _fastInnerTubeClients = [
    (
      clientId: '101',
      client: {
        'clientName': 'VISIONOS',
        'clientVersion': '1.02',
        'deviceMake': 'Apple',
        'deviceModel': 'RealityDevice17,1',
        'userAgent':
            'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15',
        'osName': 'visionOS',
        'osVersion': '26.5.23O471',
        'hl': 'en',
      },
    ),
    (
      clientId: '28',
      client: {
        'clientName': 'ANDROID_VR',
        'clientVersion': '1.65.10',
        'deviceMake': 'Oculus',
        'deviceModel': 'Quest 3',
        'androidSdkVersion': 32,
        'userAgent':
            'com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip',
        'osName': 'Android',
        'osVersion': '12L',
        'hl': 'en',
      },
    ),
    (
      clientId: '5',
      client: {
        'clientName': 'IOS',
        'clientVersion': '20.10.4',
        'deviceMake': 'Apple',
        'deviceModel': 'iPhone16,2',
        'osName': 'iPhone',
        'osVersion': '18.3.2.22D82',
        'userAgent':
            'com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)',
        'hl': 'en',
      },
    ),
    (
      clientId: '3',
      client: {
        'clientName': 'ANDROID',
        'clientVersion': '20.10.38',
        'androidSdkVersion': 30,
        'userAgent':
            'com.google.android.youtube/20.10.38 (Linux; U; Android 11) gzip',
        'osName': 'Android',
        'osVersion': '11',
        'hl': 'en',
      },
    ),
  ];

  String? _cachedVisitorData;
  int _visitorDataFetchedAt = 0;

  Future<String?> _getVisitorData({bool forceRefresh = false}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!forceRefresh &&
        _cachedVisitorData != null &&
        _cachedVisitorData!.isNotEmpty &&
        (now - _visitorDataFetchedAt) < 2 * 60 * 60 * 1000) {
      return _cachedVisitorData;
    }
    try {
      final first = _fastInnerTubeClients.first;
      final ua = first.client['userAgent'] as String;
      final resp = await _http
          .post(
            Uri.parse(
              'https://www.youtube.com/youtubei/v1/visitor_id?prettyPrint=false',
            ),
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': ua,
              'X-YouTube-Client-Name': first.clientId,
              'X-YouTube-Client-Version':
                  first.client['clientVersion'] as String,
              'Origin': 'https://www.youtube.com',
            },
            body: jsonEncode({
              'context': {'client': first.client},
            }),
          )
          .timeout(const Duration(seconds: 4));
      if (resp.statusCode == 200 && resp.body.isNotEmpty) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map) {
          final rc = decoded['responseContext'];
          final vdata = rc is Map ? rc['visitorData'] as String? : null;
          if (vdata != null && vdata.isNotEmpty) {
            _cachedVisitorData = vdata;
            _visitorDataFetchedAt = now;
            return vdata;
          }
        }
      }
    } catch (_) {}
    return _cachedVisitorData;
  }

  /// Direct YouTube InnerTube `/youtubei/v1/player` audio-only resolver (~0.35s).
  /// Uses VISIONOS + visitorData first (zero PO-token 403, zero bot check, zero Python startup).
  Future<ExtractedTrackInfo?> extractYouTubeInnerTubeFast(
    String rawUrl, {
    required AudioQualityPreset quality,
  }) async {
    final videoId = VideoId.parseVideoId(rawUrl);
    if (videoId == null || videoId.isEmpty) return null;

    final visitorData = await _getVisitorData();
    final playerUri =
        Uri.parse('https://www.youtube.com/youtubei/v1/player?prettyPrint=false');

    for (final entry in _fastInnerTubeClients) {
      final clientMap = Map<String, dynamic>.from(entry.client);
      if (visitorData != null && visitorData.isNotEmpty) {
        clientMap['visitorData'] = visitorData;
      }
      final ua = clientMap['userAgent'] as String;
      final reqHeaders = <String, String>{
        'Content-Type': 'application/json',
        'User-Agent': ua,
        'X-YouTube-Client-Name': entry.clientId,
        'X-YouTube-Client-Version': clientMap['clientVersion'] as String,
        'Origin': 'https://www.youtube.com',
        if (visitorData != null && visitorData.isNotEmpty)
          'X-Goog-Visitor-Id': visitorData,
      };
      try {
        final resp = await _http
            .post(
              playerUri,
              headers: reqHeaders,
              body: jsonEncode({
                'videoId': videoId,
                'context': {'client': clientMap},
                'contentCheckOk': true,
                'racyCheckOk': true,
              }),
            )
            .timeout(const Duration(seconds: 6));

        if (resp.statusCode != 200 || resp.body.isEmpty) continue;
        final decoded = jsonDecode(resp.body);
        if (decoded is! Map<String, dynamic>) continue;

        final playStatus =
            (decoded['playabilityStatus'] as Map?)?['status'] as String?;
        if (playStatus != 'OK') continue;

        final streamingData = decoded['streamingData'];
        if (streamingData is! Map) continue;
        final adaptive = streamingData['adaptiveFormats'];
        if (adaptive is! List) continue;

        final audioFormats = adaptive.whereType<Map>().where((f) {
          final mime = (f['mimeType'] as String?) ?? '';
          final u = f['url'] as String?;
          return mime.startsWith('audio/') && u != null && u.isNotEmpty;
        }).toList();

        if (audioFormats.isEmpty) continue;

        audioFormats.sort((a, b) {
          final brA = (a['bitrate'] as num?)?.toInt() ?? 0;
          final brB = (b['bitrate'] as num?)?.toInt() ?? 0;
          return brA.compareTo(brB);
        });

        final Map chosen;
        if (quality == AudioQualityPreset.economy64) {
          final low = audioFormats
              .where((f) => ((f['bitrate'] as num?)?.toInt() ?? 0) <= 85000)
              .toList();
          chosen = low.isNotEmpty ? low.last : audioFormats.first;
        } else {
          final mp4 = audioFormats
              .where((f) =>
                  ((f['mimeType'] as String?) ?? '').contains('audio/mp4'))
              .toList();
          chosen = mp4.isNotEmpty ? mp4.last : audioFormats.last;
        }

        final streamUrl = chosen['url'] as String;
        final mime = (chosen['mimeType'] as String?) ?? '';
        final ext = mime.contains('mp4') ? 'm4a' : 'opus';

        // Fast ~50ms HEAD verification: rejects PO-token 403 streams immediately instead of stalling ExoPlayer.
        try {
          final probe = await _http
              .head(Uri.parse(streamUrl), headers: {'User-Agent': ua})
              .timeout(const Duration(seconds: 3));
          if (probe.statusCode < 200 || probe.statusCode >= 300) {
            continue;
          }
        } catch (_) {
          continue;
        }

        final details = decoded['videoDetails'];
        final title = (details is Map ? details['title'] as String? : null) ??
            'YouTube Audio';
        final author =
            (details is Map ? details['author'] as String? : null) ?? '';
        final lengthSec = int.tryParse(
                (details is Map ? details['lengthSeconds']?.toString() : null) ??
                    '0') ??
            0;
        String? thumb;
        if (details is Map && details['thumbnail'] is Map) {
          final thumbs = (details['thumbnail'] as Map)['thumbnails'];
          if (thumbs is List && thumbs.isNotEmpty) {
            final last = thumbs.last;
            if (last is Map && last['url'] is String) {
              thumb = last['url'] as String;
            }
          }
        }
        thumb ??= 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg';

        return ExtractedTrackInfo(
          sourceUrl: 'https://www.youtube.com/watch?v=$videoId',
          streamUrl: streamUrl,
          streamHeaders: {'User-Agent': ua},
          title: title.trim(),
          artist: author.trim(),
          durationMs: lengthSec * 1000,
          artworkUrl: thumb,
          platform: 'YouTube',
          qualityKbps: quality.kbps,
          streamExpiresAt: DateTime.now()
              .add(const Duration(hours: 4))
              .millisecondsSinceEpoch,
          extension: ext,
        );
      } catch (_) {
        // Try next InnerTube client
      }
    }

    return null;
  }

  Future<({AudioOnlyStreamInfo stream, Map<String, String> headers})>
      _resolveYouTubeAudioStream(
    dynamic videoId,
    AudioQualityPreset quality,
  ) async {
    StreamManifest? manifest;
    YoutubeApiClient usedClient = YoutubeApiClient.androidVr;

    for (final client in [
      YoutubeApiClient.androidVr,
      YoutubeApiClient.ios,
      YoutubeApiClient.tv,
      YoutubeApiClient.androidSdkless,
    ]) {
      try {
        manifest = await _yt.videos.streamsClient.getManifest(
          videoId,
          ytClients: [client],
        );
        if (manifest.audioOnly.isNotEmpty) {
          usedClient = client;
          break;
        }
      } catch (_) {}
    }

    if (manifest == null || manifest.audioOnly.isEmpty) {
      throw Exception('No audio-only streams found');
    }

    final audioStreams = manifest.audioOnly.toList();
    audioStreams.sort((a, b) => a.bitrate.compareTo(b.bitrate));

    final AudioOnlyStreamInfo chosen;
    if (quality == AudioQualityPreset.economy64) {
      final lowStreams = audioStreams
          .where((s) => s.bitrate.kiloBitsPerSecond <= 85)
          .toList();
      chosen = lowStreams.isNotEmpty ? lowStreams.last : audioStreams.first;
    } else {
      final preferred = audioStreams
          .where((s) => s.bitrate.kiloBitsPerSecond <= 192)
          .toList();
      final pool = preferred.isNotEmpty ? preferred : audioStreams;
      final mp4 = pool.where((s) => s.container.name == 'mp4').toList();
      chosen = mp4.isNotEmpty ? mp4.last : pool.last;
    }

    final clientInfo =
        usedClient.payload['context']?['client'] as Map<String, dynamic>?;
    final ua = clientInfo?['userAgent'] as String?;
    final headers = <String, String>{
      if (ua != null && ua.isNotEmpty) 'User-Agent': ua,
    };

    return (stream: chosen, headers: headers);
  }

  Future<({Stream<List<int>> stream, int totalBytes, String ext})?>
      openYouTubeDownloadStream(
    String url,
    AudioQualityPreset quality,
  ) async {
    if (!isYouTubeUrl(url)) return null;
    final videoId = VideoId.parseVideoId(url);
    if (videoId == null) return null;
    final resolved = await _resolveYouTubeAudioStream(videoId, quality);
    final ext = resolved.stream.container.name == 'mp4' ? 'm4a' : 'opus';
    return (
      stream: _yt.videos.streamsClient.get(resolved.stream),
      totalBytes: resolved.stream.size.totalBytes,
      ext: ext,
    );
  }

  Future<ExtractedTrackInfo> _extractWithYoutubeExplode(
    String url, {
    required AudioQualityPreset quality,
  }) async {
    final video = await _yt.videos.get(url);
    final resolved = await _resolveYouTubeAudioStream(video.id, quality);
    final chosen = resolved.stream;

    final ext = chosen.container.name == 'mp4' ? 'm4a' : 'opus';
    return ExtractedTrackInfo(
      sourceUrl: 'https://www.youtube.com/watch?v=${video.id.value}',
      streamUrl: chosen.url.toString(),
      streamHeaders: resolved.headers,
      title: video.title,
      artist: video.author,
      durationMs: video.duration?.inMilliseconds ?? 0,
      artworkUrl: video.thumbnails.highResUrl,
      platform: 'YouTube',
      qualityKbps: quality.kbps,
      streamExpiresAt:
          DateTime.now().add(const Duration(hours: 4)).millisecondsSinceEpoch,
      extension: ext,
    );
  }

  Map<String, String> _readHeaders(dynamic raw) {
    if (raw is! Map) return const {};
    return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
  }

  String? _pickThumbnail(Map<String, dynamic> map) {
    final direct = map['thumbnail'] as String?;
    if (direct != null && direct.startsWith('http')) return direct;
    final thumbs = map['thumbnails'];
    if (thumbs is List && thumbs.isNotEmpty) {
      for (final item in thumbs.reversed) {
        if (item is Map && item['url'] is String) {
          final u = item['url'] as String;
          if (u.startsWith('http')) return u;
        }
      }
    }
    return null;
  }

  void dispose() {
    _yt.close();
  }
}
