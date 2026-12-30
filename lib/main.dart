import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n/app_strings.dart';
import 'models/app_settings.dart';
import 'models/track.dart';
import 'services/audio_player_handler.dart';
import 'services/cache_service.dart';
import 'services/database_service.dart';
import 'services/extractor_service.dart';
import 'services/native_bridge_service.dart';
import 'services/soundflow_controller.dart';
import 'services/settings_service.dart';
import 'services/voice_command_service.dart';
import 'theme/app_theme.dart';
import 'ui/screens/full_player_screen.dart';
import 'ui/tabs/feed_tab.dart';
import 'ui/tabs/library_tab.dart';
import 'ui/tabs/playlists_tab.dart';
import 'ui/tabs/settings_tab.dart';
import 'ui/widgets/mini_player_bar.dart';
import 'ui/widgets/queue_sheet.dart';
import 'ui/widgets/voice_search_sheet.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final db = DatabaseService();
  final settingsService = SettingsService();
  final nativeBridge = NativeBridgeService();
  final extractorService = ExtractorService(nativeBridge: nativeBridge);
  final cacheService = CacheService(
    extractorService: extractorService,
    nativeBridge: nativeBridge,
  );

  late SoundFlowController controller;
  late SoundFlowAudioHandler audioHandler;

  try {
    audioHandler = await AudioService.init(
      builder: () => SoundFlowAudioHandler(
        cacheService: cacheService,
        resolveFreshTrack: (track, {skipFastInnerTube = false}) =>
            controller.refreshTrackStream(
          track,
          skipFastInnerTube: skipFastInnerTube,
        ),
        onFallbackDownload: (track) =>
            controller.downloadTrackForPlaybackFallback(track),
      ),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.soundflow.soundflow.channel.audio',
        androidNotificationChannelName: 'SoundFlow Audio',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
        androidNotificationIcon: 'mipmap/ic_launcher',
      ),
    );
  } catch (_) {
    audioHandler = SoundFlowAudioHandler(
      cacheService: cacheService,
      resolveFreshTrack: (track, {skipFastInnerTube = false}) =>
          controller.refreshTrackStream(
        track,
        skipFastInnerTube: skipFastInnerTube,
      ),
      onFallbackDownload: (track) =>
          controller.downloadTrackForPlaybackFallback(track),
    );
  }

  controller = SoundFlowController(
    databaseService: db,
    settingsService: settingsService,
    extractorService: extractorService,
    cacheService: cacheService,
    nativeBridge: nativeBridge,
    audioHandler: audioHandler,
  );

  runApp(SoundFlowApp(controller: controller));
  unawaited(controller.initialize().catchError((_) {}));
}

class SoundFlowApp extends StatelessWidget {
  const SoundFlowApp({
    super.key,
    required this.controller,
  });

  final SoundFlowController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SoundFlow',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: SoundFlowHomeShell(controller: controller),
    );
  }
}

class SoundFlowHomeShell extends StatefulWidget {
  const SoundFlowHomeShell({
    super.key,
    required this.controller,
  });

  final SoundFlowController controller;

  @override
  State<SoundFlowHomeShell> createState() => _SoundFlowHomeShellState();
}

class _SoundFlowHomeShellState extends State<SoundFlowHomeShell> {
  int _tabIndex = 0;
  StreamSubscription<String>? _msgSub;
  StreamSubscription<({Track track, String message})>? _dlFailSub;

