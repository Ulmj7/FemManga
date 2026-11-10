import 'package:flutter/material.dart';

import '../theme/manga_detail_theme.dart';
import 'reader_auto_scroll.dart';

class ReaderScrollSpeedSheet extends StatefulWidget {
  const ReaderScrollSpeedSheet({
    super.key,
    required this.palette,
    required this.initialSpeed,
    required this.onChanged,
  });
  final MangaDetailPalette palette;
  final double initialSpeed;
  final ValueChanged<double> onChanged;
  @override
  State<ReaderScrollSpeedSheet> createState() => _ReaderScrollSpeedSheetState();
}

class _ReaderScrollSpeedSheetState extends State<ReaderScrollSpeedSheet> {
  late double speed = ReaderAutoScroll.normalizeSpeed(widget.initialSpeed);
  void _select(double value) {
    setState(() => speed = value);
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 280,
        maxHeight: MediaQuery.sizeOf(context).height * .8,
      ),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(
                    'Гүйлгэх хурд',
                    style: TextStyle(
                      color: p.surfaceForeground,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${speed.round()} px/s',
                    key: const ValueKey('reader-scroll-speed-value'),
                    style: TextStyle(
                      color: p.surfaceForeground.withValues(alpha: .65),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 48,
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: p.accent,
                    inactiveTrackColor: p.surfaceForeground.withValues(
                      alpha: .12,
                    ),
                    thumbColor: p.surfaceForeground,
                    overlayColor: p.accent.withValues(alpha: .12),
                    trackHeight: 3,
                    tickMarkShape: SliderTickMarkShape.noTickMark,
                    activeTickMarkColor: Colors.transparent,
                    inactiveTickMarkColor: Colors.transparent,
                  ),
                  child: Slider(
                    key: const ValueKey('reader-scroll-speed-slider'),
                    value: speed,
                    min: ReaderAutoScroll.minSpeed,
                    max: ReaderAutoScroll.maxSpeed,
                    divisions: 46,
                    label: '${speed.round()} px/s',
                    semanticFormatterCallback: (value) =>
                        '${value.round()} пиксел секундэд',
                    onChanged: _select,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
