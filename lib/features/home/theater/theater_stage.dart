import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_theme.dart';
import '../../../core/media/cover_image_provider.dart';
import 'stage_painters.dart';
import 'theater_item.dart';
import 'theater_poster_card.dart';

class TheaterStage extends StatefulWidget {
  const TheaterStage({
    super.key,
    required this.items,
    required this.onItemSelected,
    this.stageTopInset,
    this.autoplayInterval = const Duration(seconds: 5),
    this.autoplayEnabled = true,
  });
  final List<TheaterItem> items;
  final ValueChanged<TheaterItem> onItemSelected;
  final double? stageTopInset;
  final Duration autoplayInterval;
  final bool autoplayEnabled;
  @override
  State<TheaterStage> createState() => _TheaterStageState();
}

class _TheaterStageState extends State<TheaterStage>
    with WidgetsBindingObserver {
  final _focus = FocusNode(debugLabel: 'Theater carousel');
  final _preloaded = <String>{};
  Timer? _timer;
  int _active = 0;
  bool _reduce = false, _hover = false, _focused = false, _dragging = false;
  bool _foreground = true;
  double _drag = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    _resetTimer();
    _precacheNearby();
  }

  @override
  void didUpdateWidget(TheaterStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldId = oldWidget.items.isEmpty
        ? null
        : oldWidget.items[_active.clamp(0, oldWidget.items.length - 1)].id;
    final retained = widget.items.indexWhere((item) => item.id == oldId);
    _active = retained < 0 ? 0 : retained;
    _resetTimer();
    _precacheNearby();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _resetTimer();
  }

  void _resetTimer() {
    _timer?.cancel();
    if (!mounted ||
        _reduce ||
        !_foreground ||
        _hover ||
        _focused ||
        _dragging ||
        !widget.autoplayEnabled ||
        widget.items.length < 2 ||
        widget.autoplayInterval <= Duration.zero) {
      return;
    }
    _timer = Timer(widget.autoplayInterval, () => _select(_active + 1));
  }

  void _precacheNearby() {
    if (widget.items.isEmpty) return;
    final desktop = MediaQuery.sizeOf(context).width >= 768;
    for (var delta = 0; delta <= (desktop ? 3 : 2); delta++) {
      for (final sign in delta == 0 ? [1] : [1, -1]) {
        final item =
            widget.items[(_active + delta * sign) % widget.items.length];
        final path = item.posterAssetPath;
        if (path != null && _preloaded.add(path)) {
          precacheImage(
            coverImageProvider(path),
            context,
            onError: (_, stack) {},
          );
        }
      }
    }
  }

  void _select(int index) {
    if (widget.items.isEmpty) return;
    final next = index % widget.items.length;
    if (next != _active) {
      setState(() => _active = next);
      _precacheNearby();
    }
    _resetTimer();
  }

  void _open() {
    if (widget.items.isEmpty ||
        _dragging ||
        widget.items[_active].placeholder) {
      return;
    }
    _resetTimer();
    widget.onItemSelected(widget.items[_active]);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final item = widget.items[_active];
    final canChange = widget.items.length > 1;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = width >= 1024
            ? 600.0
            : width >= 768
            ? 520.0
            : (MediaQuery.sizeOf(context).height * .42).clamp(360.0, 460.0);
        final screenWidth = math.min(width - 48, 820.0);
        final screenTop = (widget.stageTopInset ?? 68) + 16;
        final screenHeight = math.min(
          height - screenTop - 76,
          screenWidth * .64,
        );
        final screen = Rect.fromLTWH(
          (width - screenWidth) / 2,
          screenTop,
          screenWidth,
          screenHeight,
        );

        return Semantics(
          label: 'Кино театр',
          value: item.title,
          container: true,
          child: Focus(
            focusNode: _focus,
            onFocusChange: (value) {
              setState(() => _focused = value);
              _resetTimer();
            },
            onKeyEvent: (_, event) {
              if (event is! KeyDownEvent) return KeyEventResult.ignored;
              if (canChange &&
                  event.logicalKey == LogicalKeyboardKey.arrowLeft) {
                _select(_active - 1);
                return KeyEventResult.handled;
              }
              if (canChange &&
                  event.logicalKey == LogicalKeyboardKey.arrowRight) {
                _select(_active + 1);
                return KeyEventResult.handled;
              }
              // Focused buttons handle their own activation.
              if (_focus.hasPrimaryFocus &&
                  (event.logicalKey == LogicalKeyboardKey.enter ||
                      event.logicalKey == LogicalKeyboardKey.space)) {
                _open();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: MouseRegion(
              onEnter: (_) {
                _hover = true;
                _resetTimer();
              },
              onExit: (_) {
                _hover = false;
                _resetTimer();
              },
              child: SizedBox(
                key: const ValueKey('theater-stage'),
                width: width,
                height: height,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: CinemaAuditoriumPainter(screen: screen),
                        ),
                      ),
                    ),
                    Positioned.fromRect(
                      rect: screen,
                      child: GestureDetector(
                        onHorizontalDragStart: canChange
                            ? (_) {
                                _drag = 0;
                                _dragging = true;
                                _resetTimer();
                              }
                            : null,
                        onHorizontalDragUpdate: canChange
                            ? (details) => _drag += details.delta.dx
                            : null,
                        onHorizontalDragCancel: canChange ? _resetDrag : null,
                        onHorizontalDragEnd: canChange
                            ? (details) {
                                final power =
                                    _drag.abs() *
                                    details.velocity.pixelsPerSecond.dx;
                                if (_drag < -48 || power < -10000) {
                                  _select(_active + 1);
                                } else if (_drag > 48 || power > 10000) {
                                  _select(_active - 1);
                                }
                                _resetDrag();
                              }
                            : null,
                        child: Stack(
                          key: ValueKey('poster-$_active'),
                          fit: StackFit.expand,
                          children: [
                            TheaterPosterCard(item: item),
                            Semantics(
                              button: !item.placeholder,
                              label: item.placeholder ? null : item.title,
                              hint: item.placeholder ? null : 'Цувралыг нээх',
                              child: Material(
                                type: MaterialType.transparency,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(7),
                                  onTap: item.placeholder ? null : _open,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (canChange)
                      Positioned(
                        left: 8,
                        right: 8,
                        bottom: 5,
                        child: Center(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: const Color(0xEF1D121B),
                              border: Border.all(
                                color: const Color(0x555F3A47),
                              ),
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _arrow(false),
                                  Flexible(child: _indicators()),
                                  _arrow(true),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_focused)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: AppColors.goldLight,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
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

  void _resetDrag() {
    _drag = 0;
    _dragging = false;
    _resetTimer();
  }

  /// Dots for a short line-up; a whole library gets a counter that fits one row.
  static const _maxDots = 8;

  Widget _indicators() => widget.items.length > _maxDots
      ? Semantics(
          liveRegion: true,
          label: '${widget.items.length}-ээс ${_active + 1}-р бүтээл',
          child: ExcludeSemantics(
            child: Padding(
              key: const ValueKey('theater-counter'),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                '${_active + 1} / ${widget.items.length}',
                maxLines: 1,
                style: const TextStyle(
                  color: AppColors.goldLight,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        )
      : _dots();

  Widget _dots() => Wrap(
    alignment: WrapAlignment.center,
    children: [
      for (var i = 0; i < widget.items.length; i++)
        Semantics(
          button: true,
          selected: i == _active,
          label: '${i + 1}-р гаргалт руу очих',
          child: InkWell(
            key: ValueKey('indicator-$i'),
            borderRadius: BorderRadius.circular(20),
            onTap: () => _select(i),
            child: SizedBox(
              width: 24,
              height: 36,
              child: Center(
                child: AnimatedContainer(
                  duration: Duration(milliseconds: _reduce ? 0 : 500),
                  width: i == _active ? 20 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: i == _active
                        ? AppColors.gold
                        : Colors.white.withValues(alpha: .4),
                    boxShadow: i == _active
                        ? [
                            BoxShadow(
                              color: AppColors.gold.withValues(alpha: .6),
                              blurRadius: 12,
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  Widget _arrow(bool next) => IconButton(
    tooltip: next ? 'Дараагийн гаргалт' : 'Өмнөх гаргалт',
    onPressed: () => _select(_active + (next ? 1 : -1)),
    style: IconButton.styleFrom(
      foregroundColor: AppColors.text,
      minimumSize: const Size(44, 44),
    ),
    icon: Icon(next ? Icons.chevron_right : Icons.chevron_left, size: 20),
  );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _focus.dispose();
    super.dispose();
  }
}
