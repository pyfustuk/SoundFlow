import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../models/playlist.dart';
import '../../models/track.dart';
import '../../services/recommendation_service.dart';
import '../../services/soundflow_controller.dart';
import '../../theme/app_theme.dart';
import '../widgets/artwork_box.dart';
import '../widgets/voice_search_sheet.dart';

class FeedTab extends StatefulWidget {
  const FeedTab({
    super.key,
    required this.controller,
  });

  final SoundFlowController controller;

  @override
  State<FeedTab> createState() => _FeedTabState();
}

class _FeedTabState extends State<FeedTab> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _formatDuration(int ms) {
    if (ms <= 0) return '--:--';
    final totalSeconds = ms ~/ 1000;
    final mins = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  String _filterLabel(AppStrings s, SearchVariationFilter f) {
    switch (f) {
      case SearchVariationFilter.allVariations:
        return s.filterAllVariations;
      case SearchVariationFilter.original:
        return s.filterOriginal;
      case SearchVariationFilter.remix:
        return 'Remix';
      case SearchVariationFilter.hardtekk:
        return 'Hardtekk';
      case SearchVariationFilter.slowed:
        return s.filterSlowed;
      case SearchVariationFilter.spedUp:
        return s.filterSpedUp;
      case SearchVariationFilter.phonkBass:
        return 'Phonk / Bass';
    }
  }

  String _variationBadgeLabel(AppStrings s, TrackVariationBadge badge) {
    switch (badge) {
      case TrackVariationBadge.original:
        return s.badgeOriginal;
      case TrackVariationBadge.remix:
        return 'Remix';
      case TrackVariationBadge.hardtekk:
        return 'Hardtekk';
      case TrackVariationBadge.slowed:
        return s.badgeSlowed;
      case TrackVariationBadge.spedUp:
        return s.badgeSpedUp;
      case TrackVariationBadge.bass:
        return 'Bass / Phonk';
    }
  }

  void _triggerSearch() {
    FocusScope.of(context).unfocus();
    widget.controller.searchMusic(_searchCtrl.text);
  }

