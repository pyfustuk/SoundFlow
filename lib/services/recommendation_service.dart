import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../models/track.dart';
import 'analytics_service.dart';
import 'extractor_service.dart';

enum RecommendationReasonType {
  basedOnArtist,
  similarToTrack,
  basedOnVibe,
  freshPick,
}

enum SearchVariationFilter {
  allVariations,
  original,
  remix,
  hardtekk,
  slowed,
  spedUp,
  phonkBass,
}

enum TrackVariationBadge {
  original,
  remix,
  hardtekk,
  slowed,
  spedUp,
  bass,
}

class RecommendedTrack {
  const RecommendedTrack({
    required this.url,
    required this.title,
    required this.artist,
    required this.durationMs,
    required this.artworkUrl,
    required this.reasonType,
    required this.reasonArg,
    this.variation = TrackVariationBadge.original,
  });

  final String url;
  final String title;
  final String artist;
  final int durationMs;
  final String? artworkUrl;
  final RecommendationReasonType reasonType;
  final String reasonArg;
  final TrackVariationBadge variation;
}

class RecommendationService {
  RecommendationService({YoutubeExplode? youtubeExplode})
      : _yt = youtubeExplode ?? YoutubeExplode();

  final YoutubeExplode _yt;

  static TrackVariationBadge detectVariation(String title) {
    final lower = title.toLowerCase();
    if (lower.contains('hardtekk') ||
        lower.contains('tekk') ||
        lower.contains('hardstyle') ||
        lower.contains('uptempo')) {
      return TrackVariationBadge.hardtekk;
    }
    if (lower.contains('slowed') ||
        lower.contains('reverb') ||
        lower.contains('0.8x')) {
      return TrackVariationBadge.slowed;
    }
    if (lower.contains('sped up') ||
        lower.contains('speed up') ||
        lower.contains('nightcore') ||
        lower.contains('1.25x') ||
        lower.contains('1.5x')) {
      return TrackVariationBadge.spedUp;
    }
    if (lower.contains('bass') ||
        lower.contains('phonk') ||
        lower.contains('boosted')) {
      return TrackVariationBadge.bass;
    }
    if (lower.contains('remix') ||
        lower.contains('flip') ||
        lower.contains('bootleg') ||
        lower.contains('edit')) {
      return TrackVariationBadge.remix;
    }
    return TrackVariationBadge.original;
  }

