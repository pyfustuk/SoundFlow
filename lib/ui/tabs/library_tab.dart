import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../models/playlist.dart';
import '../../models/track.dart';
import '../../services/extractor_service.dart';
import '../../services/soundflow_controller.dart';
import '../../theme/app_theme.dart';
import '../widgets/artwork_box.dart';

class LibraryTab extends StatefulWidget {
  const LibraryTab({
    super.key,
    required this.controller,
  });

  final SoundFlowController controller;

  @override
  State<LibraryTab> createState() => _LibraryTabState();
}

class _LibraryTabState extends State<LibraryTab> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatDuration(int ms) {
    if (ms <= 0) return '--:--';
    final totalSeconds = ms ~/ 1000;
    final mins = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  Future<void> _showAddLinkDialog(AppStrings s) async {
    final textController = TextEditingController();
    String? errorText;
    var submitting = false;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> submit() async {
              final extracted =
                  ExtractorService.extractUrlFromText(textController.text);
              if (extracted == null) {
                setDialogState(() => errorText = s.invalidUrlError);
                return;
              }
              setDialogState(() {
                submitting = true;
                errorText = null;
              });
              try {
                await widget.controller.addTrackFromUrl(extracted);
                if (dialogContext.mounted) Navigator.of(dialogContext).pop();
              } catch (e) {
                if (dialogContext.mounted) {
                  setDialogState(() {
                    submitting = false;
                    errorText = e.toString().replaceFirst('Exception: ', '');
                  });
                }
              }
            }

            return AlertDialog(
              title: Row(
                children: [
                  const Icon(
                    Icons.link_rounded,
                    color: AppTheme.accentColor,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.addTrackDialogTitle,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: textController,
                    autofocus: true,
                    enabled: !submitting,
                    decoration: InputDecoration(
                      hintText: s.linkInputHint,
                      errorText: errorText,
                      suffixIcon: IconButton(
                        tooltip: s.paste,
                        onPressed: submitting
                            ? null
                            : () async {
                                final data =
                                    await Clipboard.getData('text/plain');
                                final text = data?.text?.trim() ?? '';
                                if (text.isNotEmpty) {
                                  textController.text = text;
                                  setDialogState(() => errorText = null);
                                }
                              },
                        icon: const Icon(
                          Icons.content_paste_rounded,
                          size: 19,
                          color: AppTheme.accentColor,
                        ),
                      ),
                    ),
                    onSubmitted: (_) => submitting ? null : submit(),
                  ),
                  if (submitting) ...[
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: AppTheme.accentColor,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            s.extractingTrack,
                            style: const TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: submitting
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: Text(
                    s.cancel,
                    style: const TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
                FilledButton(
                  onPressed: submitting ? null : submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.accentColor,
                    foregroundColor: AppTheme.bgColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: Text(
                    s.add,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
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
                              if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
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
    return ValueListenableBuilder(
      valueListenable: widget.controller.settingsNotifier,
      builder: (context, settings, _) {
        final s = AppStrings(settings.locale);

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: SizedBox(
                      height: 46,
                      child: FilledButton.icon(
                        onPressed: () => _showAddLinkDialog(s),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.accentColor,
                          foregroundColor: AppTheme.bgColor,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.add_link_rounded, size: 20),
                        label: Text(
                          s.addLinkButton,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 4,
                    child: SizedBox(
                      height: 46,
                      child: OutlinedButton.icon(
                        onPressed: widget.controller.importLocalMediaFiles,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.accentColor,
                          side: const BorderSide(
                            color: AppTheme.accentColor,
                            width: 1.2,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.folder_open_rounded, size: 19),
                        label: Text(
                          s.addFromDeviceButton,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: widget.controller.isExtractingNotifier,
                    builder: (context, extracting, _) {
                      if (!extracting) return const SizedBox.shrink();
                      return const Padding(
                        padding: EdgeInsets.only(left: 12),
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.3,
                            color: AppTheme.accentColor,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                decoration: InputDecoration(
                  hintText: s.searchTracksHint,
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: AppTheme.textSecondary,
                    size: 20,
                  ),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(
                            Icons.close_rounded,
                            color: AppTheme.textSecondary,
                            size: 18,
                          ),
                        ),
                ),
              ),
            ),
            Expanded(
              child: ValueListenableBuilder<List<Track>>(
                valueListenable: widget.controller.tracksNotifier,
                builder: (context, tracks, _) {
                  if (tracks.isEmpty) {
                    return _EmptyLibraryState(strings: s);
                  }

                  final filtered = _query.isEmpty
                      ? tracks
                      : tracks.where((t) {
                          return t.title.toLowerCase().contains(_query) ||
                              t.artist.toLowerCase().contains(_query) ||
                              t.platform.toLowerCase().contains(_query);
                        }).toList();

                  if (filtered.isEmpty) {
                    return Center(
                      child: Text(
                        s.noSearchResults,
                        style: const TextStyle(color: AppTheme.textSecondary),
                      ),
                    );
                  }

                  return ValueListenableBuilder<Track?>(
                    valueListenable: widget.controller.audio.currentTrackNotifier,
                    builder: (context, currentTrack, _) {
                      return ValueListenableBuilder<Map<String, double>>(
                        valueListenable:
                            widget.controller.downloadProgressNotifier,
                        builder: (context, progressMap, _) {
                          return ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final track = filtered[index];
                              final isActive = currentTrack?.id == track.id;
                              final dlProgress = progressMap[track.id];

                              return InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () {
                                  widget.controller.audio
                                      .setQueueAndPlay(filtered, index);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.surfaceColor,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: isActive
                                          ? AppTheme.accentColor
                                          : AppTheme.borderColor,
                                      width: isActive ? 1.2 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      ArtworkBox(
                                        track: track,
                                        size: 52,
                                        borderRadius: 10,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              track.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: isActive
                                                    ? AppTheme.accentColor
                                                    : AppTheme.textPrimary,
                                                fontSize: 14.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    track.artist.isEmpty
                                                        ? s.unknownArtist
                                                        : track.artist,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: AppTheme
                                                          .textSecondary,
                                                      fontSize: 12.5,
                                                    ),
                                                  ),
                                                ),
                                                if (track.isOffline) ...[
                                                  const SizedBox(width: 8),
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: AppTheme
                                                          .accentColor
                                                          .withAlpha(26),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        5,
                                                      ),
                                                      border: Border.all(
                                                        color: AppTheme
                                                            .accentColor
                                                            .withAlpha(110),
                                                        width: 0.7,
                                                      ),
                                                    ),
                                                    child: Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        const Icon(
                                                          Icons
                                                              .offline_pin_rounded,
                                                          size: 11,
                                                          color: AppTheme
                                                              .accentColor,
                                                        ),
                                                        const SizedBox(width: 3),
                                                        Text(
                                                          s.offlineBadge,
                                                          style:
                                                              const TextStyle(
                                                            color: AppTheme
                                                                .accentColor,
                                                            fontSize: 10.5,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            if (dlProgress != null) ...[
                                              const SizedBox(height: 6),
                                              ValueListenableBuilder<
                                                  Map<String, String>>(
                                                valueListenable: widget
                                                    .controller
                                                    .downloadStagesNotifier,
                                                builder:
                                                    (context, stageMap, _) {
                                                  final stage =
                                                      stageMap[track.id];
                                                  final pct = (dlProgress * 100)
                                                      .round()
                                                      .clamp(0, 100);
                                                  final label = stage ==
                                                              'extracting' ||
                                                          pct == 0
                                                      ? s.stageExtracting
                                                      : (stage == 'done'
                                                          ? s.stageDone
                                                          : s.stageDownloading(
                                                              pct));
                                                  return Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                            bottom: 4),
                                                    child: Text(
                                                      label,
                                                      style: const TextStyle(
                                                        color: AppTheme
                                                            .accentColor,
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  );
                                                },
                                              ),
                                              LinearProgressIndicator(
                                                value: dlProgress > 0.0
                                                    ? dlProgress
                                                    : null,
                                                minHeight: 2.5,
                                                backgroundColor:
                                                    AppTheme.elevatedColor,
                                                valueColor:
                                                    const AlwaysStoppedAnimation(
                                                  AppTheme.accentColor,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        _formatDuration(track.durationMs),
                                        style: const TextStyle(
                                          color: AppTheme.textSecondary,
                                          fontSize: 12,
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                      PopupMenuButton<String>(
                                        icon: const Icon(
                                          Icons.more_vert_rounded,
                                          color: AppTheme.textSecondary,
                                          size: 20,
                                        ),
                                        color: AppTheme.elevatedColor,
                                        onSelected: (action) {
                                          switch (action) {
                                            case 'play_next':
                                              widget.controller.audio
                                                  .playNext(track);
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(
                                                SnackBar(
                                                  content: Text(s.addedToQueue),
                                                ),
                                              );
                                              break;
                                            case 'add_queue':
                                              widget.controller.audio
                                                  .addToQueue(track);
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(
                                                SnackBar(
                                                  content: Text(s.addedToQueue),
                                                ),
                                              );
                                              break;
                                            case 'offline':
                                              if (track.isOffline) {
                                                widget.controller
                                                    .removeOfflineCopy(track);
                                              } else {
                                                widget.controller
                                                    .downloadTrackOffline(
                                                        track);
                                              }
                                              break;
                                            case 'playlist':
                                              _showAddToPlaylistSheet(track, s);
                                              break;
                                            case 'delete':
                                              widget.controller
                                                  .deleteTrack(track);
                                              break;
                                          }
                                        },
                                        itemBuilder: (context) => [
                                          PopupMenuItem(
                                            value: 'play_next',
                                            child: Row(
                                              children: [
                                                const Icon(
                                                  Icons.queue_play_next_rounded,
                                                  color: AppTheme.accentColor,
                                                  size: 19,
                                                ),
                                                const SizedBox(width: 10),
                                                Text(s.playNextAction),
                                              ],
                                            ),
                                          ),
                                          PopupMenuItem(
                                            value: 'add_queue',
                                            child: Row(
                                              children: [
                                                const Icon(
                                                  Icons.add_to_queue_rounded,
                                                  color: AppTheme.textPrimary,
                                                  size: 19,
                                                ),
                                                const SizedBox(width: 10),
                                                Text(s.addToQueueAction),
                                              ],
                                            ),
                                          ),
                                          PopupMenuItem(
                                            value: 'offline',
                                            child: Row(
                                              children: [
                                                Icon(
                                                  track.isOffline
                                                      ? Icons
                                                          .delete_sweep_outlined
                                                      : Icons
                                                          .download_for_offline_outlined,
                                                  color: AppTheme.accentColor,
                                                  size: 19,
                                                ),
                                                const SizedBox(width: 10),
                                                Text(
                                                  track.isOffline
                                                      ? s.removeOfflineCopy
                                                      : s.saveOffline,
                                                ),
                                              ],
                                            ),
                                          ),
                                          PopupMenuItem(
                                            value: 'playlist',
                                            child: Row(
                                              children: [
                                                const Icon(
                                                  Icons.playlist_add_rounded,
                                                  color: AppTheme.textPrimary,
                                                  size: 19,
                                                ),
                                                const SizedBox(width: 10),
                                                Text(s.addToPlaylistAction),
                                              ],
                                            ),
                                          ),
                                          PopupMenuItem(
                                            value: 'delete',
                                            child: Row(
                                              children: [
                                                const Icon(
                                                  Icons.delete_outline_rounded,
                                                  color: AppTheme.dangerColor,
                                                  size: 19,
                                                ),
                                                const SizedBox(width: 10),
                                                Text(
                                                  s.removeTrackAction,
                                                  style: const TextStyle(
                                                    color: AppTheme.dangerColor,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _EmptyLibraryState extends StatelessWidget {
  const _EmptyLibraryState({required this.strings});

  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppTheme.surfaceColor,
                shape: BoxShape.circle,
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: const Icon(
                Icons.library_music_outlined,
                color: AppTheme.accentColor,
                size: 34,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              strings.tracksEmptyTitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              strings.tracksEmptySubtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 13.5,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
