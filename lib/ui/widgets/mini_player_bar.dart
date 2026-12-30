import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../models/track.dart';
import '../../services/audio_player_handler.dart';
import '../../theme/app_theme.dart';
import 'artwork_box.dart';
import 'studio_controls.dart';

class MiniPlayerBar extends StatelessWidget {
  const MiniPlayerBar({
    super.key,
    required this.audioHandler,
    required this.strings,
    required this.onTap,
    this.onOpenQueue,
  });

  final SoundFlowAudioHandler audioHandler;
  final AppStrings strings;
  final VoidCallback onTap;
  final VoidCallback? onOpenQueue;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Track?>(
      valueListenable: audioHandler.currentTrackNotifier,
      builder: (context, track, _) {
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, anim) => SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.35),
              end: Offset.zero,
            ).animate(anim),
            child: FadeTransition(opacity: anim, child: child),
          ),
          child: track == null
              ? const SizedBox.shrink(key: ValueKey('mini_empty'))
              : GestureDetector(
                  key: const ValueKey('mini_active'),
                  onTap: onTap,
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF1F1C17), AppTheme.surfaceColor],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppTheme.accentColor.withAlpha(55),
                        width: 1,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x7A000000),
                          blurRadius: 16,
                          offset: Offset(0, 6),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 220),
                                  child: ArtworkBox(
                                    key: ValueKey(track.id),
                                    track: track,
                                    size: 44,
                                    borderRadius: 10,
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 200),
                                    layoutBuilder: (cur, prev) => Stack(
                                      alignment: Alignment.centerLeft,
                                      children: [...prev, ?cur],
                                    ),
                                    child: Column(
                                      key: ValueKey('meta_${track.id}'),
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Row(
                                          children: [
                                            ValueListenableBuilder<bool>(
                                              valueListenable: audioHandler
                                                  .isPlayingNotifier,
                                              builder: (_, playing, _) =>
                                                  Padding(
                                                padding: const EdgeInsets.only(
                                                  right: 6,
                                                ),
                                                child: StudioEqualizerBars(
                                                  isPlaying: playing,
                                                  size: 11,
                                                ),
                                              ),
                                            ),
                                            Expanded(
                                              child: Text(
                                                track.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: AppTheme.textPrimary,
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Row(
                                          children: [
                                            if (track.isOffline) ...[
                                              const Icon(
                                                Icons.offline_pin_rounded,
                                                size: 12.5,
                                                color: AppTheme.accentColor,
                                              ),
                                              const SizedBox(width: 4),
                                            ],
                                            Expanded(
                                              child: Text(
                                                track.artist.isEmpty
                                                    ? strings.unknownArtist
                                                    : track.artist,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: AppTheme.textSecondary,
                                                  fontSize: 11.5,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (onOpenQueue != null)
                                  IconButton(
                                    tooltip: strings.queueTitle,
                                    visualDensity: VisualDensity.compact,
                                    onPressed: onOpenQueue,
                                    icon: const Icon(
                                      Icons.queue_music_rounded,
                                      color: AppTheme.textSecondary,
                                      size: 21,
                                    ),
                                  ),
                                ValueListenableBuilder<bool>(
                                  valueListenable:
                                      audioHandler.isBufferingNotifier,
                                  builder: (context, buffering, _) {
                                    if (buffering) {
                                      return const Padding(
                                        padding: EdgeInsets.all(10),
                                        child: SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: AppTheme.accentColor,
                                          ),
                                        ),
                                      );
                                    }
                                    return ValueListenableBuilder<bool>(
                                      valueListenable:
                                          audioHandler.isPlayingNotifier,
                                      builder: (context, isPlaying, _) {
                                        return IconButton(
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () {
                                            if (isPlaying) {
                                              audioHandler.pause();
                                            } else {
                                              audioHandler.play();
                                            }
                                          },
                                          icon: AnimatedSwitcher(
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
                                              color: AppTheme.accentColor,
                                              size: 29,
                                            ),
                                          ),
                                        );
                                      },
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                          ValueListenableBuilder<Duration>(
                            valueListenable: audioHandler.positionNotifier,
                            builder: (context, pos, _) {
                              return ValueListenableBuilder<Duration>(
                                valueListenable: audioHandler.durationNotifier,
                                builder: (context, dur, _) {
                                  final totalMs = dur.inMilliseconds;
                                  final value = totalMs > 0
                                      ? (pos.inMilliseconds / totalMs)
                                          .clamp(0.0, 1.0)
                                      : 0.0;
                                  return LayoutBuilder(
                                    builder: (_, c) => Container(
                                      height: 3,
                                      width: c.maxWidth,
                                      color: AppTheme.elevatedColor,
                                      alignment: Alignment.centerLeft,
                                      child: AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 180),
                                        width: c.maxWidth * value,
                                        height: 3,
                                        decoration: const BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: [
                                              Color(0xFFC98B20),
                                              AppTheme.accentColor,
                                              Color(0xFFF6D48A),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}
