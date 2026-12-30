class ListeningEvent {
  const ListeningEvent({
    this.id,
    required this.trackId,
    required this.title,
    required this.artist,
    required this.platform,
    required this.playedMs,
    required this.durationMs,
    required this.completed,
    required this.skippedEarly,
    required this.playedAt,
  });

  final int? id;
  final String trackId;
  final String title;
  final String artist;
  final String platform;
  final int playedMs;
  final int durationMs;
  final bool completed;
  final bool skippedEarly;
  final int playedAt;

  Map<String, Object?> toDbMap() {
    return {
      if (id != null) 'id': id,
      'track_id': trackId,
      'title': title,
      'artist': artist,
      'platform': platform,
      'played_ms': playedMs,
      'duration_ms': durationMs,
      'completed': completed ? 1 : 0,
      'skipped_early': skippedEarly ? 1 : 0,
      'played_at': playedAt,
    };
  }

  factory ListeningEvent.fromDbMap(Map<String, Object?> map) {
    return ListeningEvent(
      id: map['id'] as int?,
      trackId: (map['track_id'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      artist: (map['artist'] as String?) ?? '',
      platform: (map['platform'] as String?) ?? 'web',
      playedMs: (map['played_ms'] as int?) ?? 0,
      durationMs: (map['duration_ms'] as int?) ?? 0,
      completed: ((map['completed'] as int?) ?? 0) == 1,
      skippedEarly: ((map['skipped_early'] as int?) ?? 0) == 1,
      playedAt: (map['played_at'] as int?) ?? 0,
    );
  }
}
