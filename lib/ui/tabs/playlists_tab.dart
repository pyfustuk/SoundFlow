import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../models/playlist.dart';
import '../../models/track.dart';
import '../../services/audio_player_handler.dart';
import '../../services/extractor_service.dart';
import '../../services/soundflow_controller.dart';
import '../../theme/app_theme.dart';
import '../widgets/artwork_box.dart';
import '../widgets/studio_controls.dart';

class PlaylistsTab extends StatefulWidget {
  const PlaylistsTab({
    super.key,
    required this.controller,
  });

  final SoundFlowController controller;

  @override
  State<PlaylistsTab> createState() => _PlaylistsTabState();
}

class _PlaylistsTabState extends State<PlaylistsTab> {
  Future<void> _showCreatePlaylistDialog(AppStrings s) async {
    final nameCtrl = TextEditingController();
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
              Text(
                s.createPlaylistTitle,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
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
                await widget.controller.createPlaylist(name);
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
                await widget.controller.createPlaylist(name);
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
  }

  Future<void> _showImportPlaylistDialog(AppStrings s) async {
    final urlCtrl = TextEditingController();
    String? errorText;
    var importing = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> submit() async {
              final extracted =
                  ExtractorService.extractUrlFromText(urlCtrl.text);
              if (extracted == null) {
                setDialogState(() => errorText = s.invalidUrlError);
                return;
              }
              setDialogState(() {
                importing = true;
                errorText = null;
              });
              try {
                await widget.controller.importPlaylistFromUrl(extracted);
                if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
              } catch (e) {
                if (dialogCtx.mounted) {
                  setDialogState(() {
                    importing = false;
                    errorText = e.toString().replaceFirst('Exception: ', '');
                  });
                }
              }
            }

            return AlertDialog(
              title: Row(
                children: [
                  const Icon(
                    Icons.cloud_download_outlined,
                    color: AppTheme.accentColor,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.importPlaylistTitle,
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
                children: [
                  TextField(
                    controller: urlCtrl,
                    autofocus: true,
                    enabled: !importing,
                    decoration: InputDecoration(
                      hintText: s.playlistUrlHint,
                      errorText: errorText,
                      suffixIcon: IconButton(
                        tooltip: s.paste,
                        onPressed: importing
                            ? null
                            : () async {
                                final data =
                                    await Clipboard.getData('text/plain');
                                final text = data?.text?.trim() ?? '';
                                if (text.isNotEmpty) {
                                  urlCtrl.text = text;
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
                    onSubmitted: (_) => importing ? null : submit(),
                  ),
                  if (importing) ...[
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
                            s.importingPlaylist,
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
                  onPressed: importing
                      ? null
                      : () => Navigator.of(dialogCtx).pop(),
                  child: Text(
                    s.cancel,
                    style: const TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
                FilledButton(
                  onPressed: importing ? null : submit,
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

  void _openPlaylistDetail(Playlist playlist) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _PlaylistDetailScreen(
          controller: widget.controller,
          playlistId: playlist.id,
        ),
      ),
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
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: FilledButton.icon(
                        onPressed: () => _showCreatePlaylistDialog(s),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.accentColor,
                          foregroundColor: AppTheme.bgColor,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.add_rounded, size: 20),
                        label: Text(
                          s.newPlaylistButton,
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
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: OutlinedButton.icon(
                        onPressed: () => _showImportPlaylistDialog(s),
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
                        icon: const Icon(
                          Icons.playlist_play_rounded,
                          size: 20,
                        ),
                        label: Text(
                          s.importYoutubePlaylistButton,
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
                ],
              ),
            ),
            Expanded(
              child: ValueListenableBuilder<List<Playlist>>(
                valueListenable: widget.controller.playlistsNotifier,
                builder: (context, playlists, _) {
                  if (playlists.isEmpty) {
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
                                Icons.queue_music_rounded,
                                color: AppTheme.accentColor,
                                size: 34,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              s.playlistsEmptyTitle,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppTheme.textPrimary,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              s.playlistsEmptySubtitle,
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

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    itemCount: playlists.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final playlist = playlists[index];
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _openPlaylistDetail(playlist),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceColor,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppTheme.borderColor),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 54,
                                height: 54,
                                decoration: BoxDecoration(
                                  color: AppTheme.elevatedColor,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppTheme.borderColor),
                                ),
                                child: playlist.artworkUrl != null
                                    ? ClipRRect(
                                        borderRadius: BorderRadius.circular(10),
                                        child: Image.network(
                                          playlist.artworkUrl!,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => const Icon(
                                            Icons.queue_music_rounded,
                                            color: AppTheme.accentColor,
                                            size: 28,
                                          ),
                                        ),
                                      )
                                    : const Icon(
                                        Icons.queue_music_rounded,
                                        color: AppTheme.accentColor,
                                        size: 28,
                                      ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      playlist.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppTheme.textPrimary,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      s.tracksCountLabel(
                                        playlist.trackIds.length,
                                      ),
                                      style: const TextStyle(
                                        color: AppTheme.textSecondary,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: s.delete,
                                onPressed: () =>
                                    widget.controller.deletePlaylist(playlist.id),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  color: AppTheme.textSecondary,
                                  size: 20,
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right_rounded,
                                color: AppTheme.textSecondary,
                              ),
                            ],
                          ),
                        ),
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

class _PlaylistDetailScreen extends StatelessWidget {
  const _PlaylistDetailScreen({
    required this.controller,
    required this.playlistId,
  });

  final SoundFlowController controller;
  final String playlistId;

  Future<void> _showPickTracksSheet(
    BuildContext context,
    Playlist playlist,
    List<Track> allTracks,
    AppStrings s,
  ) async {
    final available =
        allTracks.where((t) => !playlist.trackIds.contains(t.id)).toList();
    final selectedIds = <String>{};
    var filterQuery = '';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final visible = filterQuery.trim().isEmpty
                ? available
                : available.where((t) {
                    final q = filterQuery.toLowerCase();
                    return t.title.toLowerCase().contains(q) ||
                        t.artist.toLowerCase().contains(q);
                  }).toList();

            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.72,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: AppTheme.borderColor,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.selectTracksTitle,
                              style: const TextStyle(
                                color: AppTheme.textPrimary,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (visible.isNotEmpty)
                            TextButton(
                              onPressed: () {
                                setSheetState(() {
                                  final allSel = visible.every(
                                    (t) => selectedIds.contains(t.id),
                                  );
                                  if (allSel) {
                                    for (final t in visible) {
                                      selectedIds.remove(t.id);
                                    }
                                  } else {
                                    for (final t in visible) {
                                      selectedIds.add(t.id);
                                    }
                                  }
                                });
                              },
                              child: Text(
                                visible.every((t) => selectedIds.contains(t.id))
                                    ? 'Зняти всі'
                                    : 'Обрати всі',
                                style: const TextStyle(
                                  color: AppTheme.accentColor,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        decoration: const InputDecoration(
                          hintText: 'Пошук серед збережених треків...',
                          prefixIcon: Icon(Icons.search_rounded, size: 20),
                        ),
                        onChanged: (v) => setSheetState(() => filterQuery = v),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: visible.isEmpty
                            ? Center(
                                child: Text(
                                  s.tracksEmptyTitle,
                                  style: const TextStyle(
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              )
                            : ListView.separated(
                                itemCount: visible.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 6),
                                itemBuilder: (_, idx) {
                                  final track = visible[idx];
                                  final checked = selectedIds.contains(track.id);
                                  return Material(
                                    color: checked
                                        ? AppTheme.accentColor.withAlpha(24)
                                        : AppTheme.bgColor,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      side: BorderSide(
                                        color: checked
                                            ? AppTheme.accentColor
                                            : AppTheme.borderColor,
                                      ),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: ListTile(
                                      onTap: () {
                                        setSheetState(() {
                                          if (checked) {
                                            selectedIds.remove(track.id);
                                          } else {
                                            selectedIds.add(track.id);
                                          }
                                        });
                                      },
                                      leading: ArtworkBox(
                                        track: track,
                                        size: 42,
                                      ),
                                      title: Text(
                                        track.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: AppTheme.textPrimary,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      subtitle: Text(
                                        track.artist,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: AppTheme.textSecondary,
                                          fontSize: 12,
                                        ),
                                      ),
                                      trailing: Icon(
                                        checked
                                            ? Icons.check_circle_rounded
                                            : Icons.circle_outlined,
                                        color: checked
                                            ? AppTheme.accentColor
                                            : AppTheme.textSecondary,
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: FilledButton.icon(
                          onPressed: selectedIds.isEmpty
                              ? null
                              : () async {
                                  await controller.addTracksToPlaylist(
                                    playlist.id,
                                    selectedIds,
                                  );
                                  if (sheetCtx.mounted) {
                                    Navigator.of(sheetCtx).pop();
                                  }
                                },
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.accentColor,
                            foregroundColor: AppTheme.bgColor,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.playlist_add_check_rounded),
                          label: Text(
                            selectedIds.isEmpty
                                ? 'Оберіть треки'
                                : 'Додати обрані (${selectedIds.length})',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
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
      valueListenable: controller.settingsNotifier,
      builder: (context, settings, _) {
        final s = AppStrings(settings.locale);

        return ValueListenableBuilder<List<Playlist>>(
          valueListenable: controller.playlistsNotifier,
          builder: (context, playlists, _) {
            final playlist = playlists.cast<Playlist?>().firstWhere(
                  (p) => p?.id == playlistId,
                  orElse: () => null,
                );
            if (playlist == null) {
              return Scaffold(
                backgroundColor: AppTheme.bgColor,
                appBar: AppBar(),
                body: const SizedBox.shrink(),
              );
            }

            return ValueListenableBuilder<List<Track>>(
              valueListenable: controller.tracksNotifier,
              builder: (context, allTracks, _) {
                final trackMap = {for (final t in allTracks) t.id: t};
                final playlistTracks = playlist.trackIds
                    .map((id) => trackMap[id])
                    .whereType<Track>()
                    .toList();

                return Scaffold(
                  backgroundColor: AppTheme.bgColor,
                  appBar: AppBar(
                    title: Text(playlist.name),
                    actions: [
                      IconButton(
                        tooltip: s.selectTracksTitle,
                        onPressed: () => _showPickTracksSheet(
                          context,
                          playlist,
                          allTracks,
                          s,
                        ),
                        icon: const Icon(
                          Icons.add_rounded,
                          color: AppTheme.accentColor,
                        ),
                      ),
                    ],
                  ),
                  body: Column(
                    children: [
                      if (playlistTracks.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: SizedBox(
                                  height: 46,
                                  child: FilledButton.icon(
                                    onPressed: () => controller.audio
                                        .setQueueAndPlay(playlistTracks, 0),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppTheme.accentColor,
                                      foregroundColor: AppTheme.bgColor,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    icon: const Icon(Icons.play_arrow_rounded),
                                    label: Text(
                                      '${s.playAll} (${playlistTracks.length})',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 2,
                                child: SizedBox(
                                  height: 46,
                                  child: OutlinedButton.icon(
                                    onPressed: () async {
                                      await controller.audio
                                          .addAllToQueue(playlistTracks);
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(s.addedToQueue),
                                          ),
                                        );
                                      }
                                    },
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
                                    icon: const Icon(
                                      Icons.add_to_queue_rounded,
                                      size: 18,
                                    ),
                                    label: Text(
                                      s.queuePlaylistAction,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (playlistTracks.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                          child: ValueListenableBuilder<RepeatModeOption>(
                            valueListenable: controller.audio.repeatModeNotifier,
                            builder: (_, mode, _) =>
                                ValueListenableBuilder<Set<String>>(
                              valueListenable:
                                  controller.audio.loopedTrackIdsNotifier,
                              builder: (_, loopedIds, _) {
                                final inPlaylistLooped = playlistTracks
                                    .where((t) => loopedIds.contains(t.id))
                                    .length;
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(
                                      height: 36,
                                      child: ListView(
                                        scrollDirection: Axis.horizontal,
                                        children: [
                                          _LoopPill(
                                            label: 'Без повтору',
                                            icon: Icons.repeat_rounded,
                                            selected:
                                                mode == RepeatModeOption.off,
                                            onTap: () => controller.audio
                                                .setRepeatModeOption(
                                              RepeatModeOption.off,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          _LoopPill(
                                            label: 'Весь список',
                                            icon: Icons.repeat_rounded,
                                            selected:
                                                mode == RepeatModeOption.all,
                                            onTap: () => controller.audio
                                                .setRepeatModeOption(
                                              RepeatModeOption.all,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          _LoopPill(
                                            label: '1 трек',
                                            icon: Icons.repeat_one_rounded,
                                            selected:
                                                mode == RepeatModeOption.one,
                                            onTap: () => controller.audio
                                                .setRepeatModeOption(
                                              RepeatModeOption.one,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          _LoopPill(
                                            label: inPlaylistLooped > 0
                                                ? 'Повтор обраних ($inPlaylistLooped)'
                                                : 'На вибір',
                                            icon: Icons.playlist_play_rounded,
                                            selected: mode ==
                                                RepeatModeOption.selected,
                                            onTap: () {
                                              if (inPlaylistLooped > 0) {
                                                controller.audio
                                                    .playLoopedTracks(
                                                  playlistTracks,
                                                  loopedIds,
                                                );
                                              } else {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      'Натисніть іконку повтору біля потрібних треків',
                                                    ),
                                                  ),
                                                );
                                              }
                                            },
                                          ),
                                          if (loopedIds.isNotEmpty) ...[
                                            const SizedBox(width: 6),
                                            IconButton(
                                              tooltip: 'Скинути вибір повтору',
                                              visualDensity:
                                                  VisualDensity.compact,
                                              onPressed: controller
                                                  .audio.clearLoopedTracks,
                                              icon: const Icon(
                                                Icons.close_rounded,
                                                size: 18,
                                                color: AppTheme.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      Expanded(
                        child: playlistTracks.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(
                                    s.playlistEmptyTracks,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                ),
                              )
                            : ValueListenableBuilder<Set<String>>(
                                valueListenable:
                                    controller.audio.loopedTrackIdsNotifier,
                                builder: (_, loopedIds, _) =>
                                    ValueListenableBuilder<Track?>(
                                  valueListenable:
                                      controller.audio.currentTrackNotifier,
                                  builder: (_, activeTrack, _) =>
                                      ValueListenableBuilder<bool>(
                                    valueListenable:
                                        controller.audio.isPlayingNotifier,
                                    builder: (_, isPlaying, _) =>
                                        ReorderableListView.builder(
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        4,
                                        16,
                                        24,
                                      ),
                                      itemCount: playlistTracks.length,
                                      onReorderItem: (oldIndex, newIndex) {
                                        final reordered =
                                            List<Track>.from(playlistTracks);
                                        final item =
                                            reordered.removeAt(oldIndex);
                                        reordered.insert(newIndex, item);
                                        controller.reorderPlaylistTracks(
                                          playlist.id,
                                          reordered.map((t) => t.id).toList(),
                                        );
                                      },
                                      proxyDecorator:
                                          (child, index, animation) {
                                        return Material(
                                          color: AppTheme.elevatedColor,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          elevation: 6,
                                          child: child,
                                        );
                                      },
                                      itemBuilder: (context, index) {
                                        final track = playlistTracks[index];
                                        final isActive =
                                            activeTrack?.id == track.id;
                                        final isLooped =
                                            loopedIds.contains(track.id);
                                        return Padding(
                                          key: ValueKey(
                                            'pl_${playlist.id}_${track.id}',
                                          ),
                                          padding:
                                              const EdgeInsets.only(bottom: 8),
                                          child: Material(
                                            color: isLooped
                                                ? AppTheme.accentColor
                                                    .withAlpha(20)
                                                : AppTheme.surfaceColor,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              side: BorderSide(
                                                color: isActive || isLooped
                                                    ? AppTheme.accentColor
                                                    : AppTheme.borderColor,
                                              ),
                                            ),
                                            clipBehavior: Clip.antiAlias,
                                            child: ListTile(
                                              leading: Stack(
                                                alignment: Alignment.center,
                                                children: [
                                                  ArtworkBox(
                                                    track: track,
                                                    size: 46,
                                                  ),
                                                  if (isActive)
                                                    Container(
                                                      width: 46,
                                                      height: 46,
                                                      decoration: BoxDecoration(
                                                        color: Colors.black
                                                            .withAlpha(140),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(10),
                                                      ),
                                                      alignment:
                                                          Alignment.center,
                                                      child:
                                                          StudioEqualizerBars(
                                                        isPlaying: isPlaying,
                                                        size: 16,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                              title: Text(
                                                track.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: isActive
                                                      ? AppTheme.accentColor
                                                      : AppTheme.textPrimary,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              subtitle: Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      track.artist,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        color: AppTheme
                                                            .textSecondary,
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ),
                                                  if (track.isOffline)
                                                    const Icon(
                                                      Icons.offline_pin_rounded,
                                                      size: 14,
                                                      color:
                                                          AppTheme.accentColor,
                                                    ),
                                                ],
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
                                                    onPressed: () {
                                                      controller.audio
                                                          .toggleTrackInLoopSelection(
                                                        track.id,
                                                      );
                                                    },
                                                    icon: Icon(
                                                      isLooped
                                                          ? Icons
                                                              .repeat_one_on_rounded
                                                          : Icons
                                                              .repeat_rounded,
                                                      size: 19,
                                                      color: isLooped
                                                          ? AppTheme.accentColor
                                                          : AppTheme
                                                              .textSecondary,
                                                    ),
                                                  ),
                                                  PopupMenuButton<String>(
                                                    icon: const Icon(
                                                      Icons.more_vert_rounded,
                                                      color: AppTheme
                                                          .textSecondary,
                                                      size: 20,
                                                    ),
                                                    color:
                                                        AppTheme.elevatedColor,
                                                    onSelected: (action) {
                                                      switch (action) {
                                                        case 'play_next':
                                                          controller.audio
                                                              .playNext(track);
                                                          ScaffoldMessenger.of(
                                                            context,
                                                          ).showSnackBar(
                                                            SnackBar(
                                                              content: Text(
                                                                s.addedToQueue,
                                                              ),
                                                            ),
                                                          );
                                                          break;
                                                        case 'add_queue':
                                                          controller.audio
                                                              .addToQueue(
                                                                  track);
                                                          ScaffoldMessenger.of(
                                                            context,
                                                          ).showSnackBar(
                                                            SnackBar(
                                                              content: Text(
                                                                s.addedToQueue,
                                                              ),
                                                            ),
                                                          );
                                                          break;
                                                        case 'remove':
                                                          controller
                                                              .removeTrackFromPlaylist(
                                                            playlist.id,
                                                            track.id,
                                                          );
                                                          break;
                                                      }
                                                    },
                                                    itemBuilder: (context) => [
                                                      PopupMenuItem(
                                                        value: 'play_next',
                                                        child: Row(
                                                          children: [
                                                            const Icon(
                                                              Icons
                                                                  .queue_play_next_rounded,
                                                              color: AppTheme
                                                                  .accentColor,
                                                              size: 18,
                                                            ),
                                                            const SizedBox(
                                                                width: 10),
                                                            Text(s
                                                                .playNextAction),
                                                          ],
                                                        ),
                                                      ),
                                                      PopupMenuItem(
                                                        value: 'add_queue',
                                                        child: Row(
                                                          children: [
                                                            const Icon(
                                                              Icons
                                                                  .add_to_queue_rounded,
                                                              color: AppTheme
                                                                  .textPrimary,
                                                              size: 18,
                                                            ),
                                                            const SizedBox(
                                                                width: 10),
                                                            Text(s
                                                                .addToQueueAction),
                                                          ],
                                                        ),
                                                      ),
                                                      PopupMenuItem(
                                                        value: 'remove',
                                                        child: Row(
                                                          children: [
                                                            const Icon(
                                                              Icons
                                                                  .remove_circle_outline_rounded,
                                                              color: AppTheme
                                                                  .dangerColor,
                                                              size: 18,
                                                            ),
                                                            const SizedBox(
                                                                width: 10),
                                                            Text(
                                                              s.removeFromPlaylist,
                                                              style:
                                                                  const TextStyle(
                                                                color: AppTheme
                                                                    .dangerColor,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  ReorderableDragStartListener(
                                                    index: index,
                                                    child: const Padding(
                                                      padding:
                                                          EdgeInsets.all(4),
                                                      child: Icon(
                                                        Icons
                                                            .drag_handle_rounded,
                                                        color: AppTheme
                                                            .textSecondary,
                                                        size: 20,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              onTap: () => controller.audio
                                                  .setQueueAndPlay(
                                                playlistTracks,
                                                index,
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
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

class _LoopPill extends StatelessWidget {
  const _LoopPill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: selected ? AppTheme.accentColor : AppTheme.surfaceColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: selected ? AppTheme.accentColor : AppTheme.borderColor,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14.5,
                color: selected ? AppTheme.bgColor : AppTheme.accentColor,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: selected ? AppTheme.bgColor : AppTheme.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
