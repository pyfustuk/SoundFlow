import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../models/track.dart';
import 'cache_service.dart';

enum RepeatModeOption { off, all, one, selected }

class SoundFlowAudioHandler extends BaseAudioHandler
    with SeekHandler, QueueHandler {
  SoundFlowAudioHandler({
    CacheService? cacheService,
    required Future<Track> Function(Track track, {bool skipFastInnerTube})
        resolveFreshTrack,
    this.onFallbackDownload,
    this.headlessForTest = false,
  }) : _refreshTrack = resolveFreshTrack {
    if (!headlessForTest) {
      _player = AudioPlayer(
        audioLoadConfiguration: const AudioLoadConfiguration(
          androidLoadControl: AndroidLoadControl(
            minBufferDuration: Duration(seconds: 8),
            maxBufferDuration: Duration(seconds: 45),
            bufferForPlaybackDuration: Duration(milliseconds: 500),
            bufferForPlaybackAfterRebufferDuration: Duration(milliseconds: 1200),
          ),
        ),
      );
      _initAudioListeners();
    }
  }

  final Future<Track> Function(Track track, {bool skipFastInnerTube})
      _refreshTrack;
  final Future<Track?> Function(Track track)? onFallbackDownload;
  final bool headlessForTest;
  AudioPlayer? _player;

  void Function(
    Track track,
    int playedMs,
    bool completed,
    bool skippedEarly,
  )? onListeningSessionEnded;

  final ValueNotifier<Track?> currentTrackNotifier = ValueNotifier(null);
  final ValueNotifier<List<Track>> queueTracksNotifier = ValueNotifier(const []);
  final ValueNotifier<int> currentIndexNotifier = ValueNotifier(-1);
  final ValueNotifier<bool> isPlayingNotifier = ValueNotifier(false);
  final ValueNotifier<bool> isBufferingNotifier = ValueNotifier(false);
  final ValueNotifier<Duration> positionNotifier = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> bufferedPositionNotifier =
      ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> durationNotifier = ValueNotifier(Duration.zero);
  final ValueNotifier<bool> shuffleEnabledNotifier = ValueNotifier(false);
  final ValueNotifier<RepeatModeOption> repeatModeNotifier =
      ValueNotifier(RepeatModeOption.off);
  final ValueNotifier<Set<String>> loopedTrackIdsNotifier =
      ValueNotifier(const {});
  final ValueNotifier<double> speedNotifier = ValueNotifier(1.0);
  final ValueNotifier<String?> playbackErrorNotifier = ValueNotifier(null);

  List<Track> _queueTracks = [];
  int _currentIndex = -1;
  bool _resumeAfterFocusLoss = false;
  DateTime? _sessionStartedAt;
  final Random _random = Random();

  StreamSubscription<PlaybackEvent>? _eventSub;
  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;
  StreamSubscription<void>? _noisySub;

  Future<void> configureAudioSession() async {
    if (headlessForTest) return;
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());

      _noisySub?.cancel();
      _noisySub = session.becomingNoisyEventStream.listen((_) {
        pause();
      });

      _interruptionSub?.cancel();
      _interruptionSub = session.interruptionEventStream.listen((event) {
        final player = _player;
        if (player == null) return;
        if (event.begin) {
          switch (event.type) {
            case AudioInterruptionType.duck:
              player.setVolume(0.35);
              break;
            case AudioInterruptionType.pause:
            case AudioInterruptionType.unknown:
              if (player.playing) {
                _resumeAfterFocusLoss =
                    event.type == AudioInterruptionType.pause;
                pause();
              }
              break;
          }
        } else {
          switch (event.type) {
            case AudioInterruptionType.duck:
              player.setVolume(1.0);
              break;
            case AudioInterruptionType.pause:
              if (_resumeAfterFocusLoss) {
                _resumeAfterFocusLoss = false;
                play();
              }
              break;
            case AudioInterruptionType.unknown:
              _resumeAfterFocusLoss = false;
              break;
          }
        }
      });
    } catch (_) {}
  }

  void _initAudioListeners() {
    final player = _player;
    if (player == null) return;

    _eventSub = player.playbackEventStream.listen(
      _broadcastState,
      onError: (Object error, StackTrace st) {
        playbackErrorNotifier.value = error.toString();
        isBufferingNotifier.value = false;
      },
    );

    _playerStateSub = player.playerStateStream.listen((state) {
      isPlayingNotifier.value = state.playing;
      isBufferingNotifier.value =
          state.processingState == ProcessingState.loading ||
              state.processingState == ProcessingState.buffering;

      if (state.processingState == ProcessingState.completed) {
        _handleTrackCompleted();
      }
    });

    _positionSub = player.positionStream.listen((pos) {
      positionNotifier.value = pos;
      bufferedPositionNotifier.value = player.bufferedPosition;
    });

    _durationSub = player.durationStream.listen((dur) {
      if (dur != null) {
        durationNotifier.value = dur;
        final current = mediaItem.value;
        if (current != null && current.duration != dur) {
          mediaItem.add(current.copyWith(duration: dur));
        }
      }
    });
  }

  void _broadcastState(PlaybackEvent event) {
    final player = _player;
    if (player == null) return;
    final playing = player.playing;
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.stop,
          MediaControl.skipToNext,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 3],
        processingState: const {
          ProcessingState.idle: AudioProcessingState.idle,
          ProcessingState.loading: AudioProcessingState.loading,
          ProcessingState.buffering: AudioProcessingState.buffering,
          ProcessingState.ready: AudioProcessingState.ready,
          ProcessingState.completed: AudioProcessingState.completed,
        }[player.processingState]!,
        playing: playing,
        updatePosition: player.position,
        bufferedPosition: player.bufferedPosition,
        speed: player.speed,
        queueIndex: _currentIndex >= 0 ? _currentIndex : null,
      ),
    );
  }

  MediaItem _toMediaItem(Track track) {
    Uri? artUri;
    if (track.localArtworkPath != null &&
        track.localArtworkPath!.isNotEmpty &&
        File(track.localArtworkPath!).existsSync()) {
      artUri = Uri.file(track.localArtworkPath!);
    } else if (track.artworkUrl != null &&
        track.artworkUrl!.startsWith('http')) {
      artUri = Uri.tryParse(track.artworkUrl!);
    }

    return MediaItem(
      id: track.id,
      title: track.title,
      artist: track.artist,
      duration: track.durationMs > 0
          ? Duration(milliseconds: track.durationMs)
          : null,
      artUri: artUri,
      album: track.platform,
    );
  }

  void _syncQueueState() {
    queueTracksNotifier.value = List<Track>.unmodifiable(_queueTracks);
    currentIndexNotifier.value = _currentIndex;
    queue.add(_queueTracks.map(_toMediaItem).toList());
  }

  void _flushListeningSession({required bool completed}) {
    final prev = currentTrackNotifier.value;
    if (prev == null) return;
    final posMs = positionNotifier.value.inMilliseconds;
    final wallMs = _sessionStartedAt != null
        ? DateTime.now().difference(_sessionStartedAt!).inMilliseconds
        : posMs;
    final playedMs = max(posMs, min(wallMs, prev.durationMs > 0 ? prev.durationMs : wallMs));
    _sessionStartedAt = null;
    if (playedMs < 2000 && !completed) return;

    final skippedEarly = !completed &&
        playedMs < 15000 &&
        prev.durationMs > 30000;
    onListeningSessionEnded?.call(prev, playedMs, completed, skippedEarly);
  }

  Future<void> setQueueAndPlay(List<Track> tracks, int index) async {
    if (tracks.isEmpty || index < 0 || index >= tracks.length) return;
    _flushListeningSession(completed: false);
    _queueTracks = List<Track>.from(tracks);
    _currentIndex = index;
    _syncQueueState();
    await _loadAndPlayIndex(index);
  }

  Future<void> playNext(Track track) async {
    if (_queueTracks.isEmpty || _currentIndex < 0) {
      await setQueueAndPlay([track], 0);
      return;
    }
    final insertAt = (_currentIndex + 1).clamp(0, _queueTracks.length);
    _queueTracks.insert(insertAt, track);
    _syncQueueState();
  }

  Future<void> addToQueue(Track track) async {
    if (_queueTracks.isEmpty || _currentIndex < 0) {
      await setQueueAndPlay([track], 0);
      return;
    }
    _queueTracks.add(track);
    _syncQueueState();
  }

  Future<void> addAllToQueue(List<Track> tracks) async {
    if (tracks.isEmpty) return;
    if (_queueTracks.isEmpty || _currentIndex < 0) {
      await setQueueAndPlay(tracks, 0);
      return;
    }
    _queueTracks.addAll(tracks);
    _syncQueueState();
  }

  Future<void> jumpToQueueIndex(int index) async {
    if (index < 0 || index >= _queueTracks.length) return;
    _flushListeningSession(completed: false);
    await _loadAndPlayIndex(index);
  }

  void reorderQueue(int oldIndex, int newIndex) {
    if (oldIndex < 0 ||
        oldIndex >= _queueTracks.length ||
        newIndex < 0 ||
        newIndex > _queueTracks.length) {
      return;
    }
    if (newIndex > oldIndex) newIndex--;
    if (oldIndex == newIndex) return;

    final item = _queueTracks.removeAt(oldIndex);
    _queueTracks.insert(newIndex, item);

    if (_currentIndex == oldIndex) {
      _currentIndex = newIndex;
    } else if (oldIndex < _currentIndex && newIndex >= _currentIndex) {
      _currentIndex--;
    } else if (oldIndex > _currentIndex && newIndex <= _currentIndex) {
      _currentIndex++;
    }
    _syncQueueState();
  }

  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _queueTracks.length) return;
    final removingCurrent = index == _currentIndex;
    _queueTracks.removeAt(index);

    if (_queueTracks.isEmpty) {
      _currentIndex = -1;
      currentTrackNotifier.value = null;
      _syncQueueState();
      await stop();
      return;
    }

    if (index < _currentIndex) {
      _currentIndex--;
      _syncQueueState();
    } else if (removingCurrent) {
      final nextIdx = _currentIndex.clamp(0, _queueTracks.length - 1);
      _currentIndex = nextIdx;
      _syncQueueState();
      await _loadAndPlayIndex(nextIdx);
    } else {
      _syncQueueState();
    }
  }

  void clearUpcomingQueue() {
    if (_queueTracks.isEmpty || _currentIndex < 0) return;
    final current = _queueTracks[_currentIndex];
    _queueTracks = [current];
    _currentIndex = 0;
    _syncQueueState();
  }

  void updateTrackInQueue(Track updated) {
    var changed = false;
    for (var i = 0; i < _queueTracks.length; i++) {
      if (_queueTracks[i].id == updated.id) {
        _queueTracks[i] = updated;
        changed = true;
      }
    }
    if (changed) {
      _syncQueueState();
    }
    if (currentTrackNotifier.value?.id == updated.id) {
      currentTrackNotifier.value = updated;
      mediaItem.add(_toMediaItem(updated));
    }
  }

  Future<void> _loadAndPlayIndex(int index) async {
    if (index < 0 || index >= _queueTracks.length) return;
    _currentIndex = index;
    currentIndexNotifier.value = index;
    _sessionStartedAt = DateTime.now();
    playbackErrorNotifier.value = null;
    isBufferingNotifier.value = true;

    var track = _queueTracks[index];
    currentTrackNotifier.value = track;
    positionNotifier.value = Duration.zero;
    durationNotifier.value = Duration(milliseconds: track.durationMs);
    mediaItem.add(_toMediaItem(track));

    if (!headlessForTest) {
      try {
        final session = await AudioSession.instance;
        await session.setActive(true);
      } catch (_) {}
    }

    try {
      final player = _player;
      if (player == null) {
        isBufferingNotifier.value = false;
        isPlayingNotifier.value = true;
        return;
      }

      final localPath = track.localAudioPath;
      if (localPath != null &&
          localPath.isNotEmpty &&
          File(localPath).existsSync()) {
        // Offline track ALWAYS plays directly from local file with zero network access.
        await player.setAudioSource(
          AudioSource.file(localPath, tag: _toMediaItem(track)),
        );
        await player.play();
      } else {
        if (track.isStreamExpired) {
          track = await _refreshTrack(track);
          _queueTracks[index] = track;
          currentTrackNotifier.value = track;
        }
        final url = track.streamUrl;
        if (url == null || url.isEmpty) {
          throw Exception('Missing audio stream URL');
        }
        try {
          // ExoPlayer native URI source uses Range requests (prevents YouTube full-GET 403/throttling).
          await player.setAudioSource(
            AudioSource.uri(
              Uri.parse(url),
              headers: track.streamHeaders.isEmpty ? null : track.streamHeaders,
              tag: _toMediaItem(track),
            ),
          );
          await player.play();
        } catch (_) {
          // Refresh stream URL once bypassing InnerTube (go straight to yt-dlp); if ExoPlayer still rejects, cache offline & play.
          try {
            track = await _refreshTrack(track, skipFastInnerTube: true);
            _queueTracks[index] = track;
            currentTrackNotifier.value = track;
            final refreshedUrl = track.streamUrl;
            if (refreshedUrl == null || refreshedUrl.isEmpty) {
              throw Exception('Empty refreshed stream URL');
            }
            await player.setAudioSource(
              AudioSource.uri(
                Uri.parse(refreshedUrl),
                headers:
                    track.streamHeaders.isEmpty ? null : track.streamHeaders,
                tag: _toMediaItem(track),
              ),
            );
            await player.play();
          } catch (_) {
            if (onFallbackDownload == null) rethrow;
            final downloaded = await onFallbackDownload!(track);
            if (downloaded == null ||
                downloaded.localAudioPath == null ||
                !File(downloaded.localAudioPath!).existsSync()) {
              rethrow;
            }
            _queueTracks[index] = downloaded;
            currentTrackNotifier.value = downloaded;
            mediaItem.add(_toMediaItem(downloaded));
            await player.setAudioSource(
              AudioSource.file(
                downloaded.localAudioPath!,
                tag: _toMediaItem(downloaded),
              ),
            );
            await player.play();
          }
        }
      }
    } catch (e) {
      isBufferingNotifier.value = false;
      playbackErrorNotifier.value = e.toString();
    }
  }

  Future<void> _handleTrackCompleted() async {
    if (_queueTracks.isEmpty) return;
    _flushListeningSession(completed: true);
    final repeat = repeatModeNotifier.value;
    if (repeat == RepeatModeOption.one) {
      _sessionStartedAt = DateTime.now();
      await _player?.seek(Duration.zero);
      await _player?.play();
      return;
    }

    if (repeat == RepeatModeOption.selected) {
      final selectedIndices = _selectedLoopIndices();
      if (selectedIndices.isNotEmpty) {
        if (selectedIndices.length == 1 && selectedIndices.first == _currentIndex) {
          _sessionStartedAt = DateTime.now();
          await _player?.seek(Duration.zero);
          await _player?.play();
          return;
        }
        final next = _nextSelectedIndex(selectedIndices, forward: true);
        await _loadAndPlayIndex(next);
        return;
      }
    }

    if (shuffleEnabledNotifier.value && _queueTracks.length > 1) {
      var next = _currentIndex;
      while (next == _currentIndex) {
        next = _random.nextInt(_queueTracks.length);
      }
      await _loadAndPlayIndex(next);
      return;
    }

    if (_currentIndex + 1 < _queueTracks.length) {
      await _loadAndPlayIndex(_currentIndex + 1);
    } else if (repeat == RepeatModeOption.all) {
      await _loadAndPlayIndex(0);
    } else {
      await _player?.pause();
      await _player?.seek(Duration.zero);
    }
  }

  List<int> _selectedLoopIndices() {
    final ids = loopedTrackIdsNotifier.value;
    if (ids.isEmpty) return const [];
    final out = <int>[];
    for (var i = 0; i < _queueTracks.length; i++) {
      if (ids.contains(_queueTracks[i].id)) out.add(i);
    }
    return out;
  }

  int _nextSelectedIndex(List<int> indices, {required bool forward}) {
    if (indices.isEmpty) return _currentIndex;
    if (indices.length == 1) return indices.first;
    if (shuffleEnabledNotifier.value) {
      final filtered = indices.where((i) => i != _currentIndex).toList();
      if (filtered.isNotEmpty) {
        return filtered[_random.nextInt(filtered.length)];
      }
    }
    final pos = indices.indexOf(_currentIndex);
    if (pos < 0) return indices.first;
    final nextPos = forward
        ? (pos + 1) % indices.length
        : (pos - 1 + indices.length) % indices.length;
    return indices[nextPos];
  }

  void setRepeatModeOption(RepeatModeOption mode) {
    repeatModeNotifier.value = mode;
  }

  void toggleTrackInLoopSelection(String trackId) {
    final next = Set<String>.from(loopedTrackIdsNotifier.value);
    if (next.contains(trackId)) {
      next.remove(trackId);
    } else {
      next.add(trackId);
    }
    loopedTrackIdsNotifier.value = Set<String>.unmodifiable(next);
    if (next.isNotEmpty) {
      repeatModeNotifier.value = RepeatModeOption.selected;
    } else if (repeatModeNotifier.value == RepeatModeOption.selected) {
      repeatModeNotifier.value = RepeatModeOption.off;
    }
  }

  void setLoopedTracks(Iterable<String> trackIds, {bool activate = true}) {
    final next = Set<String>.unmodifiable(trackIds.toSet());
    loopedTrackIdsNotifier.value = next;
    if (activate) {
      repeatModeNotifier.value =
          next.isNotEmpty ? RepeatModeOption.selected : RepeatModeOption.off;
    }
  }

  void clearLoopedTracks() {
    loopedTrackIdsNotifier.value = const {};
    if (repeatModeNotifier.value == RepeatModeOption.selected) {
      repeatModeNotifier.value = RepeatModeOption.off;
    }
  }

  Future<void> playLoopedTracks(List<Track> tracks, Iterable<String> selectedIds) async {
    final ids = selectedIds.toSet();
    if (tracks.isEmpty || ids.isEmpty) return;
    setLoopedTracks(ids, activate: true);
    final startIdx = tracks.indexWhere((t) => ids.contains(t.id));
    await setQueueAndPlay(tracks, startIdx >= 0 ? startIdx : 0);
  }

  void toggleShuffle() {
    shuffleEnabledNotifier.value = !shuffleEnabledNotifier.value;
  }

  Future<void> setPlaybackSpeed(double speed) async {
    final clamped = speed.clamp(0.5, 2.0);
    speedNotifier.value = clamped;
    await _player?.setSpeed(clamped);
  }

  void cycleRepeatMode() {
    switch (repeatModeNotifier.value) {
      case RepeatModeOption.off:
        repeatModeNotifier.value = RepeatModeOption.all;
        break;
      case RepeatModeOption.all:
        repeatModeNotifier.value = RepeatModeOption.one;
        break;
      case RepeatModeOption.one:
        if (loopedTrackIdsNotifier.value.isNotEmpty) {
          repeatModeNotifier.value = RepeatModeOption.selected;
        } else {
          repeatModeNotifier.value = RepeatModeOption.off;
        }
        break;
      case RepeatModeOption.selected:
        repeatModeNotifier.value = RepeatModeOption.off;
        break;
    }
  }

  @override
  Future<void> play() async {
    if (!headlessForTest) {
      try {
        final session = await AudioSession.instance;
        await session.setActive(true);
      } catch (_) {}
    }
    isPlayingNotifier.value = true;
    await _player?.play();
  }

  @override
  Future<void> pause() async {
    isPlayingNotifier.value = false;
    await _player?.pause();
  }

  @override
  Future<void> stop() async {
    isPlayingNotifier.value = false;
    await _player?.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) async {
    positionNotifier.value = position;
    await _player?.seek(position);
  }

  @override
  Future<void> skipToNext() async {
    if (_queueTracks.isEmpty) return;
    _flushListeningSession(completed: false);
    if (repeatModeNotifier.value == RepeatModeOption.selected) {
      final sel = _selectedLoopIndices();
      if (sel.isNotEmpty) {
        await _loadAndPlayIndex(_nextSelectedIndex(sel, forward: true));
        return;
      }
    }
    if (shuffleEnabledNotifier.value && _queueTracks.length > 1) {
      var next = _currentIndex;
      while (next == _currentIndex) {
        next = _random.nextInt(_queueTracks.length);
      }
      await _loadAndPlayIndex(next);
      return;
    }
    final nextIndex = (_currentIndex + 1) % _queueTracks.length;
    await _loadAndPlayIndex(nextIndex);
  }

  @override
  Future<void> skipToPrevious() async {
    if (_queueTracks.isEmpty) return;
    if ((_player?.position.inSeconds ?? positionNotifier.value.inSeconds) > 3) {
      await seek(Duration.zero);
      return;
    }
    _flushListeningSession(completed: false);
    if (repeatModeNotifier.value == RepeatModeOption.selected) {
      final sel = _selectedLoopIndices();
      if (sel.isNotEmpty) {
        await _loadAndPlayIndex(_nextSelectedIndex(sel, forward: false));
        return;
      }
    }
    final prevIndex =
        (_currentIndex - 1 + _queueTracks.length) % _queueTracks.length;
    await _loadAndPlayIndex(prevIndex);
  }

  Future<void> disposeHandler() async {
    await _eventSub?.cancel();
    await _playerStateSub?.cancel();
    await _positionSub?.cancel();
    await _durationSub?.cancel();
    await _interruptionSub?.cancel();
    await _noisySub?.cancel();
    await _player?.dispose();
  }
}
