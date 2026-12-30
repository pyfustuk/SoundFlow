import 'dart:convert';

class Track {
  const Track({
    required this.id,
    required this.sourceUrl,
    required this.title,
    required this.artist,
    required this.durationMs,
    required this.platform,
    required this.addedAt,
    this.streamUrl,
    this.streamHeaders = const {},
    this.streamExpiresAt,
    this.artworkUrl,
    this.localArtworkPath,
    this.localAudioPath,
    this.fileSizeBytes = 0,
    this.qualityKbps = 160,
  });

  final String id;
  final String sourceUrl;
  final String? streamUrl;
  final Map<String, String> streamHeaders;
  final int? streamExpiresAt;
  final String title;
  final String artist;
  final int durationMs;
  final String? artworkUrl;
  final String? localArtworkPath;
  final String? localAudioPath;
  final int fileSizeBytes;
  final int qualityKbps;
  final String platform;
  final int addedAt;

  bool get isOffline => localAudioPath != null && localAudioPath!.isNotEmpty;

  bool get isStreamExpired {
    if (streamUrl == null || streamUrl!.isEmpty) return true;
    if (streamExpiresAt == null) return false;
    return DateTime.now().millisecondsSinceEpoch >= streamExpiresAt!;
  }

  Track copyWith({
    String? id,
    String? sourceUrl,
    String? streamUrl,
    bool clearStreamUrl = false,
    Map<String, String>? streamHeaders,
    int? streamExpiresAt,
    String? title,
    String? artist,
    int? durationMs,
    String? artworkUrl,
    String? localArtworkPath,
    bool clearLocalArtworkPath = false,
    String? localAudioPath,
    bool clearLocalAudioPath = false,
    int? fileSizeBytes,
    int? qualityKbps,
    String? platform,
    int? addedAt,
  }) {
    return Track(
      id: id ?? this.id,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      streamUrl: clearStreamUrl ? null : (streamUrl ?? this.streamUrl),
      streamHeaders: streamHeaders ?? this.streamHeaders,
      streamExpiresAt: streamExpiresAt ?? this.streamExpiresAt,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      durationMs: durationMs ?? this.durationMs,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      localArtworkPath: clearLocalArtworkPath
          ? null
          : (localArtworkPath ?? this.localArtworkPath),
      localAudioPath:
          clearLocalAudioPath ? null : (localAudioPath ?? this.localAudioPath),
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      qualityKbps: qualityKbps ?? this.qualityKbps,
      platform: platform ?? this.platform,
      addedAt: addedAt ?? this.addedAt,
    );
  }

  Map<String, Object?> toDbMap() {
    return {
      'id': id,
      'source_url': sourceUrl,
      'stream_url': streamUrl,
      'stream_headers': jsonEncode(streamHeaders),
      'stream_expires_at': streamExpiresAt,
      'title': title,
      'artist': artist,
      'duration_ms': durationMs,
      'artwork_url': artworkUrl,
      'local_artwork_path': localArtworkPath,
      'local_audio_path': localAudioPath,
      'file_size_bytes': fileSizeBytes,
      'quality_kbps': qualityKbps,
      'platform': platform,
      'added_at': addedAt,
    };
  }

  factory Track.fromDbMap(Map<String, Object?> map) {
    Map<String, String> headers = const {};
    final rawHeaders = map['stream_headers'] as String?;
    if (rawHeaders != null && rawHeaders.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawHeaders);
        if (decoded is Map) {
          headers = decoded.map(
            (k, v) => MapEntry(k.toString(), v.toString()),
          );
        }
      } catch (_) {}
    }
    return Track(
      id: map['id'] as String,
      sourceUrl: map['source_url'] as String,
      streamUrl: map['stream_url'] as String?,
      streamHeaders: headers,
      streamExpiresAt: map['stream_expires_at'] as int?,
      title: (map['title'] as String?) ?? 'Untitled',
      artist: (map['artist'] as String?) ?? '',
      durationMs: (map['duration_ms'] as int?) ?? 0,
      artworkUrl: map['artwork_url'] as String?,
      localArtworkPath: map['local_artwork_path'] as String?,
      localAudioPath: map['local_audio_path'] as String?,
      fileSizeBytes: (map['file_size_bytes'] as int?) ?? 0,
      qualityKbps: (map['quality_kbps'] as int?) ?? 160,
      platform: (map['platform'] as String?) ?? 'web',
      addedAt: (map['added_at'] as int?) ?? 0,
    );
  }
}