  Future<List<RecommendedTrack>> searchTracksWithVariations({
    required String query,
    required SearchVariationFilter filter,
    bool looksLikeLyrics = false,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    final queries = switch (filter) {
      SearchVariationFilter.allVariations => looksLikeLyrics
          ? [
              '$trimmed lyrics',
              trimmed,
              '$trimmed remix',
            ]
          : [
              '$trimmed official audio',
              '$trimmed remix hardtekk',
              '$trimmed slowed sped up nightcore',
            ],
      SearchVariationFilter.original =>
        looksLikeLyrics ? ['$trimmed lyrics', '$trimmed audio'] : ['$trimmed audio'],
      SearchVariationFilter.remix => ['$trimmed remix'],
      SearchVariationFilter.hardtekk => ['$trimmed hardtekk'],
      SearchVariationFilter.slowed => ['$trimmed slowed reverb'],
      SearchVariationFilter.spedUp => ['$trimmed sped up nightcore'],
      SearchVariationFilter.phonkBass => ['$trimmed phonk bass remix'],
    };

    final seenIds = <String>{};
    final results = <RecommendedTrack>[];

    final lists = await Future.wait(
      queries.map((q) async {
        try {
          return await _yt.search
              .search(q)
              .timeout(const Duration(seconds: 12));
        } catch (_) {
          return <Video>[];
        }
      }),
    );

    for (final list in lists) {
      for (final video in list.take(10)) {
        final vid = video.id.value;
        if (seenIds.contains(vid)) continue;
        final dur = video.duration;
        if (dur != null && (dur.inSeconds < 45 || dur.inMinutes > 15)) {
          continue;
        }
        seenIds.add(vid);
        final variation = detectVariation(video.title);
        results.add(
          RecommendedTrack(
            url: 'https://www.youtube.com/watch?v=$vid',
            title: video.title,
            artist: video.author,
            durationMs: dur?.inMilliseconds ?? 0,
            artworkUrl: video.thumbnails.highResUrl,
            reasonType: RecommendationReasonType.freshPick,
            reasonArg: '',
            variation: variation,
          ),
        );
      }
    }

    if (filter == SearchVariationFilter.allVariations) {
      results.sort((a, b) => a.variation.index.compareTo(b.variation.index));
    }

    return results.take(24).toList();
  }

  Future<List<RecommendedTrack>> generateRecommendations({
    required TasteProfile profile,
    required List<Track> libraryTracks,
    int limit = 16,
  }) async {
    if (libraryTracks.isEmpty) return const [];

    final existingUrls =
        libraryTracks.map((t) => _canonicalKey(t.sourceUrl)).toSet();
    final existingTitles =
        libraryTracks.map((t) => _normalizeTitle(t.title)).toSet();

    final seenIds = <String>{};
    final results = <RecommendedTrack>[];

    void addCandidate({
      required Video video,
      required RecommendationReasonType reasonType,
      required String reasonArg,
    }) {
      if (results.length >= limit) return;
      final vid = video.id.value;
      if (seenIds.contains(vid)) return;

      final dur = video.duration;
      if (dur != null && (dur.inSeconds < 45 || dur.inMinutes > 15)) {
        return;
      }

      final url = 'https://www.youtube.com/watch?v=$vid';
      if (existingUrls.contains(_canonicalKey(url)) ||
          existingTitles.contains(_normalizeTitle(video.title))) {
        return;
      }

      seenIds.add(vid);
      results.add(
        RecommendedTrack(
          url: url,
          title: video.title,
          artist: video.author,
          durationMs: dur?.inMilliseconds ?? 0,
          artworkUrl: video.thumbnails.highResUrl,
          reasonType: reasonType,
          reasonArg: reasonArg,
          variation: detectVariation(video.title),
        ),
      );
    }

    // 1. Related tracks & remixes strictly from user's own library tracks
    final seeds = profile.seedTracks.isNotEmpty
        ? profile.seedTracks.take(3)
        : libraryTracks.take(3);

    for (final seed in seeds) {
      if (results.length >= limit) break;
      if (ExtractorService.isYouTubeUrl(seed.sourceUrl)) {
        final vid = VideoId.parseVideoId(seed.sourceUrl);
        if (vid != null) {
          try {
            final seedVideo = await _yt.videos
                .get(vid)
                .timeout(const Duration(seconds: 8));
            final related = await _yt.videos
                .getRelatedVideos(seedVideo)
                .timeout(const Duration(seconds: 8));
            if (related != null) {
              for (final item in related.take(8)) {
                addCandidate(
                  video: item,
                  reasonType: RecommendationReasonType.similarToTrack,
                  reasonArg: seed.title,
                );
              }
            }
          } catch (_) {}
        }
      }

      // Also search variations of the user's actual song title
      if (results.length < limit) {
        try {
          final found = await _yt.search
              .search('${seed.title} remix')
              .timeout(const Duration(seconds: 8));
          for (final item in found.take(5)) {
            addCandidate(
              video: item,
              reasonType: RecommendationReasonType.similarToTrack,
              reasonArg: seed.title,
            );
          }
        } catch (_) {}
      }
    }

    return results;
  }

  String _canonicalKey(String url) {
    final vid = VideoId.parseVideoId(url);
    if (vid != null) return 'yt:$vid';
    return url.trim().toLowerCase();
  }

  String _normalizeTitle(String title) {
    return title
        .toLowerCase()
        .replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  void dispose() {
    _yt.close();
  }
}
