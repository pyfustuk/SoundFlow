import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../models/track.dart';
import '../../services/soundflow_controller.dart';
import '../../theme/app_theme.dart';
import 'artwork_box.dart';
import 'studio_controls.dart';

Future<void> showQueueBottomSheet(
  BuildContext context,
  SoundFlowController controller,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.surfaceColor,
    builder: (sheetCtx) {
      return DraggableScrollableSheet(
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.92,
        expand: false,
        builder: (_, scrollController) {
          return _QueueSheetBody(
            controller: controller,
            scrollController: scrollController,
          );
        },
      );
    },
  );
}

class _QueueSheetBody extends StatelessWidget {
  const _QueueSheetBody({
    required this.controller,
    required this.scrollController,
  });

  final SoundFlowController controller;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: controller.settingsNotifier,
      builder: (context, settings, _) {
        final s = AppStrings(settings.locale);
        final audio = controller.audio;

        return ValueListenableBuilder<List<Track>>(
          valueListenable: audio.queueTracksNotifier,
          builder: (context, queueTracks, _) {
            return ValueListenableBuilder<int>(
              valueListenable: audio.currentIndexNotifier,
              builder: (context, currentIndex, _) {
                return SafeArea(
                  child: Column(
                    children: [
                      const SizedBox(height: 10),
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppTheme.borderColor,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 14, 12, 8),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.queue_music_rounded,
                              color: AppTheme.accentColor,
                              size: 22,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.queueTitle,
                                    style: const TextStyle(
                                      color: AppTheme.textPrimary,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    s.dragToReorderHint,
                                    style: const TextStyle(
                                      color: AppTheme.textSecondary,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (queueTracks.length > 1)
                              TextButton(
                                onPressed: audio.clearUpcomingQueue,
                                child: Text(
                                  s.clearQueue,
                                  style: const TextStyle(
                                    color: AppTheme.accentColor,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      Expanded(
                        child: queueTracks.isEmpty
                            ? Center(
                                child: Text(
                                  s.queueEmpty,
                                  style: const TextStyle(
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              )
                            : ReorderableListView.builder(
                                scrollController: scrollController,
                                padding:
                                    const EdgeInsets.fromLTRB(12, 8, 12, 24),
                                itemCount: queueTracks.length,
                                onReorderItem: (oldIndex, newIndex) {
                                  final adjusted = newIndex > oldIndex
                                      ? newIndex + 1
                                      : newIndex;
                                  audio.reorderQueue(oldIndex, adjusted);
                                },
                                proxyDecorator: (child, index, animation) {
                                  return Material(
                                    color: AppTheme.elevatedColor,
                                    borderRadius: BorderRadius.circular(12),
                                    elevation: 6,
                                    child: child,
                                  );
                                },
                                itemBuilder: (context, index) {
                                  final track = queueTracks[index];
                                  final isCurrent = index == currentIndex;
                                  return ValueListenableBuilder<Set<String>>(
                                    key: ValueKey('q_${track.id}_$index'),
                                    valueListenable:
                                        audio.loopedTrackIdsNotifier,
                                    builder: (_, loopedIds, _) {
                                      final isLooped =
                                          loopedIds.contains(track.id);
                                      return Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 8),
                                        child: Material(
                                          color: isCurrent
                                              ? AppTheme.accentColor
                                                  .withAlpha(24)
                                              : (isLooped
                                                  ? AppTheme.accentColor
                                                      .withAlpha(14)
                                                  : AppTheme.bgColor),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            side: BorderSide(
                                              color: isCurrent || isLooped
                                                  ? AppTheme.accentColor
                                                  : AppTheme.borderColor,
                                            ),
                                          ),
                                          clipBehavior: Clip.antiAlias,
                                          child: ListTile(
                                            contentPadding:
                                                const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 2,
                                            ),
                                            leading: Stack(
                                              alignment: Alignment.center,
                                              children: [
                                                ArtworkBox(
                                                  track: track,
                                                  size: 42,
                                                ),
                                                if (isCurrent)
                                                  ValueListenableBuilder<bool>(
                                                    valueListenable: audio
                                                        .isPlayingNotifier,
                                                    builder: (_, playing, _) =>
                                                        Container(
                                                      width: 42,
                                                      height: 42,
                                                      decoration: BoxDecoration(
                                                        color: Colors.black
                                                            .withAlpha(140),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(8),
                                                      ),
                                                      alignment:
                                                          Alignment.center,
                                                      child:
                                                          StudioEqualizerBars(
                                                        isPlaying: playing,
                                                        size: 14,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            title: Text(
                                              track.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: isCurrent
                                                    ? AppTheme.accentColor
                                                    : AppTheme.textPrimary,
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            subtitle: Text(
                                              isCurrent
                                                  ? '${s.nowPlaying} • ${track.artist}'
                                                  : track.artist,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: AppTheme.textSecondary,
                                                fontSize: 11.5,
                                              ),
                                            ),
                                            trailing: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                IconButton(
                                                  tooltip: isLooped
                                                      ? 'Прибрати з повтору'
                                                      : 'Зациклити цей трек',
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                  icon: Icon(
                                                    isLooped
                                                        ? Icons
                                                            .repeat_one_on_rounded
                                                        : Icons.repeat_rounded,
                                                    size: 18,
                                                    color: isLooped
                                                        ? AppTheme.accentColor
                                                        : AppTheme
                                                            .textSecondary,
                                                  ),
                                                  onPressed: () => audio
                                                      .toggleTrackInLoopSelection(
                                                    track.id,
                                                  ),
                                                ),
                                                IconButton(
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                  icon: const Icon(
                                                    Icons.close_rounded,
                                                    size: 18,
                                                    color:
                                                        AppTheme.textSecondary,
                                                  ),
                                                  onPressed: () => audio
                                                      .removeFromQueue(index),
                                                ),
                                                ReorderableDragStartListener(
                                                  index: index,
                                                  child: const Padding(
                                                    padding: EdgeInsets.all(6),
                                                    child: Icon(
                                                      Icons.drag_handle_rounded,
                                                      color: AppTheme
                                                          .textSecondary,
                                                      size: 20,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            onTap: () =>
                                                audio.jumpToQueueIndex(index),
                                          ),
                                        ),
                                      );
                                    },
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}
