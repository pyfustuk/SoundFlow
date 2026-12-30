import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/listening_event.dart';
import '../models/playlist.dart';
import '../models/track.dart';

class DatabaseService {
  DatabaseService({Database? testDb}) : _db = testDb;

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbDir = await getDatabasesPath();
    final dbPath = p.join(dbDir, 'soundflow.db');
    _db = await openDatabase(
      dbPath,
      version: 2,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE tracks (
            id TEXT PRIMARY KEY,
            source_url TEXT NOT NULL UNIQUE,
            stream_url TEXT,
            stream_headers TEXT,
            stream_expires_at INTEGER,
            title TEXT NOT NULL,
            artist TEXT NOT NULL,
            duration_ms INTEGER NOT NULL DEFAULT 0,
            artwork_url TEXT,
            local_artwork_path TEXT,
            local_audio_path TEXT,
            file_size_bytes INTEGER NOT NULL DEFAULT 0,
            quality_kbps INTEGER NOT NULL DEFAULT 160,
            platform TEXT NOT NULL DEFAULT 'web',
            added_at INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE playlists (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            source_url TEXT,
            artwork_url TEXT,
            created_at INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE playlist_tracks (
            playlist_id TEXT NOT NULL,
            track_id TEXT NOT NULL,
            position INTEGER NOT NULL,
            PRIMARY KEY (playlist_id, track_id),
            FOREIGN KEY (playlist_id) REFERENCES playlists(id) ON DELETE CASCADE,
            FOREIGN KEY (track_id) REFERENCES tracks(id) ON DELETE CASCADE
          )
        ''');
        await _createHistoryTable(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createHistoryTable(db);
        }
      },
    );
    return _db!;
  }

  Future<void> _createHistoryTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS listening_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        track_id TEXT NOT NULL,
        title TEXT NOT NULL,
        artist TEXT NOT NULL,
        platform TEXT NOT NULL,
        played_ms INTEGER NOT NULL DEFAULT 0,
        duration_ms INTEGER NOT NULL DEFAULT 0,
        completed INTEGER NOT NULL DEFAULT 0,
        skipped_early INTEGER NOT NULL DEFAULT 0,
        played_at INTEGER NOT NULL
      )
    ''');
  }

  Future<List<Track>> getAllTracks() async {
    final db = await database;
    final rows = await db.query('tracks', orderBy: 'added_at DESC');
    return rows.map(Track.fromDbMap).toList();
  }

  Future<Track?> findTrackBySourceUrl(String sourceUrl) async {
    final db = await database;
    final rows = await db.query(
      'tracks',
      where: 'source_url = ?',
      whereArgs: [sourceUrl],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Track.fromDbMap(rows.first);
  }

  Future<void> upsertTrack(Track track) async {
    final db = await database;
    final map = track.toDbMap();
    final updatedById = await db.update(
      'tracks',
      map,
      where: 'id = ?',
      whereArgs: [track.id],
    );
    if (updatedById > 0) return;

    final existingByUrl = await findTrackBySourceUrl(track.sourceUrl);
    if (existingByUrl != null) {
      final updateMap = Map<String, Object?>.from(map)..remove('id');
      await db.update(
        'tracks',
        updateMap,
        where: 'id = ?',
        whereArgs: [existingByUrl.id],
      );
      return;
    }

    await db.insert(
      'tracks',
      map,
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  Future<void> deleteTrack(String trackId) async {
    final db = await database;
    await db.delete('tracks', where: 'id = ?', whereArgs: [trackId]);
  }

  Future<List<Playlist>> getAllPlaylists() async {
    final db = await database;
    final playlistRows =
        await db.query('playlists', orderBy: 'created_at DESC');
    final linkRows = await db.query(
      'playlist_tracks',
      orderBy: 'position ASC',
    );
    final mapTrackIds = <String, List<String>>{};
    for (final row in linkRows) {
      final pid = row['playlist_id'] as String;
      final tid = row['track_id'] as String;
      mapTrackIds.putIfAbsent(pid, () => <String>[]).add(tid);
    }

    return playlistRows.map((row) {
      final id = row['id'] as String;
      return Playlist(
        id: id,
        name: (row['name'] as String?) ?? 'Playlist',
        sourceUrl: row['source_url'] as String?,
        artworkUrl: row['artwork_url'] as String?,
        createdAt: (row['created_at'] as int?) ?? 0,
        trackIds: List<String>.unmodifiable(mapTrackIds[id] ?? const []),
      );
    }).toList();
  }

  Future<void> upsertPlaylist(Playlist playlist) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        'playlists',
        playlist.toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.delete(
        'playlist_tracks',
        where: 'playlist_id = ?',
        whereArgs: [playlist.id],
      );
      for (var i = 0; i < playlist.trackIds.length; i++) {
        await txn.insert(
          'playlist_tracks',
          {
            'playlist_id': playlist.id,
            'track_id': playlist.trackIds[i],
            'position': i,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    });
  }

  Future<void> addTrackToPlaylist(String playlistId, String trackId) async {
    final db = await database;
    final maxPosResult = await db.rawQuery(
      'SELECT COALESCE(MAX(position), -1) + 1 AS next_pos FROM playlist_tracks WHERE playlist_id = ?',
      [playlistId],
    );
    final nextPos = (maxPosResult.first['next_pos'] as int?) ?? 0;
    await db.insert(
      'playlist_tracks',
      {
        'playlist_id': playlistId,
        'track_id': trackId,
        'position': nextPos,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<void> reorderPlaylistTracks(
    String playlistId,
    List<String> orderedTrackIds,
  ) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(
        'playlist_tracks',
        where: 'playlist_id = ?',
        whereArgs: [playlistId],
      );
      for (var i = 0; i < orderedTrackIds.length; i++) {
        await txn.insert(
          'playlist_tracks',
          {
            'playlist_id': playlistId,
            'track_id': orderedTrackIds[i],
            'position': i,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
    });
  }

  Future<void> removeTrackFromPlaylist(String playlistId, String trackId) async {
    final db = await database;
    await db.delete(
      'playlist_tracks',
      where: 'playlist_id = ? AND track_id = ?',
      whereArgs: [playlistId, trackId],
    );
  }

  Future<void> deletePlaylist(String playlistId) async {
    final db = await database;
    await db.delete('playlists', where: 'id = ?', whereArgs: [playlistId]);
  }

  Future<void> recordListeningEvent(ListeningEvent event) async {
    final db = await database;
    await db.insert('listening_history', event.toDbMap());
  }

  Future<List<ListeningEvent>> getListeningHistory({int limit = 250}) async {
    final db = await database;
    final rows = await db.query(
      'listening_history',
      orderBy: 'played_at DESC',
      limit: limit,
    );
    return rows.map(ListeningEvent.fromDbMap).toList();
  }

  Future<void> clearAllOfflineCacheReferences() async {
    final db = await database;
    await db.update('tracks', {
      'local_audio_path': null,
      'local_artwork_path': null,
      'file_size_bytes': 0,
    });
  }
}
