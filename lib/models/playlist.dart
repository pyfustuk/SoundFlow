class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    required this.createdAt,
    this.sourceUrl,
    this.artworkUrl,
    this.trackIds = const [],
  });

  final String id;
  final String name;
  final String? sourceUrl;
  final String? artworkUrl;
  final List<String> trackIds;
  final int createdAt;

  Playlist copyWith({
    String? id,
    String? name,
    String? sourceUrl,
    String? artworkUrl,
    List<String>? trackIds,
    int? createdAt,
  }) {
    return Playlist(
      id: id ?? this.id,
      name: name ?? this.name,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      trackIds: trackIds ?? this.trackIds,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, Object?> toDbMap() {
    return {
      'id': id,
      'name': name,
      'source_url': sourceUrl,
      'artwork_url': artworkUrl,
      'created_at': createdAt,
    };
  }
}
