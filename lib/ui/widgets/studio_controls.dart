import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// Sleek rounded capsule progress/seek bar with smooth touch expansion,
/// champagne-to-gold gradient fill, subtle vertical pill indicator, and
/// floating timestamp tooltip while scrubbing.
class StudioSeekBar extends StatefulWidget {
  const StudioSeekBar({
    super.key,
    required this.position,
    required this.duration,
    required this.formatTime,
    required this.onSeek,
    this.bufferedPosition,
  });

  final Duration position;
  final Duration duration;
  final Duration? bufferedPosition;
  final String Function(Duration) formatTime;
  final ValueChanged<Duration> onSeek;

  @override
  State<StudioSeekBar> createState() => _StudioSeekBarState();
}

class _StudioSeekBarState extends State<StudioSeekBar> {
  bool _dragging = false;
  double _dragFraction = 0.0;

  double _fractionFromOffset(double dx, double width) {
    if (width <= 0) return 0.0;
    return (dx / width).clamp(0.0, 1.0);
  }

  void _commitSeek(double fraction) {
    final totalMs = widget.duration.inMilliseconds;
    if (totalMs <= 0) return;
    widget.onSeek(Duration(milliseconds: (fraction * totalMs).round()));
  }

  @override
  Widget build(BuildContext context) {
    final totalMs = widget.duration.inMilliseconds;
    final liveFraction = totalMs > 0
        ? (widget.position.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : 0.0;
    final bufFraction = (totalMs > 0 && widget.bufferedPosition != null)
        ? (widget.bufferedPosition!.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : 0.0;
    final fraction = _dragging ? _dragFraction : liveFraction;
    final trackH = _dragging ? 8.0 : 5.5;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final handleX = (w * fraction).clamp(0.0, w);
        final previewDur = Duration(
          milliseconds: totalMs > 0 ? (_dragFraction * totalMs).round() : 0,
        );

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            if (totalMs <= 0) return;
            _commitSeek(_fractionFromOffset(d.localPosition.dx, w));
          },
          onHorizontalDragStart: (d) {
            if (totalMs <= 0) return;
            setState(() {
              _dragging = true;
              _dragFraction = _fractionFromOffset(d.localPosition.dx, w);
            });
          },
          onHorizontalDragUpdate: (d) {
            if (!_dragging) return;
            setState(() {
              _dragFraction = _fractionFromOffset(d.localPosition.dx, w);
            });
          },
          onHorizontalDragEnd: (_) {
            if (!_dragging) return;
            final f = _dragFraction;
            setState(() => _dragging = false);
            _commitSeek(f);
          },
          onHorizontalDragCancel: () {
            if (_dragging) setState(() => _dragging = false);
          },
          child: SizedBox(
            height: 30,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.centerLeft,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  curve: Curves.easeOutCubic,
                  width: w,
                  height: trackH,
                  decoration: BoxDecoration(
                    color: AppTheme.elevatedColor,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      if (bufFraction > 0)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: (w * bufFraction).clamp(0.0, w),
                          height: trackH,
                          decoration: BoxDecoration(
                            color: AppTheme.textSecondary.withAlpha(42),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      AnimatedContainer(
                        duration: Duration(milliseconds: _dragging ? 0 : 120),
                        width: (w * fraction).clamp(0.0, w),
                        height: trackH,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(99),
                          gradient: const LinearGradient(
                            colors: [
                              Color(0xFFC98B20),
                              AppTheme.accentColor,
                              Color(0xFFF6D48A),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (totalMs > 0)
                  AnimatedPositioned(
                    duration: Duration(milliseconds: _dragging ? 0 : 120),
                    left: (handleX - (_dragging ? 5.0 : 3.5))
                        .clamp(0.0, (w - (_dragging ? 10.0 : 7.0)).clamp(0.0, w)),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      curve: Curves.easeOutCubic,
                      width: _dragging ? 10 : 7,
                      height: _dragging ? 20 : 13,
                      decoration: BoxDecoration(
                        color: AppTheme.textPrimary,
                        borderRadius: BorderRadius.circular(99),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.accentColor
                                .withAlpha(_dragging ? 140 : 60),
                            blurRadius: _dragging ? 10 : 4,
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_dragging && totalMs > 0)
                  Positioned(
                    left: (handleX - 27).clamp(0.0, (w - 54).clamp(0.0, w)),
                    top: -28,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 100),
                      opacity: _dragging ? 1.0 : 0.0,
                      child: Container(
                        width: 54,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.elevatedColor,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: AppTheme.accentColor.withAlpha(140),
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x66000000),
                              blurRadius: 8,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Text(
                          widget.formatTime(previewDur),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Subtle animated 3-bar studio equalizer showing active playback.
class StudioEqualizerBars extends StatefulWidget {
  const StudioEqualizerBars({
    super.key,
    required this.isPlaying,
    this.color = AppTheme.accentColor,
    this.size = 16,
  });

  final bool isPlaying;
  final Color color;
  final double size;

  @override
  State<StudioEqualizerBars> createState() => _StudioEqualizerBarsState();
}

class _StudioEqualizerBarsState extends State<StudioEqualizerBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 780),
    );
    if (widget.isPlaying) {
      _ctrl.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant StudioEqualizerBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying && !_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    } else if (!widget.isPlaying && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final barW = (s * 0.21).clamp(2.2, 4.0);
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = widget.isPlaying ? _ctrl.value : 0.15;
        final h1 = s * (0.28 + 0.65 * t);
        final h2 = s * (0.92 - 0.58 * t);
        final h3 = s * (0.42 + 0.52 * ((t + 0.35) % 1.0));

        Widget bar(double h) => Container(
              width: barW,
              height: h.clamp(3.0, s),
              decoration: BoxDecoration(
                color: widget.color,
                borderRadius: BorderRadius.circular(99),
              ),
            );

        return SizedBox(
          width: s,
          height: s,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [bar(h1), bar(h2), bar(h3)],
          ),
        );
      },
    );
  }
}
