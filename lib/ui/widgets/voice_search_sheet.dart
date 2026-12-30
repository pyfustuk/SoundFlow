import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../services/native_bridge_service.dart';
import '../../services/soundflow_controller.dart';
import '../../services/voice_command_service.dart';
import '../../theme/app_theme.dart';

Future<ParsedVoiceCommand?> showVoiceSearchSheet(
  BuildContext context,
  SoundFlowController controller,
) {
  return showModalBottomSheet<ParsedVoiceCommand?>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.surfaceColor,
    builder: (_) => _VoiceSearchSheet(controller: controller),
  );
}

class _VoiceSearchSheet extends StatefulWidget {
  const _VoiceSearchSheet({required this.controller});

  final SoundFlowController controller;

  @override
  State<_VoiceSearchSheet> createState() => _VoiceSearchSheetState();
}

class _VoiceSearchSheetState extends State<_VoiceSearchSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  StreamSubscription<VoiceEvent>? _voiceSub;
  String _transcript = '';
  String? _errorMessage;
  bool _isListening = true;
  bool _isProcessing = false;
  double _rmsLevel = 0.2;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _startListening();
  }

  Future<void> _startListening() async {
    setState(() {
      _transcript = '';
      _errorMessage = null;
      _isListening = true;
      _isProcessing = false;
      _rmsLevel = 0.25;
    });

    await _voiceSub?.cancel();
    _voiceSub = widget.controller.voiceEventStream.listen(_onVoiceEvent);
    final started = await widget.controller.startVoiceListening();
    if (!started && mounted) {
      setState(() {
        _isListening = false;
        _errorMessage = widget.controller.strings.voiceUnavailable;
      });
    }
  }

  Future<void> _onVoiceEvent(VoiceEvent event) async {
    if (!mounted) return;
    final s = widget.controller.strings;
    switch (event.type) {
      case 'ready':
        setState(() => _isListening = true);
        break;
      case 'rms':
        setState(() => _rmsLevel = event.level.clamp(0.1, 1.0));
        break;
      case 'partial':
        setState(() => _transcript = event.text);
        break;
      case 'processing':
        setState(() {
          _isListening = false;
          _isProcessing = true;
        });
        break;
      case 'result':
        setState(() {
          _transcript = event.text;
          _isListening = false;
          _isProcessing = true;
        });
        final parsed = await widget.controller.executeVoiceCommand(event.text);
        if (mounted) {
          Navigator.of(context).pop(parsed);
        }
        break;
      case 'error':
        if (event.message == 'cancelled') {
          if (mounted) Navigator.of(context).pop();
          return;
        }
        final err = switch (event.message) {
          'permission_denied' => s.voicePermissionError,
          'unavailable' => s.voiceUnavailable,
          _ => s.voiceNoMatch,
        };
        setState(() {
          _isListening = false;
          _isProcessing = false;
          _errorMessage = err;
        });
        break;
    }
  }

  @override
  void dispose() {
    _voiceSub?.cancel();
    widget.controller.stopVoiceListening();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(widget.controller.settingsNotifier.value.locale);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.borderColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 22),
            AnimatedBuilder(
              animation: _pulseCtrl,
              builder: (context, _) {
                final t = _pulseCtrl.value;
                return SizedBox(
                  height: 64,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(7, (i) {
                      final phase = sin((t * pi) + i * 0.7).abs();
                      final factor = _isListening
                          ? (0.28 + 0.72 * ((_rmsLevel + phase) / 2))
                          : (_isProcessing ? 0.45 : 0.18);
                      final barH = (14 + 44 * factor).clamp(12.0, 58.0);
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 110),
                        width: 5,
                        height: barH,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: _errorMessage != null
                              ? AppTheme.textSecondary.withAlpha(110)
                              : AppTheme.accentColor,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                );
              },
            ),
            const SizedBox(height: 18),
            Text(
              _errorMessage != null
                  ? _errorMessage!
                  : (_isProcessing
                      ? s.voiceProcessingTitle
                      : s.voiceListeningTitle),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _errorMessage != null
                    ? AppTheme.dangerColor
                    : AppTheme.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: AppTheme.bgColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Text(
                _transcript.isNotEmpty ? '«$_transcript»' : s.voiceHint,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _transcript.isNotEmpty
                      ? AppTheme.textPrimary
                      : AppTheme.textSecondary,
                  fontSize: _transcript.isNotEmpty ? 15 : 13,
                  fontWeight: _transcript.isNotEmpty
                      ? FontWeight.w600
                      : FontWeight.w400,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: () {
                    widget.controller.stopVoiceListening();
                    Navigator.of(context).pop();
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.textSecondary,
                    side: const BorderSide(color: AppTheme.borderColor),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 11,
                    ),
                  ),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: Text(s.cancel),
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    onPressed: _startListening,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.accentColor,
                      foregroundColor: AppTheme.bgColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 11,
                      ),
                    ),
                    icon: const Icon(Icons.mic_rounded, size: 18),
                    label: Text(
                      s.retry,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
