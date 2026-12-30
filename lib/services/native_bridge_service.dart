import 'dart:async';

import 'package:flutter/services.dart';

class PickedLocalMedia {
  const PickedLocalMedia({
    required this.id,
    required this.path,
    required this.title,
    required this.artist,
    required this.durationMs,
    required this.fileSizeBytes,
    this.artworkPath,
    this.ext = 'm4a',
  });

  final String id;
  final String path;
  final String title;
  final String artist;
  final int durationMs;
  final int fileSizeBytes;
  final String? artworkPath;
  final String ext;
}

class VoiceEvent {
  const VoiceEvent({
    required this.type,
    this.text = '',
    this.level = 0.0,
    this.message = '',
  });

  final String type;
  final String text;
  final double level;
  final String message;
}

class NativeBridgeService {
  static const MethodChannel _channel =
      MethodChannel('com.soundflow.soundflow/native');
  static const EventChannel _shareEventChannel =
      EventChannel('com.soundflow.soundflow/share_events');
  static const EventChannel _downloadProgressChannel =
      EventChannel('com.soundflow.soundflow/download_progress');
  static const EventChannel _voiceEventChannel =
      EventChannel('com.soundflow.soundflow/voice_events');
  static const EventChannel _overlayEventChannel =
      EventChannel('com.soundflow.soundflow/overlay_events');

  Stream<String> get overlayActionStream {
    return _overlayEventChannel
        .receiveBroadcastStream()
        .where((e) => e is String)
        .map((e) => e as String);
  }

  Future<bool> openUrl(String url) async {
    try {
      return await _channel.invokeMethod<bool>('openUrl', {'url': url}) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<({bool permission, bool running})> getOverlayStatus() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('getOverlayStatus');
      return (
        permission: (res?['permission'] as bool?) ?? false,
        running: (res?['running'] as bool?) ?? false,
      );
    } catch (_) {
      return (permission: false, running: false);
    }
  }

