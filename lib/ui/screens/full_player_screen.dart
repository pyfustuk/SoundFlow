import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../models/playlist.dart';
import '../../models/track.dart';
import '../../services/audio_player_handler.dart';
import '../../services/cache_service.dart';
import '../../services/soundflow_controller.dart';
import '../../theme/app_theme.dart';
import '../widgets/artwork_box.dart';
import '../widgets/queue_sheet.dart';
import '../widgets/studio_controls.dart';

class FullPlayerScreen extends StatefulWidget {
  const FullPlayerScreen({
    super.key,
    required this.controller,
  });

  final SoundFlowController controller;

  @override
  State<FullPlayerScreen> createState() => _FullPlayerScreenState();
}

class _FullPlayerScreenState extends State<FullPlayerScreen> {
  String _formatDuration(Duration d) {
    final totalSeconds = d.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final mins = (totalSeconds % 3600) ~/ 60;
    final secs = totalSeconds % 60;
    if (hours > 0) {
      return '$hours:${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    }
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  Future<Playlist?> _promptCreatePlaylist(AppStrings s) async {
    final nameCtrl = TextEditingController();
    Playlist? created;
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          title: Row(
            children: [
              const Icon(
                Icons.playlist_add_rounded,
                color: AppTheme.accentColor,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  s.createPlaylistTitle,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          content: TextField(
            controller: nameCtrl,
            autofocus: true,
            decoration: InputDecoration(hintText: s.playlistNameHint),
            onSubmitted: (_) async {
              final name = nameCtrl.text.trim();
              if (name.isNotEmpty) {
                created = await widget.controller.createPlaylist(name);
                if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
              }
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: Text(
                s.cancel,
                style: const TextStyle(color: AppTheme.textSecondary),
              ),
            ),
            FilledButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                created = await widget.controller.createPlaylist(name);
                if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.accentColor,
                foregroundColor: AppTheme.bgColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                s.create,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        );
      },
    );
    return created;
  }

  Future<void> _showAddToPlaylistSheet(Track track, AppStrings s) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) {
        return ValueListenableBuilder<List<Playlist>>(
          valueListenable: widget.controller.playlistsNotifier,
          builder: (context, playlists, _) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.addToPlaylistAction,
                            style: const TextStyle(
                              color: AppTheme.textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            final created = await _promptCreatePlaylist(s);
                            if (created != null) {
                              await widget.controller
                                  .addTrackToPlaylist(created.id, track.id);
                              if (sheetCtx.mounted) {
                                Navigator.of(sheetCtx).pop();
                              }
                            }
                          },
                          icon: const Icon(
                            Icons.add_rounded,
                            color: AppTheme.accentColor,
                            size: 18,
                          ),
                          label: Text(
                            s.newPlaylistButton,
                            style: const TextStyle(
                              color: AppTheme.accentColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (playlists.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          s.playlistsEmptyTitle,
                          style: const TextStyle(color: AppTheme.textSecondary),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: playlists.length,
                          itemBuilder: (_, idx) {
                            final pl = playlists[idx];
                            final alreadyIn = pl.trackIds.contains(track.id);
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: AppTheme.elevatedColor,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  alreadyIn
                                      ? Icons.playlist_add_check_rounded
                                      : Icons.queue_music_rounded,
                                  color: AppTheme.accentColor,
                                ),
                              ),
                              title: Text(
                                pl.name,
                                style: const TextStyle(
                                  color: AppTheme.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                s.tracksCountLabel(pl.trackIds.length),
                                style: const TextStyle(
                                  color: AppTheme.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                              onTap: () async {
                                await widget.controller
                                    .addTrackToPlaylist(pl.id, track.id);
                                if (sheetCtx.mounted) {
                                  Navigator.of(sheetCtx).pop();
                                }
                              },
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final audio = widget.controller.audio;

    return ValueListenableBuilder(
      valueListenable: widget.controller.settingsNotifier,
      builder: (context, settings, _) {
        final s = AppStrings(settings.locale);

        return Scaffold(
          backgroundColor: AppTheme.bgColor,
          appBar: AppBar(
            backgroundColor: AppTheme.bgColor,
            leading: IconButton(
              icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
              onPressed: () => Navigator.of(context).pop(),
            ),
            centerTitle: true,
            title: Text(
              s.nowPlaying.toUpperCase(),
              style: const TextStyle(
                fontSize: 12,
                letterSpacing: 1.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.textSecondary,
              ),
            ),
            actions: [
              ValueListenableBuilder<Track?>(
                valueListenable: audio.currentTrackNotifier,
                builder: (context, activeTrack, _) {
                  if (activeTrack == null) return const SizedBox.shrink();
                  return IconButton(
                    tooltip: s.addToPlaylistAction,
                    icon: const Icon(
                      Icons.playlist_add_rounded,
                      color: AppTheme.accentColor,
                    ),
                    onPressed: () => _showAddToPlaylistSheet(activeTrack, s),
                  );
                },
              ),
              IconButton(
                tooltip: s.queueTitle,
                icon: const Icon(
                  Icons.queue_music_rounded,
                  color: AppTheme.accentColor,
                ),
                onPressed: () => showQueueBottomSheet(context, widget.controller),
              ),
            ],
          ),
          body: ValueListenableBuilder<Track?>(
            valueListenable: audio.currentTrackNotifier,
            builder: (context, track, _) {
              if (track == null) {
                return Center(
                  child: Text(
                    s.tracksEmptyTitle,
                    style: const TextStyle(color: AppTheme.textSecondary),
                  ),
                );
              }

              return Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFF1A1815),
                      AppTheme.bgColor,
                      AppTheme.bgColor,
                    ],
                  ),
                ),
                child: SafeArea(
                  child: LayoutBuilder(
                    builder: (context, viewport) {
                      final maxArtByWidth = viewport.maxWidth * 0.78;
                      final maxArtByHeight = viewport.maxHeight * 0.42;
                      final artSize = (maxArtByWidth < maxArtByHeight
                              ? maxArtByWidth
                              : maxArtByHeight)
                          .clamp(140.0, 310.0);

                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: (viewport.maxHeight - 28).clamp(0, 2000),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const SizedBox(height: 8),
                              Center(
                                child: ValueListenableBuilder<bool>(
                                  valueListenable: audio.isPlayingNotifier,
                                  builder: (_, isPlaying, _) {
                                    return AnimatedScale(
                                      scale: isPlaying ? 1.0 : 0.93,
                                      duration:
                                          const Duration(milliseconds: 320),
                                      curve: Curves.easeOutCubic,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(24),
                                          boxShadow: [
                                            BoxShadow(
                                              color: AppTheme.accentColor
                                                  .withAlpha(
                                                    isPlaying ? 32 : 10,
                                                  ),
                                              blurRadius: isPlaying ? 40 : 18,
                                              spreadRadius: isPlaying ? 2 : 0,
                                            ),
                                            const BoxShadow(
                                              color: Color(0x99000000),
                                              blurRadius: 34,
                                              offset: Offset(0, 18),
                                            ),
                                          ],
                                        ),
                                        child: AnimatedSwitcher(
                                          duration: const Duration(
                                            milliseconds: 280,
                                          ),
                                          child: ArtworkBox(
                                            key: ValueKey(track.id),
                                            track: track,
                                            size: artSize,
                                            borderRadius: 24,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            const SizedBox(height: 16),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  track.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppTheme.textPrimary,
                                    fontSize: 21,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  track.artist.isEmpty
                                      ? s.unknownArtist
                                      : track.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppTheme.textSecondary,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          _OfflineToggleButton(
                            track: track,
                            controller: widget.controller,
                            strings: s,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceColor,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: track.isOffline
                                    ? AppTheme.accentColor.withAlpha(110)
                                    : AppTheme.borderColor,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  track.isOffline
                                      ? Icons.offline_pin_rounded
                                      : Icons.wifi_tethering_rounded,
                                  size: 14,
                                  color: track.isOffline
                                      ? AppTheme.accentColor
                                      : AppTheme.textSecondary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  track.isOffline
                                      ? '${s.playingOffline} • ${CacheService.formatBytes(track.fileSizeBytes)}'
                                      : '${s.playingStream} • ${track.qualityKbps} kbps',
                                  style: TextStyle(
                                    color: track.isOffline
                                        ? AppTheme.accentColor
                                        : AppTheme.textSecondary,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceColor,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppTheme.borderColor),
                            ),
                            child: Text(
                              track.platform,
                              style: const TextStyle(
                                color: AppTheme.textSecondary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      ValueListenableBuilder<Duration>(
                        valueListenable: audio.positionNotifier,
                        builder: (context, pos, _) {
                          return ValueListenableBuilder<Duration>(
                            valueListenable: audio.durationNotifier,
                            builder: (context, dur, _) {
                              return ValueListenableBuilder<Duration>(
                                valueListenable: audio.bufferedPositionNotifier,
                                builder: (context, buffered, _) {
                                  return Column(
                                    children: [
                                      StudioSeekBar(
                                        position: pos,
                                        duration: dur,
                                        bufferedPosition: buffered,
                                        formatTime: _formatDuration,
                                        onSeek: (d) => audio.seek(d),
                                      ),
                                      const SizedBox(height: 2),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 2,
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              _formatDuration(pos),
                                              style: const TextStyle(
                                                color: AppTheme.textSecondary,
                                                fontSize: 12,
                                                fontFeatures: [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                            Text(
                                              _formatDuration(dur),
                                              style: const TextStyle(
                                                color: AppTheme.textSecondary,
                                                fontSize: 12,
                                                fontFeatures: [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              );
                            },
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          ValueListenableBuilder<bool>(
                            valueListenable: audio.shuffleEnabledNotifier,
                            builder: (context, shuffle, _) {
                              return IconButton(
                                tooltip: s.shuffle,
                                onPressed: audio.toggleShuffle,
                                icon: Icon(
                                  Icons.shuffle_rounded,
                                  color: shuffle
                                      ? AppTheme.accentColor
                                      : AppTheme.textSecondary,
                                  size: 24,
                                ),
                              );
                            },
                          ),
                          IconButton(
                            onPressed: audio.skipToPrevious,
                            icon: const Icon(
                              Icons.skip_previous_rounded,
                              color: AppTheme.textPrimary,
                              size: 38,
                            ),
                          ),
                          ValueListenableBuilder<bool>(
                            valueListenable: audio.isBufferingNotifier,
                            builder: (context, buffering, _) {
                              if (buffering) {
                                return Container(
                                  width: 68,
                                  height: 68,
                                  decoration: const BoxDecoration(
                                    color: AppTheme.accentColor,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Center(
                                    child: SizedBox(
                                      width: 26,
                                      height: 26,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.6,
                                        color: AppTheme.bgColor,
                                      ),
                                    ),
                                  ),
                                );
                              }
                              return ValueListenableBuilder<bool>(
                                valueListenable: audio.isPlayingNotifier,
                                builder: (context, isPlaying, _) {
                                  return GestureDetector(
                                    onTap: () => isPlaying
                                        ? audio.pause()
                                        : audio.play(),
                                    child: Container(
                                      width: 68,
                                      height: 68,
                                      decoration: const BoxDecoration(
                                        color: AppTheme.textPrimary,
                                        shape: BoxShape.circle,
                                        boxShadow: [
                                          BoxShadow(
                                            color: Color(0x66000000),
                                            blurRadius: 16,
                                            offset: Offset(0, 6),
                                          ),
                                        ],
                                      ),
                                      child: AnimatedSwitcher(
                                        duration: const Duration(
                                          milliseconds: 180,
                                        ),
                                        transitionBuilder: (c, a) =>
                                            ScaleTransition(
                                          scale: a,
                                          child: c,
                                        ),
                                        child: Icon(
                                          isPlaying
                                              ? Icons.pause_rounded
                                              : Icons.play_arrow_rounded,
                                          key: ValueKey(isPlaying),
                                          color: AppTheme.bgColor,
                                          size: 38,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                          IconButton(
                            onPressed: audio.skipToNext,
                            icon: const Icon(
                              Icons.skip_next_rounded,
                              color: AppTheme.textPrimary,
                              size: 38,
                            ),
                          ),
                          ValueListenableBuilder<RepeatModeOption>(
                            valueListenable: audio.repeatModeNotifier,
                            builder: (context, mode, _) {
                              return ValueListenableBuilder<Set<String>>(
                                valueListenable: audio.loopedTrackIdsNotifier,
                                builder: (_, loopedIds, _) {
                                  final icon = switch (mode) {
                                    RepeatModeOption.one =>
                                      Icons.repeat_one_rounded,
                                    RepeatModeOption.selected =>
                                      Icons.playlist_play_rounded,
                                    _ => Icons.repeat_rounded,
                                  };
                                  final active = mode != RepeatModeOption.off;
                                  final tip = switch (mode) {
                                    RepeatModeOption.off => 'Повтор вимкнено',
                                    RepeatModeOption.all =>
                                      'Повтор усього списку',
                                    RepeatModeOption.one => 'Повтор 1 треку',
                                    RepeatModeOption.selected =>
                                      'Повтор обраних (${loopedIds.length})',
                                  };
                                  return IconButton(
                                    tooltip: tip,
                                    onPressed: audio.cycleRepeatMode,
                                    icon: Icon(
                                      icon,
                                      color: active
                                          ? AppTheme.accentColor
                                          : AppTheme.textSecondary,
                                      size: 25,
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      ValueListenableBuilder<double>(
                        valueListenable: audio.speedNotifier,
                        builder: (context, speed, _) {
                          const speeds = [0.8, 1.0, 1.2, 1.35];
                          return Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '${s.playbackSpeedLabel}: ',
                                style: const TextStyle(
                                  color: AppTheme.textSecondary,
                                  fontSize: 11.5,
                                ),
                              ),
                              const SizedBox(width: 6),
                              ...speeds.map((sp) {
                                final selected = (speed - sp).abs() < 0.03;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () => audio.setPlaybackSpeed(sp),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? AppTheme.accentColor
                                            : AppTheme.surfaceColor,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: selected
                                              ? AppTheme.accentColor
                                              : AppTheme.borderColor,
                                        ),
                                      ),
                                      child: Text(
                                        '${sp}x',
                                        style: TextStyle(
                                          color: selected
                                              ? AppTheme.bgColor
                                              : AppTheme.textSecondary,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ],
                          );
                        },
                      ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          );
          },
          ),
        );
      },
    );
  }
}

class _OfflineToggleButton extends StatelessWidget {
  const _OfflineToggleButton({
    required this.track,
    required this.controller,
    required this.strings,
  });

  final Track track;
  final SoundFlowController controller;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, double>>(
      valueListenable: controller.downloadProgressNotifier,
      builder: (context, progressMap, _) {
        final progress = progressMap[track.id];
        if (progress != null) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.surfaceColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.accentColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    value: progress > 0.05 ? progress : null,
                    strokeWidth: 2,
                    color: AppTheme.accentColor,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${(progress * 100).round()}%',
                  style: const TextStyle(
                    color: AppTheme.accentColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          );
        }

        if (track.isOffline) {
          return OutlinedButton.icon(
            onPressed: () => controller.removeOfflineCopy(track),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.accentColor,
              side: BorderSide(color: AppTheme.accentColor.withAlpha(130)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            icon: const Icon(Icons.offline_pin_rounded, size: 18),
            label: Text(
              strings.savedOffline,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          );
        }

        return FilledButton.icon(
          onPressed: () => controller.downloadTrackOffline(track),
          style: FilledButton.styleFrom(
            backgroundColor: AppTheme.surfaceColor,
            foregroundColor: AppTheme.accentColor,
            side: const BorderSide(color: AppTheme.accentColor, width: 1.2),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          icon: const Icon(Icons.download_for_offline_outlined, size: 18),
          label: Text(
            strings.saveOffline,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        );
      },
    );
  }
}
