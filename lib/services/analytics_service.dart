import 'dart:math';

import '../models/listening_event.dart';
import '../models/track.dart';

class ArtistAffinity {
  const ArtistAffinity({
    required this.artist,
    required this.score,
    required this.plays,
  });

  final String artist;
  final double score;
  final int plays;
}

class TasteProfile {
  const TasteProfile({
    this.topArtists = const [],
    this.topKeywords = const [],
    this.seedTracks = const [],
    this.recentTrackIds = const [],
    this.totalPlays = 0,
    this.totalMinutesListened = 0,
    this.completionRatePercent = 0,
  });

  final List<ArtistAffinity> topArtists;
  final List<String> topKeywords;
  final List<Track> seedTracks;
  final List<String> recentTrackIds;
  final int totalPlays;
  final int totalMinutesListened;
  final int completionRatePercent;

  String? get topArtist =>
      topArtists.isNotEmpty ? topArtists.first.artist : null;
}

class AnalyticsService {
  static const Set<String> _stopWords = {
    'the',
    'and',
    'for',
    'with',
    'feat',
    'ft',
    'official',
    'audio',
    'video',
    'music',
    'lyric',
    'lyrics',
    'hd',
    'hq',
    '4k',
    'prod',
    'clip',
    'full',
    'version',
    'edit',
    'youtube',
    'local',
    'track',
    'file',
    'unknown',
    'artist',
    'музика',
    'музыка',
    'трек',
    'аудіо',
    'аудио',
    'видео',
    'відео',
    'невідомий',
    'виконавець',
    'неизвестный',
    'исполнитель',
    'локальний',
    'локальный',
    'файл',
  };

  TasteProfile buildTasteProfile({
    required List<ListeningEvent> history,
    required List<Track> libraryTracks,
  }) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final trackById = {for (final t in libraryTracks) t.id: t};

    final artistScores = <String, double>{};
    final artistCounts = <String, int>{};
    final artistDisplayNames = <String, String>{};
    final keywordScores = <String, double>{};
    final trackScores = <String, double>{};
    final recentIds = <String>[];

    var totalPlayedMs = 0;
    var completedCount = 0;

    // 1. Score real listening behavior with recency decay
    for (final event in history) {
      totalPlayedMs += event.playedMs;
      if (event.completed) completedCount++;

      if (event.trackId.isNotEmpty &&
          !recentIds.contains(event.trackId) &&
          trackById.containsKey(event.trackId)) {
        recentIds.add(event.trackId);
      }

      final ageDays =
          max(0.0, (nowMs - event.playedAt) / (1000.0 * 60 * 60 * 24));
      final recencyWeight = 1.0 / (1.0 + ageDays * 0.15);

      var engagement = 1.0;
      if (event.completed) {
        engagement = 3.2;
      } else if (event.playedMs >= 45000) {
        engagement = 2.0;
      } else if (event.skippedEarly) {
        engagement = -0.8;
      }

      final delta = engagement * recencyWeight;
      trackScores[event.trackId] = (trackScores[event.trackId] ?? 0.0) + delta;

      final cleanArtist = event.artist.trim();
      if (_isMeaningfulArtist(cleanArtist)) {
        final key = cleanArtist.toLowerCase();
        artistDisplayNames.putIfAbsent(key, () => cleanArtist);
        artistScores[key] = (artistScores[key] ?? 0.0) + delta;
        if (!event.skippedEarly) {
          artistCounts[key] = (artistCounts[key] ?? 0) + 1;
        }
      }

      if (delta > 0) {
        for (final token in _tokenize('${event.title} $cleanArtist')) {
          keywordScores[token] = (keywordScores[token] ?? 0.0) + delta;
        }
      }
    }

    // 2. Blend library taste signals gently so even newly added tracks inform recommendations
    for (final track in libraryTracks) {
      final cleanArtist = track.artist.trim();
      if (_isMeaningfulArtist(cleanArtist)) {
        final key = cleanArtist.toLowerCase();
        artistDisplayNames.putIfAbsent(key, () => cleanArtist);
        artistScores[key] = (artistScores[key] ?? 0.0) + 0.6;
        artistCounts.putIfAbsent(key, () => 1);
      }
      for (final token in _tokenize('${track.title} $cleanArtist')) {
        keywordScores[token] = (keywordScores[token] ?? 0.0) + 0.35;
      }
      if (recentIds.length < 6 && !recentIds.contains(track.id)) {
        recentIds.add(track.id);
      }
    }

    final sortedArtists = artistScores.entries
        .where((e) => e.value > 0)
        .map(
          (e) => ArtistAffinity(
            artist: artistDisplayNames[e.key] ?? e.key,
            score: e.value,
            plays: artistCounts[e.key] ?? 1,
          ),
        )
        .toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    final sortedKeywords = keywordScores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final rankedTracks = libraryTracks.toList()
      ..sort((a, b) {
        final sb = trackScores[b.id] ?? 0.0;
        final sa = trackScores[a.id] ?? 0.0;
        if (sb != sa) return sb.compareTo(sa);
        return b.addedAt.compareTo(a.addedAt);
      });

    final completionRate = history.isEmpty
        ? 0
        : ((completedCount / history.length) * 100).round().clamp(0, 100);

    return TasteProfile(
      topArtists: sortedArtists.take(5).toList(),
      topKeywords: sortedKeywords.take(6).map((e) => e.key).toList(),
      seedTracks: rankedTracks.take(4).toList(),
      recentTrackIds: recentIds.take(8).toList(),
      totalPlays: history.length,
      totalMinutesListened: (totalPlayedMs / 60000).round(),
      completionRatePercent: completionRate,
    );
  }

  bool _isMeaningfulArtist(String artist) {
    if (artist.length < 2) return false;
    final lower = artist.toLowerCase();
    return !_stopWords.contains(lower);
  }

  Iterable<String> _tokenize(String text) {
    final normalized = text.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}\s]+', unicode: true), ' ');
    return normalized
        .split(RegExp(r'\s+'))
        .where((w) => w.length >= 3 && !_stopWords.contains(w));
  }
}
