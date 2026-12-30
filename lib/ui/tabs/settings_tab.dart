import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../models/app_settings.dart';
import '../../services/app_updater.dart';
import '../../services/cache_service.dart';
import '../../services/feedback_service.dart';
import '../../services/soundflow_controller.dart';
import '../../theme/app_theme.dart';

class SettingsTab extends StatefulWidget {
  const SettingsTab({
    super.key,
    required this.controller,
  });

  final SoundFlowController controller;

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  final AppUpdater _updater = AppUpdater();
  final FeedbackService _feedbackService = FeedbackService();
  final TextEditingController _feedbackCtrl = TextEditingController();

  String _appVersion = AppUpdater.fallbackVersion;
  String _deviceModel = 'Android';
  int _sdkInt = 0;

  ReleaseInfo? _latestRelease;
  bool _checkingUpdate = false;
  bool _downloadingUpdate = false;
  double _updateProgress = 0.0;
  String? _updateMessage;

  FeedbackCategory _fbCategory = FeedbackCategory.review;
  int _fbRating = 5;
  List<FeedbackDraft> _fbHistory = const [];

  @override
  void initState() {
    super.initState();
    _loadMeta();
  }

  Future<void> _loadMeta() async {
    final info = await _updater.getAppInfo();
    final hist = await _feedbackService.loadHistory();
    if (!mounted) return;
    setState(() {
      _appVersion = info.version;
      _deviceModel = info.deviceModel;
      _sdkInt = info.sdkInt;
      _fbHistory = hist;
    });
  }

  @override
  void dispose() {
    _feedbackCtrl.dispose();
    super.dispose();
  }

  Future<void> _checkForUpdates({bool silent = false}) async {
    if (_checkingUpdate || _downloadingUpdate) return;
    if (mounted) {
      setState(() {
        _checkingUpdate = true;
        if (!silent) _updateMessage = null;
      });
    }
    try {
      final rel = await _updater.checkForUpdate(currentVersion: _appVersion);
      if (!mounted) return;
      setState(() {
        _latestRelease = rel;
        if (rel == null) {
          if (!silent) _updateMessage = 'Релізів на GitHub ще немає';
        } else if (rel.isNewer) {
          _updateMessage = 'Доступна нова версія v${rel.version}';
        } else if (!silent) {
          _updateMessage = 'У вас актуальна версія v$_appVersion';
        }
      });
    } catch (e) {
      if (mounted && !silent) {
        setState(() => _updateMessage = 'Помилка перевірки: $e');
      }
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  Future<void> _installLatestUpdate() async {
    final rel = _latestRelease;
    if (rel == null || _downloadingUpdate) {
      await _checkForUpdates(silent: false);
      return;
    }
    setState(() {
      _downloadingUpdate = true;
      _updateProgress = 0.0;
      _updateMessage = 'Завантаження SoundFlow v${rel.version}...';
    });
    try {
      final res = await _updater.downloadAndInstall(
        downloadUrl: rel.downloadUrl,
        onProgress: (p) {
          if (mounted) setState(() => _updateProgress = p);
        },
      );
      if (!mounted) return;
      if (res == 'need_permission') {
        setState(() {
          _updateMessage =
              'Дозвольте встановлення з SoundFlow у налаштуваннях Android та натисніть «Оновити» ще раз.';
        });
      } else if (res == 'started') {
        setState(() {
          _updateMessage = 'Відкрито системне вікно встановлення v${rel.version}';
        });
      } else {
        setState(() => _updateMessage = 'Статус: $res');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _updateMessage = 'Помилка оновлення: $e');
      }
    } finally {
      if (mounted) setState(() => _downloadingUpdate = false);
    }
  }

  Future<void> _submitFeedback() async {
    final text = _feedbackCtrl.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Напишіть текст відгуку або ідеї')),
      );
      return;
    }

    final uri = FeedbackService.buildGithubIssueUri(
      category: _fbCategory,
      rating: _fbRating,
      message: text,
      appVersion: _appVersion,
      deviceModel: _deviceModel,
      sdkInt: _sdkInt,
    );

    final draft = FeedbackDraft(
      category: _fbCategory,
      rating: _fbRating,
      message: text,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
      appVersion: _appVersion,
    );
    await _feedbackService.saveDraft(draft);
    final updatedHist = await _feedbackService.loadHistory();
    _feedbackCtrl.clear();
    if (mounted) {
      setState(() => _fbHistory = updatedHist);
    }

    final opened = await widget.controller.openExternalUrl(uri.toString());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          opened
              ? 'Відкрито GitHub для надсилання відгуку розробнику'
              : 'Збережено локально (не вдалося відкрити браузер)',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;

