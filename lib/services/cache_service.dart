import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/app_settings.dart';
import '../models/track.dart';
import 'extractor_service.dart';
import 'native_bridge_service.dart';

class CacheService {
  CacheService({
    http.Client? httpClient,
    Future<Directory> Function()? rootDirProvider,
    ExtractorService? extractorService,
    NativeBridgeService? nativeBridge,
  })  : _http = httpClient ?? http.Client(),
        _rootDirProvider =
            rootDirProvider ?? getApplicationDocumentsDirectory,
        _extractor = extractorService,
        _native = nativeBridge;

  final http.Client _http;
  final Future<Directory> Function() _rootDirProvider;
  final ExtractorService? _extractor;
  final NativeBridgeService? _native;

  Future<Directory> _cacheRoot() async {
    final doc = await _rootDirProvider();
    final dir = Directory(p.join(doc.path, 'soundflow_cache'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> _audioDir() async {
    final root = await _cacheRoot();
    final dir = Directory(p.join(root.path, 'audio'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> _coversDir() async {
    final root = await _cacheRoot();
    final dir = Directory(p.join(root.path, 'covers'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> getStreamingCacheFile(String trackId, String ext) async {
    final dir = await _audioDir();
    return File(p.join(dir.path, '${trackId}_stream.$ext'));
  }

  Future<Track> downloadTrackOffline(
    Track track, {
    required String streamUrl,
    required Map<String, String> headers,
    String extension = 'm4a',
    void Function(double progress)? onProgress,
  }) async {
    final audioDir = await _audioDir();
    final cleanExt = extension.replaceAll('.', '').isEmpty ? 'm4a' : extension;
    var targetFile = File(p.join(audioDir.path, '${track.id}.$cleanExt'));

    var downloadedOk = false;
    final errors = <String>[];

    try {
      // 1. Native Android HttpURLConnection 512KB Range downloader when a fresh signed streamUrl is ready.
      if (!downloadedOk && _native != null && streamUrl.isNotEmpty) {
        try {
          final bytes = await _native
              .downloadHttpChunkedNative(
                trackId: track.id,
                url: streamUrl,
                outputPath: targetFile.path,
                headers: headers,
              )
              .timeout(const Duration(seconds: 40), onTimeout: () => null);
          if (bytes != null && bytes > 0 && await targetFile.exists()) {
            onProgress?.call(1.0);
            downloadedOk = true;
          }
        } catch (e) {
          errors.add('NativeHTTP: $e');
        }
      }

      // 2. Primary native yt-dlp engine (YouTube with QuickJS signature solver, SoundCloud, TikTok, Instagram).
      if (!downloadedOk && _native != null && !ExtractorService.isDirectAudioUrl(track.sourceUrl)) {
        final nativeRes = await _native
            .downloadAudioNative(
              trackId: track.id,
              url: track.sourceUrl,
              maxBitrateKbps: track.qualityKbps,
            )
            .timeout(
              const Duration(seconds: 120),
              onTimeout: () => (
                filePath: null,
                error: 'yt-dlp timeout (120s)',
              ),
            );
        if (nativeRes.filePath != null) {
          final f = File(nativeRes.filePath!);
          if (await f.exists() && await f.length() > 0) {
            targetFile = f;
            onProgress?.call(1.0);
            downloadedOk = true;
          }
        } else if (nativeRes.error != null) {
          errors.add('yt-dlp: ${nativeRes.error}');
        }
      }

      // 3. Pure Dart YouTube stream fallback when native engine is unavailable.
      if (!downloadedOk &&
          _extractor != null &&
          ExtractorService.isYouTubeUrl(track.sourceUrl)) {
        try {
          final ytStream = await _extractor
              .openYouTubeDownloadStream(
                track.sourceUrl,
                AudioQualityPreset.fromKbps(track.qualityKbps),
              )
              .timeout(const Duration(seconds: 12));
          if (ytStream != null) {
            targetFile =
                File(p.join(audioDir.path, '${track.id}.${ytStream.ext}'));
            await _writeStreamToFile(
              ytStream.stream,
              targetFile,
              totalBytes: ytStream.totalBytes,
              onProgress: onProgress,
            );
            downloadedOk = true;
          }
        } catch (e) {
          errors.add('YouTubeFallback: $e');
        }
      }

      // 4. Direct Dart HTTP fallback (for direct MP3/M4A links and unit tests).
      if (!downloadedOk && streamUrl.isNotEmpty) {
        try {
          await _downloadViaHttp(
            streamUrl: streamUrl,
            headers: headers,
            targetFile: targetFile,
            onProgress: onProgress,
          );
          downloadedOk = true;
        } catch (e) {
          errors.add('HTTP: $e');
        }
      }

      if (!downloadedOk ||
          !await targetFile.exists() ||
          await targetFile.length() <= 0) {
        final details =
            errors.isNotEmpty ? errors.join('\n') : 'Empty output or 403/404';
        throw HttpException(details);
      }
    } catch (e) {
      await _cleanupPartialFiles(targetFile);
      rethrow;
    }

    final actualSize = await targetFile.length();

    var localCoverPath = track.localArtworkPath;
    if (track.artworkUrl != null &&
        track.artworkUrl!.startsWith('http') &&
        (localCoverPath == null || !File(localCoverPath).existsSync())) {
      localCoverPath = await _downloadCover(track.id, track.artworkUrl!);
    }

    return track.copyWith(
      localAudioPath: targetFile.path,
      localArtworkPath: localCoverPath,
      fileSizeBytes: actualSize,
    );
  }

  Future<void> _downloadViaHttp({
    required String streamUrl,
    required Map<String, String> headers,
    required File targetFile,
    void Function(double progress)? onProgress,
  }) async {
    final request = http.Request('GET', Uri.parse(streamUrl));
    if (headers.isNotEmpty) {
      request.headers.addAll(headers);
    }
    request.headers.putIfAbsent(
      'User-Agent',
      () => 'com.google.android.apps.youtube.vr.oculus/1.57.29 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip',
    );

    final response =
        await _http.send(request).timeout(const Duration(seconds: 30));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException(
        'Audio download failed with HTTP ${response.statusCode}',
      );
    }

    await _writeStreamToFile(
      response.stream,
      targetFile,
      totalBytes: response.contentLength ?? 0,
      onProgress: onProgress,
    );
  }

  Future<void> _cleanupPartialFiles(File targetFile) async {
    try {
      final part = File('${targetFile.path}.part');
      if (await part.exists()) await part.delete();
      if (await targetFile.exists()) await targetFile.delete();
    } catch (_) {}
  }

  Future<void> _writeStreamToFile(
    Stream<List<int>> stream,
    File targetFile, {
    required int totalBytes,
    void Function(double progress)? onProgress,
  }) async {
    final partFile = File('${targetFile.path}.part');
    var downloaded = 0;
    final sink = partFile.openWrite();
    try {
      await for (final chunk in stream.timeout(const Duration(seconds: 20))) {
        sink.add(chunk);
        downloaded += chunk.length;
        if (totalBytes > 0 && onProgress != null) {
          onProgress((downloaded / totalBytes).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    if (await targetFile.exists()) {
      await targetFile.delete();
    }
    await partFile.rename(targetFile.path);
  }

  Future<String?> _downloadCover(String trackId, String artworkUrl) async {
    try {
      final coversDir = await _coversDir();
      final res = await _http
          .get(Uri.parse(artworkUrl))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode >= 200 && res.statusCode < 300 && res.bodyBytes.isNotEmpty) {
        final file = File(p.join(coversDir.path, '$trackId.jpg'));
        await file.writeAsBytes(res.bodyBytes, flush: true);
        return file.path;
      }
    } catch (_) {}
    return null;
  }

  Future<void> deleteTrackFiles(Track track) async {
    if (track.localAudioPath != null && track.localAudioPath!.isNotEmpty) {
      final f = File(track.localAudioPath!);
      if (await f.exists()) {
        await f.delete();
      }
    }
    if (track.localArtworkPath != null && track.localArtworkPath!.isNotEmpty) {
      final c = File(track.localArtworkPath!);
      if (await c.exists()) {
        await c.delete();
      }
    }
  }

  Future<int> getCacheSizeBytes() async {
    final root = await _cacheRoot();
    if (!await root.exists()) return 0;
    var total = 0;
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (_) {}
      }
    }
    return total;
  }

  Future<void> clearCache() async {
    final root = await _cacheRoot();
    if (await root.exists()) {
      await root.delete(recursive: true);
      await root.create(recursive: true);
    }
  }

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
    final mb = kb / 1024;
    if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
    final gb = mb / 1024;
    return '${gb.toStringAsFixed(2)} GB';
  }
}