  Future<void> _openVoiceSearch() async {
    FocusScope.of(context).unfocus();
    final parsed = await showVoiceSearchSheet(context, widget.controller);
    if (parsed != null && parsed.query.isNotEmpty && mounted) {
      _searchCtrl.text = parsed.query;
      setState(() {});
    }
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

  Future<void> _showAddRecToPlaylistSheet(
    RecommendedTrack rec,
    AppStrings s,
  ) async {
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
                                  .addRecommendationToPlaylist(created.id, rec);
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
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: AppTheme.elevatedColor,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.queue_music_rounded,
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
                                    .addRecommendationToPlaylist(pl.id, rec);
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
    final controller = widget.controller;

    return ValueListenableBuilder(
      valueListenable: controller.settingsNotifier,
      builder: (context, settings, _) {
        final s = AppStrings(settings.locale);

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _triggerSearch(),
                      onChanged: (v) {
                        if (v.trim().isEmpty) {
                          controller.clearSearch();
                        }
                        setState(() {});
                      },
                      decoration: InputDecoration(
                        hintText: s.searchMusicHint,
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: AppTheme.textSecondary,
                          size: 20,
                        ),
                        suffixIcon: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_searchCtrl.text.isNotEmpty)
                              IconButton(
                                onPressed: () {
                                  _searchCtrl.clear();
                                  controller.clearSearch();
                                  setState(() {});
                                },
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: AppTheme.textSecondary,
                                  size: 18,
                                ),
                              ),
                            IconButton(
                              tooltip: s.voiceSearchTooltip,
                              onPressed: _openVoiceSearch,
                              icon: const Icon(
                                Icons.mic_rounded,
                                color: AppTheme.accentColor,
                                size: 20,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 46,
                    child: FilledButton(
                      onPressed: _triggerSearch,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.accentColor,
                        foregroundColor: AppTheme.bgColor,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        s.searchButton,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 40,
              child: ValueListenableBuilder<SearchVariationFilter>(
                valueListenable: controller.searchFilterNotifier,
                builder: (context, activeFilter, _) {
                  return ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    scrollDirection: Axis.horizontal,
                    itemCount: SearchVariationFilter.values.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, idx) {
                      final f = SearchVariationFilter.values[idx];
                      final selected = f == activeFilter;
                      return ChoiceChip(
                        label: Text(
                          _filterLabel(s, f),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: selected
                                ? AppTheme.bgColor
                                : AppTheme.textPrimary,
                          ),
                        ),
                        selected: selected,
                        showCheckmark: false,
                        backgroundColor: AppTheme.surfaceColor,
                        selectedColor: AppTheme.accentColor,
                        side: BorderSide(
                          color: selected
                              ? AppTheme.accentColor
                              : AppTheme.borderColor,
                        ),
                        onSelected: (_) {
                          controller.setSearchFilter(f);
                          if (_searchCtrl.text.trim().isNotEmpty) {
                            FocusScope.of(context).unfocus();
                          }
                        },
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ValueListenableBuilder<String>(
                valueListenable: controller.searchQueryNotifier,
                builder: (context, activeQuery, _) {
                  if (activeQuery.isNotEmpty) {
                    return _buildSearchResults(controller, s);
                  }
                  return _buildSpotifyFeed(controller, s);
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSearchResults(SoundFlowController controller, AppStrings s) {
    return ValueListenableBuilder<bool>(
      valueListenable: controller.isSearchingNotifier,
      builder: (context, searching, _) {
        if (searching) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(color: AppTheme.accentColor),
                const SizedBox(height: 14),
                Text(
                  s.searchingMusic,
                  style: const TextStyle(color: AppTheme.textSecondary),
                ),
              ],
            ),
          );
        }

        return ValueListenableBuilder<List<RecommendedTrack>>(
          valueListenable: controller.searchResultsNotifier,
          builder: (context, results, _) {
            if (results.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    s.noSearchResults,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
              );
            }

            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              itemCount: results.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, idx) {
                final rec = results[idx];
                return _TrackResultCard(
                  rec: rec,
                  badgeText: _variationBadgeLabel(s, rec.variation),
                  durationText: _formatDuration(rec.durationMs),
                  strings: s,
                  onPlay: () => controller.playRecommendation(rec),
                  onQueue: () => controller.queueRecommendation(rec),
                  onAddToPlaylist: () => _showAddRecToPlaylistSheet(rec, s),
                  onSaveOffline: () => controller.saveRecommendationToLibrary(
                    rec,
                    downloadOffline: true,
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildSpotifyFeed(SoundFlowController controller, AppStrings s) {
    return ValueListenableBuilder<List<Track>>(
      valueListenable: controller.tracksNotifier,
      builder: (context, tracks, _) {
        final quickPicks = tracks.take(4).toList();

        return RefreshIndicator(
          color: AppTheme.accentColor,
          backgroundColor: AppTheme.surfaceColor,
          onRefresh: controller.refreshRecommendations,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: _openVoiceSearch,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppTheme.accentSurface, AppTheme.surfaceColor],
                    ),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppTheme.accentColor.withAlpha(65),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppTheme.accentColor,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Icon(
                          Icons.mic_rounded,
                          color: AppTheme.bgColor,
                          size: 23,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.voiceBannerTitle,
                              style: const TextStyle(
                                color: AppTheme.textPrimary,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              s.voiceBannerSubtitle,
                              style: const TextStyle(
                                color: AppTheme.textSecondary,
                                fontSize: 12,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppTheme.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
              if (quickPicks.isNotEmpty) ...[
                Text(
                  s.quickPicksTitle,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: quickPicks.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 3.1,
                  ),
                  itemBuilder: (context, idx) {
                    final track = quickPicks[idx];
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () =>
                          controller.audio.setQueueAndPlay(quickPicks, idx),
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceColor,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppTheme.borderColor),
                        ),
                        child: Row(
                          children: [
                            ArtworkBox(
                              track: track,
                              size: 48,
                              borderRadius: 9,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: Text(
                                  track.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppTheme.textPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 18),
              ] else ...[
                Container(
                  padding: const EdgeInsets.all(14),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceColor,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.search_rounded,
                        color: AppTheme.accentColor,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          s.searchEmptyState,
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              ValueListenableBuilder<List<Playlist>>(
                valueListenable: controller.playlistsNotifier,
                builder: (context, playlists, _) {
                  if (playlists.isEmpty) return const SizedBox.shrink();
                  final trackMap = {for (final t in tracks) t.id: t};
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Ваші плейлисти',
                        style: TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 180,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: playlists.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 12),
                          itemBuilder: (ctx, idx) {
                            final pl = playlists[idx];
                            final plTracks = pl.trackIds
                                .map((id) => trackMap[id])
                                .whereType<Track>()
                                .toList();
                            final coverTrack =
                                plTracks.isNotEmpty ? plTracks.first : null;
                            return InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: plTracks.isEmpty
                                  ? null
                                  : () => controller.audio
                                      .setQueueAndPlay(plTracks, 0),
                              child: Container(
                                width: 128,
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      AppTheme.elevatedColor,
                                      AppTheme.surfaceColor,
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(14),
                                  border:
                                      Border.all(color: AppTheme.borderColor),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Stack(
                                      children: [
                                        if (coverTrack != null)
                                          ArtworkBox(
                                            track: coverTrack,
                                            size: 110,
                                            borderRadius: 10,
                                          )
                                        else
                                          Container(
                                            width: 110,
                                            height: 110,
                                            decoration: BoxDecoration(
                                              color: AppTheme.bgColor,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: const Icon(
                                              Icons.queue_music_rounded,
                                              color: AppTheme.accentColor,
                                              size: 36,
                                            ),
                                          ),
                                        if (plTracks.isNotEmpty)
                                          Positioned(
                                            right: 6,
                                            bottom: 6,
                                            child: Container(
                                              width: 30,
                                              height: 30,
                                              decoration: const BoxDecoration(
                                                color: AppTheme.accentColor,
                                                shape: BoxShape.circle,
                                              ),
                                              child: const Icon(
                                                Icons.play_arrow_rounded,
                                                color: AppTheme.bgColor,
                                                size: 19,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      pl.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppTheme.textPrimary,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      s.tracksCountLabel(pl.trackIds.length),
                                      maxLines: 1,
                                      style: const TextStyle(
                                        color: AppTheme.textSecondary,
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],
                  );
                },
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.variationsForLibraryTitle,
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: controller.isLoadingRecommendationsNotifier,
                    builder: (context, loading, _) {
                      return TextButton.icon(
                        onPressed:
                            loading ? null : controller.refreshRecommendations,
                        icon: loading
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppTheme.accentColor,
                                ),
                              )
                            : const Icon(
                                Icons.refresh_rounded,
                                size: 17,
                                color: AppTheme.accentColor,
                              ),
                        label: Text(
                          s.refreshFeed,
                          style: const TextStyle(
                            color: AppTheme.accentColor,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ValueListenableBuilder<List<RecommendedTrack>>(
                valueListenable: controller.recommendationsNotifier,
                builder: (context, recs, _) {
                  if (recs.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceColor,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppTheme.borderColor),
                      ),
                      child: Text(
                        s.noRecommendationsYet,
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 12.5,
                          height: 1.4,
                        ),
                      ),
                    );
                  }

                  return Column(
                    children: recs.map((rec) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _TrackResultCard(
                          rec: rec,
                          badgeText: rec.reasonArg.isNotEmpty
                              ? '${_variationBadgeLabel(s, rec.variation)} • ${rec.reasonArg}'
                              : _variationBadgeLabel(s, rec.variation),
                          durationText: _formatDuration(rec.durationMs),
                          strings: s,
                          onPlay: () => controller.playRecommendation(rec),
                          onQueue: () => controller.queueRecommendation(rec),
                          onAddToPlaylist: () =>
                              _showAddRecToPlaylistSheet(rec, s),
                          onSaveOffline: () =>
                              controller.saveRecommendationToLibrary(
                            rec,
                            downloadOffline: true,
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TrackResultCard extends StatelessWidget {
  const _TrackResultCard({
    required this.rec,
    required this.badgeText,
    required this.durationText,
    required this.strings,
    required this.onPlay,
    required this.onQueue,
    required this.onAddToPlaylist,
    required this.onSaveOffline,
  });

  final RecommendedTrack rec;
  final String badgeText;
  final String durationText;
  final AppStrings strings;
  final VoidCallback onPlay;
  final VoidCallback onQueue;
  final VoidCallback onAddToPlaylist;
  final VoidCallback onSaveOffline;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 54,
              height: 54,
              color: AppTheme.elevatedColor,
              child: rec.artworkUrl != null
                  ? Image.network(
                      rec.artworkUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.music_note_rounded,
                        color: AppTheme.accentColor,
                      ),
                    )
                  : const Icon(
                      Icons.music_note_rounded,
                      color: AppTheme.accentColor,
                    ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  badgeText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppTheme.accentColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  rec.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${rec.artist} • $durationText',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(),
            tooltip: strings.addToPlaylistAction,
            onPressed: onAddToPlaylist,
            icon: const Icon(
              Icons.playlist_add_rounded,
              color: AppTheme.textSecondary,
              size: 20,
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(),
            tooltip: strings.addToQueueAction,
            onPressed: onQueue,
            icon: const Icon(
              Icons.add_to_queue_rounded,
              color: AppTheme.textSecondary,
              size: 19,
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(),
            tooltip: strings.saveOffline,
            onPressed: onSaveOffline,
            icon: const Icon(
              Icons.download_for_offline_outlined,
              color: AppTheme.accentColor,
              size: 20,
            ),
          ),
          const SizedBox(width: 2),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(4),
            constraints: const BoxConstraints(),
            onPressed: onPlay,
            icon: Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                color: AppTheme.accentColor,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: AppTheme.bgColor,
                size: 21,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