    return ValueListenableBuilder<AppSettings>(
      valueListenable: controller.settingsNotifier,
      builder: (context, settings, _) {
        final s = AppStrings(settings.locale);

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
          children: [
            _SectionCard(
              title: 'Оновлення (GitHub • v$_appVersion)',
              icon: Icons.system_update_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _latestRelease != null && _latestRelease!.isNewer
                              ? 'Нова версія v${_latestRelease!.version} готова'
                              : 'Репозиторій: ${AppUpdater.repoOwner}/${AppUpdater.repoName}',
                          style: TextStyle(
                            color: _latestRelease != null &&
                                    _latestRelease!.isNewer
                                ? AppTheme.accentColor
                                : AppTheme.textSecondary,
                            fontSize: 12.5,
                            fontWeight: _latestRelease != null &&
                                    _latestRelease!.isNewer
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: (_checkingUpdate || _downloadingUpdate)
                            ? null
                            : (_latestRelease != null && _latestRelease!.isNewer
                                ? _installLatestUpdate
                                : () => _checkForUpdates(silent: false)),
                        style: FilledButton.styleFrom(
                          backgroundColor: _latestRelease != null &&
                                  _latestRelease!.isNewer
                              ? AppTheme.accentColor
                              : AppTheme.elevatedColor,
                          foregroundColor: _latestRelease != null &&
                                  _latestRelease!.isNewer
                              ? AppTheme.bgColor
                              : AppTheme.textPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        icon: Icon(
                          _latestRelease != null && _latestRelease!.isNewer
                              ? Icons.download_rounded
                              : Icons.refresh_rounded,
                          size: 18,
                        ),
                        label: Text(
                          _downloadingUpdate
                              ? '${(_updateProgress * 100).round()}%'
                              : (_checkingUpdate
                                  ? 'Пошук...'
                                  : (_latestRelease != null &&
                                          _latestRelease!.isNewer
                                      ? 'Оновити'
                                      : 'Перевірити')),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_downloadingUpdate) ...[
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: _updateProgress > 0 ? _updateProgress : null,
                        minHeight: 6,
                        color: AppTheme.accentColor,
                        backgroundColor: AppTheme.elevatedColor,
                      ),
                    ),
                  ],
                  if (_updateMessage != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _updateMessage!,
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  if (_latestRelease != null &&
                      _latestRelease!.isNewer &&
                      _latestRelease!.notes.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      _latestRelease!.notes,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: 'Плаваючий оверлей плеєра',
              icon: Icons.picture_in_picture_alt_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Компактна перетягувана панель поверх інших додатків (керування Play/Pause, Далі, Назад, прогрес).',
                    style: TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ValueListenableBuilder<String>(
                    valueListenable: controller.floatingOverlayStyleNotifier,
                    builder: (_, style, _) => Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: const Center(child: Text('Картка')),
                            selected: style == 'card',
                            showCheckmark: false,
                            selectedColor: AppTheme.accentColor,
                            backgroundColor: AppTheme.elevatedColor,
                            labelStyle: TextStyle(
                              color: style == 'card'
                                  ? AppTheme.bgColor
                                  : AppTheme.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                            onSelected: (_) =>
                                controller.setFloatingOverlayStyle('card'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ChoiceChip(
                            label: const Center(child: Text('Міні-пігулка')),
                            selected: style == 'pill',
                            showCheckmark: false,
                            selectedColor: AppTheme.accentColor,
                            backgroundColor: AppTheme.elevatedColor,
                            labelStyle: TextStyle(
                              color: style == 'pill'
                                  ? AppTheme.bgColor
                                  : AppTheme.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                            onSelected: (_) =>
                                controller.setFloatingOverlayStyle('pill'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  ValueListenableBuilder<bool>(
                    valueListenable: controller.floatingOverlayRunningNotifier,
                    builder: (_, running, _) => SizedBox(
                      width: double.infinity,
                      height: 42,
                      child: FilledButton.icon(
                        onPressed: () => controller.toggleFloatingOverlay(),
                        style: FilledButton.styleFrom(
                          backgroundColor: running
                              ? AppTheme.dangerColor
                              : AppTheme.accentColor,
                          foregroundColor: running
                              ? AppTheme.textPrimary
                              : AppTheme.bgColor,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        icon: Icon(
                          running
                              ? Icons.close_rounded
                              : Icons.layers_outlined,
                          size: 18,
                        ),
                        label: Text(
                          running ? 'Сховати оверлей' : 'Увімкнути оверлей',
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
            const SizedBox(height: 12),
            _SectionCard(
              title: 'Відгуки та ідеї (GitHub)',
              icon: Icons.rate_review_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    children: FeedbackCategory.values.map((cat) {
                      final sel = _fbCategory == cat;
                      return ChoiceChip(
                        label: Text(cat.displayTitle),
                        selected: sel,
                        showCheckmark: false,
                        selectedColor: AppTheme.accentColor,
                        backgroundColor: AppTheme.elevatedColor,
                        labelStyle: TextStyle(
                          color: sel ? AppTheme.bgColor : AppTheme.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                        onSelected: (_) => setState(() => _fbCategory = cat),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Text(
                        'Оцінка: ',
                        style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                      ...List.generate(5, (i) {
                        final idx = i + 1;
                        return IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 30,
                            minHeight: 30,
                          ),
                          onPressed: () => setState(() => _fbRating = idx),
                          icon: Icon(
                            idx <= _fbRating
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            color: idx <= _fbRating
                                ? AppTheme.accentColor
                                : AppTheme.textSecondary,
                            size: 22,
                          ),
                        );
                      }),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _feedbackCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText:
                          'Опишіть враження, знайдений баг або що додати...',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _submitFeedback,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.accentColor,
                            foregroundColor: AppTheme.bgColor,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                          icon: const Icon(Icons.send_rounded, size: 17),
                          label: const Text(
                            'Надіслати у GitHub',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Відкрити всі відгуки',
                        onPressed: () => controller
                            .openExternalUrl(FeedbackService.issuesUrl),
                        icon: const Icon(
                          Icons.open_in_new_rounded,
                          color: AppTheme.accentColor,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                  if (_fbHistory.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Останній відправлений: «${_fbHistory.first.message}»',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: s.languageLabel,
              icon: Icons.language_rounded,
              child: Row(
                children: AppLocale.values.map((loc) {
                  final selected = settings.locale == loc;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: loc == AppLocale.values.last ? 0 : 8,
                      ),
                      child: ChoiceChip(
                        label: Center(
                          child: Text(
                            loc.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: selected
                                  ? AppTheme.bgColor
                                  : AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        selected: selected,
                        showCheckmark: false,
                        backgroundColor: AppTheme.elevatedColor,
                        selectedColor: AppTheme.accentColor,
                        side: BorderSide(
                          color: selected
                              ? AppTheme.accentColor
                              : AppTheme.borderColor,
                        ),
                        onSelected: (_) => controller.setLocale(loc),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: s.audioQualityTitle,
              icon: Icons.high_quality_outlined,
              child: Column(
                children: [
                  _QualityOptionTile(
                    title: s.quality64Title,
                    subtitle: s.quality64Subtitle,
                    selected: settings.quality == AudioQualityPreset.economy64,
                    onTap: () =>
                        controller.setQuality(AudioQualityPreset.economy64),
                  ),
                  const SizedBox(height: 8),
                  _QualityOptionTile(
                    title: s.quality160Title,
                    subtitle: s.quality160Subtitle,
                    selected: settings.quality == AudioQualityPreset.high160,
                    onTap: () =>
                        controller.setQuality(AudioQualityPreset.high160),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: s.storageSectionTitle,
              icon: Icons.sd_storage_outlined,
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      s.autoCacheTitle,
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      s.autoCacheSubtitle,
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    value: settings.autoCache,
                    onChanged: controller.setAutoCache,
                  ),
                  const Divider(height: 22),
                  ValueListenableBuilder<int>(
                    valueListenable: controller.cacheSizeBytesNotifier,
                    builder: (context, bytes, _) {
                      return Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.cacheSizeLabel,
                                  style: const TextStyle(
                                    color: AppTheme.textSecondary,
                                    fontSize: 12.5,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  CacheService.formatBytes(bytes),
                                  style: const TextStyle(
                                    color: AppTheme.textPrimary,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: bytes > 0
                                ? controller.clearAllCache
                                : null,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.dangerColor,
                              side: BorderSide(
                                color: bytes > 0
                                    ? AppTheme.dangerColor.withAlpha(150)
                                    : AppTheme.borderColor,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: const Icon(
                              Icons.cleaning_services_outlined,
                              size: 17,
                            ),
                            label: Text(
                              s.clearCacheButton,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SectionCard(
              title: s.aboutSectionTitle,
              icon: Icons.info_outline_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.appVersionLabel,
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        'SoundFlow $_appVersion (arm64-v8a)',
                        style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.extractorEngineLabel,
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: ValueListenableBuilder<String>(
                          valueListenable: controller.extractorEngineNotifier,
                          builder: (context, engine, _) {
                            return Text(
                              engine,
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                color: AppTheme.accentColor,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    s.supportedPlatformsHint,
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ValueListenableBuilder<bool>(
                    valueListenable: controller.isUpdatingEngineNotifier,
                    builder: (context, updating, _) {
                      return SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: OutlinedButton.icon(
                          onPressed:
                              updating ? null : controller.updateDownloadEngine,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.accentColor,
                            side: const BorderSide(
                              color: AppTheme.accentColor,
                              width: 1.1,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                          icon: updating
                              ? const SizedBox(
                                  width: 17,
                                  height: 17,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppTheme.accentColor,
                                  ),
                                )
                              : const Icon(
                                  Icons.system_update_alt_rounded,
                                  size: 18,
                                ),
                          label: Text(
                            updating ? s.updatingEngine : s.updateEngineButton,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surfaceColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: AppTheme.accentColor, size: 19),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

class _QualityOptionTile extends StatelessWidget {
  const _QualityOptionTile({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppTheme.accentColor.withAlpha(18) : AppTheme.bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppTheme.accentColor : AppTheme.borderColor,
            width: selected ? 1.2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: selected ? AppTheme.accentColor : AppTheme.textSecondary,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