  @override
  void initState() {
    super.initState();
    _msgSub = widget.controller.notificationMessageController.stream.listen((msg) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
    });
    _dlFailSub = widget.controller.downloadFailureController.stream.listen((event) {
      if (!mounted) return;
      final s = widget.controller.strings;
      showDialog<void>(
        context: context,
        builder: (dialogCtx) {
          return AlertDialog(
            title: Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: AppTheme.dangerColor,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    s.errorDetailsTitle,
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Container(
                width: double.maxFinite,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.bgColor,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: SelectableText(
                  event.message,
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12,
                    fontFamily: 'monospace',
                    height: 1.4,
                  ),
                ),
              ),
            ),
            actions: [
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: event.message));
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(s.logCopied)),
                    );
                  }
                },
                icon: const Icon(Icons.content_copy_rounded, size: 17),
                label: Text(s.copyLog),
              ),
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(dialogCtx).pop();
                  widget.controller.downloadTrackOffline(event.track);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.accentColor,
                  foregroundColor: AppTheme.bgColor,
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(
                  s.retry,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          );
        },
      );
    });
    widget.controller.audio.playbackErrorNotifier.addListener(_onPlaybackError);
  }

  void _onPlaybackError() {
    final err = widget.controller.audio.playbackErrorNotifier.value;
    if (err != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.controller.strings.playbackError)),
      );
    }
  }

  @override
  void dispose() {
    _msgSub?.cancel();
    _dlFailSub?.cancel();
    widget.controller.audio.playbackErrorNotifier
        .removeListener(_onPlaybackError);
    super.dispose();
  }

  void _openFullPlayer() {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) =>
            FullPlayerScreen(controller: widget.controller),
        transitionsBuilder: (_, anim, _, child) {
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).animate(CurvedAnimation(
              parent: anim,
              curve: Curves.easeOutCubic,
            )),
            child: child,
          );
        },
      ),
    );
  }

  Future<void> _openVoiceAssistant() async {
    final parsed = await showVoiceSearchSheet(context, widget.controller);
    if (parsed != null &&
        mounted &&
        (parsed.action == VoiceIntentAction.search ||
            parsed.action == VoiceIntentAction.playFirst ||
            parsed.action == VoiceIntentAction.queueFirst) &&
        parsed.query.isNotEmpty) {
      setState(() => _tabIndex = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppSettings>(
      valueListenable: widget.controller.settingsNotifier,
      builder: (context, settings, _) {
        final s = AppStrings(settings.locale);

        return Scaffold(
          backgroundColor: AppTheme.bgColor,
          appBar: AppBar(
            backgroundColor: AppTheme.bgColor,
            titleSpacing: 16,
            title: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: Image.asset(
                    'assets/app_icon.png',
                    width: 34,
                    height: 34,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'SoundFlow',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: _openVoiceAssistant,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceColor,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppTheme.borderColor),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.mic_rounded,
                          color: AppTheme.accentColor,
                          size: 18,
                        ),
                        SizedBox(width: 4),
                        Icon(
                          Icons.graphic_eq_rounded,
                          color: AppTheme.textSecondary,
                          size: 15,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.02),
                  end: Offset.zero,
                ).animate(anim),
                child: child,
              ),
            ),
            child: KeyedSubtree(
              key: ValueKey('tab_$_tabIndex'),
              child: switch (_tabIndex) {
                0 => FeedTab(controller: widget.controller),
                1 => LibraryTab(controller: widget.controller),
                2 => PlaylistsTab(controller: widget.controller),
                _ => SettingsTab(controller: widget.controller),
              },
            ),
          ),
          bottomNavigationBar: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              MiniPlayerBar(
                audioHandler: widget.controller.audio,
                strings: s,
                onTap: _openFullPlayer,
                onOpenQueue: () =>
                    showQueueBottomSheet(context, widget.controller),
              ),
              Container(
                decoration: const BoxDecoration(
                  color: AppTheme.surfaceColor,
                  border: Border(
                    top: BorderSide(color: AppTheme.borderColor, width: 1),
                  ),
                ),
                child: NavigationBarTheme(
                  data: NavigationBarThemeData(
                    backgroundColor: AppTheme.surfaceColor,
                    indicatorColor: AppTheme.accentColor.withAlpha(32),
                    iconTheme: WidgetStateProperty.resolveWith((states) {
                      final selected = states.contains(WidgetState.selected);
                      return IconThemeData(
                        color: selected
                            ? AppTheme.accentColor
                            : AppTheme.textSecondary,
                        size: 23,
                      );
                    }),
                    labelTextStyle: WidgetStateProperty.resolveWith((states) {
                      final selected = states.contains(WidgetState.selected);
                      return TextStyle(
                        color: selected
                            ? AppTheme.accentColor
                            : AppTheme.textSecondary,
                        fontSize: 11.5,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                      );
                    }),
                  ),
                  child: NavigationBar(
                    height: 64,
                    selectedIndex: _tabIndex,
                    onDestinationSelected: (idx) =>
                        setState(() => _tabIndex = idx),
                    destinations: [
                      NavigationDestination(
                        icon: const Icon(Icons.home_outlined),
                        selectedIcon: const Icon(Icons.home_rounded),
                        label: s.tabFeed,
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.library_music_outlined),
                        selectedIcon: const Icon(Icons.library_music_rounded),
                        label: s.tabLibrary,
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.queue_music_outlined),
                        selectedIcon: const Icon(Icons.queue_music_rounded),
                        label: s.tabPlaylists,
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.settings_outlined),
                        selectedIcon: const Icon(Icons.settings_rounded),
                        label: s.tabSettings,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