  Future<bool> requestOverlayPermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestOverlayPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> startFloatingOverlay({
    required String title,
    required String artist,
    required bool isPlaying,
    required int progress,
    String style = 'card',
    double opacity = 0.96,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('startFloatingOverlay', {
            'title': title,
            'artist': artist,
            'isPlaying': isPlaying,
            'progress': progress,
            'style': style,
            'opacity': opacity,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<void> stopFloatingOverlay() async {
    try {
      await _channel.invokeMethod<bool>('stopFloatingOverlay');
    } catch (_) {}
  }

  Future<void> updateFloatingOverlay({
    required String title,
    required String artist,
    required bool isPlaying,
    required int progress,
    String? style,
    String? loopBadge,
  }) async {
    try {
      await _channel.invokeMethod<bool>('updateFloatingOverlay', {
        'title': title,
        'artist': artist,
        'isPlaying': isPlaying,
        'progress': progress,
        'style': ?style,
        'loopBadge': ?loopBadge,
      });
    } catch (_) {}
  }

  Stream<VoiceEvent> get voiceEventStream {
    return _voiceEventChannel
        .receiveBroadcastStream()
        .where((e) => e is Map)
        .map((e) {
      final map = Map<Object?, Object?>.from(e as Map);
      return VoiceEvent(
        type: (map['type'] as String?) ?? '',
        text: (map['text'] as String?) ?? '',
        level: (map['level'] as num?)?.toDouble() ?? 0.0,
        message: (map['message'] as String?) ?? '',
      );
    });
  }

  Future<bool> startVoiceRecognition({required String localeTag}) async {
    try {
      final res = await _channel.invokeMethod<bool>('startVoiceRecognition', {
        'locale': localeTag,
      });
      return res ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> stopVoiceRecognition() async {
    try {
      await _channel.invokeMethod<bool>('stopVoiceRecognition');
    } catch (_) {}
  }

  Stream<String> get sharedTextStream {
    return _shareEventChannel
        .receiveBroadcastStream()
        .where((event) => event is String && event.trim().isNotEmpty)
        .map((event) => (event as String).trim());
  }

  Stream<({String trackId, String stage, double progress})>
      get downloadProgressStream {
    return _downloadProgressChannel
        .receiveBroadcastStream()
        .where((e) => e is Map)
        .map((e) {
      final map = Map<Object?, Object?>.from(e as Map);
      return (
        trackId: (map['trackId'] as String?) ?? '',
        stage: (map['stage'] as String?) ?? 'downloading',
        progress: (map['progress'] as num?)?.toDouble() ?? 0.0,
      );
    });
  }

  Future<String?> getInitialSharedText() async {
    try {
      final result = await _channel.invokeMethod<String>('getInitialSharedText');
      if (result == null || result.trim().isEmpty) return null;
      return result.trim();
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<List<PickedLocalMedia>> pickLocalMediaFiles() async {
    try {
      final raw = await _channel.invokeListMethod<dynamic>('pickMediaFiles');
      if (raw == null) return const [];
      return raw.whereType<Map>().map((m) {
        final map = Map<String, dynamic>.from(m);
        return PickedLocalMedia(
          id: (map['id'] as String?) ?? '',
          path: (map['path'] as String?) ?? '',
          title: (map['title'] as String?) ?? 'Local Track',
          artist: (map['artist'] as String?) ?? '',
          durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
          fileSizeBytes: (map['fileSizeBytes'] as num?)?.toInt() ?? 0,
          artworkPath: map['artworkPath'] as String?,
          ext: (map['ext'] as String?) ?? 'm4a',
        );
      }).where((e) => e.path.isNotEmpty).toList();
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  Future<int?> downloadHttpChunkedNative({
    required String trackId,
    required String url,
    required String outputPath,
    Map<String, String> headers = const {},
  }) async {
    try {
      return await _channel.invokeMethod<int>('downloadHttpChunkedNative', {
        'trackId': trackId,
        'url': url,
        'outputPath': outputPath,
        'headers': headers,
      });
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<Map<String, dynamic>> getExtractorStatus() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'getExtractorStatus',
      );
      return res ?? const {'ready': false, 'engine': 'fallback'};
    } on MissingPluginException {
      return const {'ready': false, 'engine': 'youtube_explode_dart'};
    } on PlatformException catch (e) {
      return {
        'ready': false,
        'engine': 'fallback',
        'error': e.message,
      };
    }
  }

  Future<String?> extractTrackJson({
    required String url,
    required int maxBitrateKbps,
  }) async {
    try {
      return await _channel.invokeMethod<String>('extractTrackJson', {
        'url': url,
        'maxBitrateKbps': maxBitrateKbps,
      });
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<String?> extractPlaylistJson({
    required String url,
    int limit = 60,
  }) async {
    try {
      return await _channel.invokeMethod<String>('extractPlaylistJson', {
        'url': url,
        'limit': limit,
      });
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<({bool success, String status})> updateYoutubeDl() async {
    try {
      final res =
          await _channel.invokeMapMethod<String, dynamic>('updateYoutubeDl');
      return (
        success: (res?['success'] as bool?) ?? false,
        status: (res?['status'] as String?) ?? 'unknown',
      );
    } on MissingPluginException {
      return (success: false, status: 'unavailable');
    } on PlatformException catch (e) {
      return (success: false, status: e.message ?? 'error');
    }
  }

  Future<({String? filePath, String? error})> downloadAudioNative({
    required String trackId,
    required String url,
    required int maxBitrateKbps,
  }) async {
    try {
      final res = await _channel.invokeMethod<String>('downloadAudioNative', {
        'trackId': trackId,
        'url': url,
        'maxBitrateKbps': maxBitrateKbps,
      });
      if (res != null && res.isNotEmpty) {
        return (filePath: res, error: null);
      }
      return (filePath: null, error: 'Empty path returned by native engine');
    } on MissingPluginException {
      return (filePath: null, error: 'Native engine channel unavailable');
    } on PlatformException catch (e) {
      return (filePath: null, error: e.message ?? e.code);
    }
  }
}
