import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../catalog.dart';
import '../comments/comment_models.dart';
import '../comments/comment_sheet.dart';
import '../comments/comments_service.dart';
import '../theme/manga_detail_theme.dart';
import '../widgets/comment_skin_background.dart';

class ReaderCoverComment {
  const ReaderCoverComment(
    this.text, {
    this.spoiler = false,
    this.author,
    this.avatarPath,
    this.id,
  });
  final String text;
  final bool spoiler;
  final String? author, avatarPath, id;
}

int _commentHash(ReaderCoverComment comment) {
  var index = 0;
  for (final unit
      in (comment.id ?? '${comment.author ?? ''}:${comment.text}').codeUnits) {
    index = (index * 31 + unit) % 997;
  }
  return index;
}

String _commentIdentity(ReaderCoverComment comment) =>
    comment.id ?? '${comment.author}:${comment.text}:${comment.avatarPath}';

const _coverCommentColours = [
  [Color(0xD9657EA5), Color(0xC87788AA), Color(0xB38E92B1)],
  [Color(0xD35D9098), Color(0xC4709CA1), Color(0xB385ACAE)],
  [Color(0xD87970A1), Color(0xC58C80AF), Color(0xB39C91BB)],
  [Color(0xD6A06C86), Color(0xC7B37F98), Color(0xB5C294AB)],
  [Color(0xD69F855D), Color(0xC7B29973), Color(0xB5C3AB8B)],
  [Color(0xD6699181), Color(0xC57FA594), Color(0xB395B7A7)],
];

class _CoverCommentAppearance {
  const _CoverCommentAppearance(this.colour, this.skin);
  const _CoverCommentAppearance.plain() : colour = -1, skin = 0;

  final int colour, skin;
  bool get highlighted => colour >= 0;
  List<Color> get colours => _coverCommentColours[colour];
}

const _coverCommentHighlights = [
  _CoverCommentAppearance(3, 1),
  _CoverCommentAppearance(0, 0),
  _CoverCommentAppearance(2, 2),
  _CoverCommentAppearance(1, 0),
  _CoverCommentAppearance(0, 4),
  _CoverCommentAppearance(2, 0),
  _CoverCommentAppearance(5, 6),
  _CoverCommentAppearance(3, 0),
  _CoverCommentAppearance(0, 7),
  _CoverCommentAppearance(4, 0),
  _CoverCommentAppearance(3, 10),
  _CoverCommentAppearance(5, 0),
  _CoverCommentAppearance(2, 11),
  _CoverCommentAppearance(1, 12),
];

Color readerCoverCommentAccent(ReaderCoverComment comment) =>
    _coverCommentColours[_commentHash(comment) % _coverCommentColours.length]
        .last;

Color readerCoverCommentFill(ReaderCoverComment comment) =>
    _coverCommentColours[_commentHash(comment) % _coverCommentColours.length]
        .first;

// Image-relative centres from the mobile cover, independent of screen size.
const _coverCommentPositions = [
  Offset(.575000, .357000),
  Offset(.770312, .261000),
  Offset(.882031, .109000),
  Offset(.596875, .388000),
  Offset(.668750, .271000),
  Offset(.795312, .073000),
  Offset(.817187, .079000),
  Offset(.542188, .729000),
  Offset(.242969, .595000),
  Offset(.420312, .841000),
  Offset(.460938, .483000),
  Offset(.527344, .314000),
  Offset(.735156, .434000),
  Offset(.502344, .253000),
  Offset(.467187, .334000),
  Offset(.825000, .207000),
  Offset(.840580, .554461),
  Offset(.105469, .395000),
  Offset(.509375, .104000),
  Offset(.477344, .428000),
  Offset(.683594, .420000),
  Offset(.691406, .428000),
  Offset(.785937, .930000),
  Offset(.510938, .090000),
  Offset(.298438, .169000),
  Offset(.315625, .492000),
  Offset(.520312, .479000),
  Offset(.470313, .098000),
  Offset(.521094, .440000),
  Offset(.632045, .064928),
  Offset(.677344, .598000),
  Offset(.825781, .534000),
];

/// Chapter comments take priority; otherwise use existing manga comments only.
List<ReaderCoverComment> readerCoverCommentsFor(
  MangaDetailData manga,
  ChapterSummary chapter,
) {
  final chapterLabel = RegExp(
    r'^(?:Бүлэг\s+(\d+(?:\.\d+)?)|(\d+(?:\.\d+)?)\s*-\s*р\s+бүлэг)$',
    caseSensitive: false,
  );
  bool belongsToChapter(MangaCommentSummary comment) {
    final match = chapterLabel.firstMatch(comment.chapterLabel?.trim() ?? '');
    return num.tryParse(match?.group(1) ?? match?.group(2) ?? '') ==
        chapter.number;
  }

  ReaderCoverComment summary(MangaCommentSummary comment) => ReaderCoverComment(
    comment.text,
    id: 'manga:${manga.id}:${comment.author}:${comment.createdAt.millisecondsSinceEpoch}',
    author: comment.author,
    avatarPath: switch (comment.author) {
      'Саруул' => 'assets/images/comments/saruul.jpg',
      'Номин' => 'assets/images/comments/nomin.jpg',
      'Ану' => 'assets/images/comments/anu.jpg',
      _ => null,
    },
  );
  ReaderCoverComment local(LocalComment comment) => ReaderCoverComment(
    comment.text,
    id: CommentSession.idFor(comment),
    spoiler: comment.spoiler,
    author: comment.author,
    avatarPath: comment.avatarPath,
  );
  final chapterComments = <ReaderCoverComment>[
    for (final comment in manga.comments)
      if (belongsToChapter(comment)) summary(comment),
    for (final comment
        in CommentSession.threads['chapter:${chapter.id}'] ??
            const <LocalComment>[])
      local(comment),
  ].where((comment) => comment.text.trim().isNotEmpty).toList();
  if (chapterComments.isNotEmpty) return chapterComments;
  return [
    for (final comment in manga.comments) summary(comment),
    for (final comment
        in CommentSession.threads['manga:${manga.id}'] ??
            const <LocalComment>[])
      local(comment),
  ].where((comment) => comment.text.trim().isNotEmpty).toList();
}

/// Cover notes from server comments: the chapter's own top-level comments,
/// else the series'. Deleted and empty comments are never shown, and nothing is
/// invented while a thread is still loading.
List<ReaderCoverComment> readerLiveCoverComments(
  CommentsService comments,
  ChapterSummary chapter,
  String seriesId,
) {
  List<ReaderCoverComment> notes(CommentThread? thread) => [
    if (thread != null)
      for (final comment in thread.comments)
        if (!comment.isDeleted && comment.content.trim().isNotEmpty)
          ReaderCoverComment(
            comment.content,
            id: comment.id,
            author: comment.author.name,
            avatarPath: comment.author.avatar,
          ),
  ];
  final own = notes(comments.peek(CommentTarget.episode(chapter.id)));
  return own.isNotEmpty
      ? own
      : notes(comments.peek(CommentTarget.series(seriesId)));
}

class _CoverBubble {
  _CoverBubble(this.comment, this.position, this.serial, this.appearance);
  ReaderCoverComment comment;
  Offset position;
  final int serial;
  final _CoverCommentAppearance appearance;
  bool entering = true, hiding = false;
}

/// Only schedules bubbles while this cover is visible on the current route.
class ReaderCoverComments extends StatefulWidget {
  const ReaderCoverComments({
    super.key,
    required this.comments,
    required this.palette,
    this.enabled = true,
    this.scrollController,
  });
  final List<ReaderCoverComment> comments;
  final MangaDetailPalette palette;
  final bool enabled;
  final ScrollController? scrollController;

  @override
  State<ReaderCoverComments> createState() => _ReaderCoverCommentsState();
}

class _ReaderCoverCommentsState extends State<ReaderCoverComments>
    with WidgetsBindingObserver {
  static const _mountDelay = Duration(milliseconds: 300);
  static const _enter = Duration(milliseconds: 300);
  static const _exit = Duration(milliseconds: 300);
  static const _popCurve = Cubic(.175, .885, .32, 1.275);
  static const _popExtent = 1.1;
  static const _edgeInset = 8.0;
  static const _bottomInset = 16.0;
  final _boundsKey = GlobalKey();
  final _visible = <_CoverBubble>[];
  final _timers = <Timer>[];
  final _random = math.Random();
  final _sizes = <String, Size>{};
  final _textInsets = <String, EdgeInsets>{};
  Timer? _arrival;
  bool _running = false, _visibleCover = false, _syncScheduled = false;
  bool _currentRoute = true, _tickerEnabled = true, _reduced = false;
  int _next = 0, _serial = 0, _capacity = 0, _nextPosition = 0;
  Size _coverSize = Size.zero;
  double _bubbleWidth = 0;
  TextStyle _commentTextStyle = const TextStyle();

  // Mobile playback staggers mounts by 400 + 300 * Math.random() milliseconds.
  Duration get _cadence =>
      Duration(microseconds: 400000 + _random.nextInt(300000));

  Duration _stay(ReaderCoverComment comment) =>
      Duration(milliseconds: _commentHash(comment) % 5 == 0 ? 3000 : 2000);

  List<ReaderCoverComment> get _source => {
    for (final comment in widget.comments)
      if (comment.text.trim().isNotEmpty) _commentIdentity(comment): comment,
  }.values.toList();

  _CoverCommentAppearance get _nextAppearance => _serial % 3 == 0
      ? _coverCommentHighlights[(_serial ~/ 3) % _coverCommentHighlights.length]
      : const _CoverCommentAppearance.plain();

  String _signature(List<ReaderCoverComment> comments) => comments
      .map(
        (comment) =>
            '${comment.id}:${comment.spoiler}:${comment.text}:${comment.author}:${comment.avatarPath}',
      )
      .join('\u0001');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.scrollController?.addListener(_scheduleSync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _currentRoute = ModalRoute.isCurrentOf(context) != false;
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    if (!_currentRoute || !_tickerEnabled) {
      _visibleCover = false;
      _cancel();
    } else if (_reduced) {
      _cancel();
    }
    _scheduleSync();
  }

  @override
  void didUpdateWidget(covariant ReaderCoverComments oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController?.removeListener(_scheduleSync);
      widget.scrollController?.addListener(_scheduleSync);
    }
    if (_signature(oldWidget.comments) != _signature(widget.comments)) {
      // Keep active timers and positions; edits update text, deletes remove it now.
      final byId = {
        for (final comment in _source) _commentIdentity(comment): comment,
      };
      _visible.removeWhere((bubble) {
        final updated = byId[_commentIdentity(bubble.comment)];
        if (updated == null) return true;
        bubble.comment = updated;
        return false;
      });
      if (_source.isEmpty) _cancel();
    }
    if (!widget.enabled) {
      _visibleCover = false;
      _cancel();
    }
    _scheduleSync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    if (state != AppLifecycleState.resumed) {
      // Paused apps may not deliver a frame, so don't defer timer cancellation.
      setState(() {
        _visibleCover = false;
        _cancel();
      });
    } else {
      _scheduleSync();
    }
  }

  @override
  void didChangeMetrics() => _scheduleSync();

  void _scheduleSync() {
    if (!mounted || _syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      if (mounted) _syncVisibility();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _syncVisibility() {
    final box = _boundsKey.currentContext?.findRenderObject();
    var visible = false;
    if (box is RenderBox && box.hasSize && !box.size.isEmpty) {
      final rect = box.localToGlobal(Offset.zero) & box.size;
      final media = MediaQuery.of(context);
      var viewport = Rect.fromLTRB(
        media.padding.left,
        media.padding.top,
        media.size.width - media.padding.right,
        media.size.height -
            math.max(media.padding.bottom, media.viewInsets.bottom),
      );
      RenderObject? ancestor = box.parent;
      while (ancestor != null) {
        if (ancestor is RenderAbstractViewport && ancestor is RenderBox) {
          final viewportBox = ancestor as RenderBox;
          viewport = viewport.intersect(
            viewportBox.localToGlobal(Offset.zero) & viewportBox.size,
          );
          break;
        }
        ancestor = ancestor.parent;
      }
      final intersection = rect.intersect(viewport);
      visible =
          intersection.width > 0 &&
          intersection.height > 0 &&
          intersection.width * intersection.height >=
              rect.width * rect.height * .5;
    }
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final active =
        visible &&
        widget.enabled &&
        _currentRoute &&
        _tickerEnabled &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed) &&
        _source.isNotEmpty &&
        _capacity > 0;
    if (_visibleCover != active) setState(() => _visibleCover = active);
    if (!active || _reduced) {
      if (_running || _visible.isNotEmpty) {
        setState(_cancel);
      }
    } else if (!_running) {
      _running = true;
      _arrival = Timer(Duration.zero, _arrive);
    }
  }

  void _cancel() {
    _arrival?.cancel();
    _arrival = null;
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
    _visible.clear();
    _running = false;
  }

  void _arrive() {
    if (!mounted || !_running) return;
    _syncVisibility();
    if (!_running) return;
    if (_visible.length >= _capacity) {
      // Wait for room without consuming the next real comment.
      _arrival = Timer(_cadence, _arrive);
      return;
    }
    final appearance = _nextAppearance;
    if (appearance.highlighted &&
        _visible.any((bubble) => bubble.appearance.highlighted)) {
      // A longer-lived highlight must not overlap the next group's highlight.
      _arrival = Timer(_cadence, _arrive);
      return;
    }
    final source = _source;
    final activeIds = _visible
        .map((bubble) => _commentIdentity(bubble.comment))
        .toSet();
    ReaderCoverComment? nextComment;
    Offset? nextPosition;
    for (var i = 0; i < source.length; i++) {
      final candidate = source[(_next + i) % source.length];
      if (activeIds.contains(_commentIdentity(candidate))) continue;
      final layout = _measureComment(candidate, appearance);
      if (_bubbleWidth < layout.minWidth ||
          _coverSize.height <
              layout.size.height * _popExtent + _edgeInset + _bottomInset) {
        continue;
      }
      final position = _findPosition(layout.size, _visible);
      if (position != null) {
        nextComment = candidate;
        nextPosition = position;
        final identity = _commentIdentity(candidate);
        _sizes[identity] = layout.size;
        _textInsets[identity] = layout.insets;
        _next += i + 1;
        break;
      }
    }
    if (nextComment != null && nextPosition != null) {
      final bubble = _CoverBubble(
        nextComment,
        nextPosition,
        _serial++,
        appearance,
      );
      setState(() => _visible.add(bubble));
      // The reference mounts at scale 0, waits 300ms, then pops into place.
      _after(_mountDelay, () {
        if (!_visible.contains(bubble)) return;
        setState(() => bubble.entering = false);
        _after(_stay(bubble.comment), () {
          if (!_visible.contains(bubble)) return;
          setState(() => bubble.hiding = true);
          _after(_exit, () {
            if (_visible.contains(bubble)) {
              setState(() => _visible.remove(bubble));
            }
          });
        });
      });
    }
    _arrival = Timer(_cadence, _arrive);
  }

  Rect _rect(Size size, Offset position) {
    final halfWidth = size.width * _popExtent / 2;
    final halfHeight = size.height * _popExtent / 2;
    final centre = Offset(
      (_coverSize.width * position.dx)
          .clamp(
            _edgeInset + halfWidth,
            _coverSize.width - _edgeInset - halfWidth,
          )
          .toDouble(),
      (_coverSize.height * position.dy)
          .clamp(
            _edgeInset + halfHeight,
            _coverSize.height - _bottomInset - halfHeight,
          )
          .toDouble(),
    );
    return Rect.fromCenter(
      center: centre,
      width: size.width,
      height: size.height,
    );
  }

  Rect _collisionRect(Size size, Offset position) {
    final rect = _rect(size, position);
    return Rect.fromCenter(
      center: rect.center,
      width: rect.width * _popExtent + 4,
      height: rect.height * _popExtent + 4,
    );
  }

  Offset? _findPosition(Size size, List<_CoverBubble> occupied) {
    for (var i = 0; i < _coverCommentPositions.length; i++) {
      final index = (_nextPosition + i) % _coverCommentPositions.length;
      final position = _coverCommentPositions[index];
      final rect = _collisionRect(size, position);
      final overlaps = occupied.any((bubble) {
        final other = _sizes[_commentIdentity(bubble.comment)];
        return other != null &&
            rect.overlaps(_collisionRect(other, bubble.position));
      });
      if (!overlaps) {
        _nextPosition = index + 1;
        return position;
      }
    }
    return null;
  }

  void _after(Duration duration, VoidCallback callback) {
    late final Timer timer;
    timer = Timer(duration, () {
      _timers.remove(timer);
      if (mounted && _running) callback();
    });
    _timers.add(timer);
  }

  String _text(ReaderCoverComment comment) => comment.spoiler
      ? '⚠ Спойлер сэтгэгдэл'
      : comment.text.trim().replaceAll(RegExp(r'\s+'), ' ');

  @override
  void dispose() {
    _cancel();
    widget.scrollController?.removeListener(_scheduleSync);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  ({Size size, EdgeInsets insets, double minWidth}) _measureComment(
    ReaderCoverComment comment,
    _CoverCommentAppearance appearance,
  ) {
    final skin = commentSkins[appearance.skin];
    final special = skin != null;
    var bubbleHeight = special ? 72.0 : 40.0;
    var leftPadding = 12.0;
    var rightPadding = 12.0;
    final painter = TextPainter(
      text: TextSpan(text: _text(comment), style: _commentTextStyle),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
      textAlign: TextAlign.left,
      textWidthBasis: TextWidthBasis.longestLine,
      maxLines: 2,
      ellipsis: '…',
    );
    // Re-measure wrapping when the skin's fixed image cap grows with height.
    for (var pass = 0; pass < 3; pass++) {
      leftPadding = special
          ? (skin.textBounds.left * bubbleHeight / CommentSkin.sourceHeight)
                .ceilToDouble()
          : 12.0;
      rightPadding = special
          ? ((skin.sourceWidth - skin.textBounds.right) *
                    bubbleHeight /
                    CommentSkin.sourceHeight)
                .ceilToDouble()
          : 12.0;
      painter.layout(
        maxWidth: math.max(1.0, _bubbleWidth - leftPadding - rightPadding),
      );
      // Reserve the PNG's transparent top/bottom margins plus glyph room.
      final measuredHeight = math.max(
        special ? 72.0 : 40.0,
        special
            ? ((painter.height.ceilToDouble() + 6) *
                      CommentSkin.sourceHeight /
                      skin.textBounds.height)
                  .ceilToDouble()
            : painter.height.ceilToDouble() + 16,
      );
      if (measuredHeight == bubbleHeight) break;
      bubbleHeight = measuredHeight;
    }
    final minWidth = special
        ? ((skin.sourceWidth - skin.centerSlice.width) *
                      bubbleHeight /
                      CommentSkin.sourceHeight)
                  .ceilToDouble() +
              48
        : 75.0;
    final multiline =
        painter.computeLineMetrics().length > 1 || painter.didExceedMaxLines;
    final topInset = special
        ? skin.textBounds.top * bubbleHeight / CommentSkin.sourceHeight
        : 8.0;
    final bottomInset = special
        ? (CommentSkin.sourceHeight - skin.textBounds.bottom) *
              bubbleHeight /
              CommentSkin.sourceHeight
        : 8.0;
    final size = Size(
      // Keep wrapped text at the width it was measured with. Shrinking it to
      // its longest line can reflow it again inside an already fixed height.
      multiline
          ? _bubbleWidth
          : math.min(
              _bubbleWidth,
              math.max(
                minWidth,
                painter.width.ceilToDouble() + leftPadding + rightPadding,
              ),
            ),
      bubbleHeight,
    );
    painter.dispose();
    return (
      size: size,
      insets: EdgeInsets.fromLTRB(
        leftPadding,
        topInset,
        rightPadding,
        bottomInset,
      ),
      minWidth: minWidth,
    );
  }

  @override
  Widget build(BuildContext context) {
    _scheduleSync();
    return LayoutBuilder(
      builder: (context, bounds) {
        final source = _source;
        _coverSize = bounds.biggest;
        _bubbleWidth = math.max(
          0.0,
          math.min(
            272.0,
            math.min(
              bounds.maxWidth * .7,
              (bounds.maxWidth - _edgeInset * 2) / _popExtent,
            ),
          ),
        );
        _commentTextStyle = DefaultTextStyle.of(context).style.copyWith(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w400,
          fontStyle: FontStyle.normal,
          height: 1.2,
          letterSpacing: 0,
          decoration: TextDecoration.none,
          shadows: const [
            Shadow(
              color: Color(0x66000000),
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
          ],
        );
        _sizes.clear();
        _textInsets.clear();
        var maxHeight = 0.0;
        var minWidth = 75.0;
        final activeAppearances = {
          for (final bubble in _visible)
            _commentIdentity(bubble.comment): bubble.appearance,
          if (_reduced && source.isNotEmpty)
            _commentIdentity(source.first): _coverCommentHighlights.first,
        };
        for (final comment in source) {
          final identity = _commentIdentity(comment);
          final layout = _measureComment(
            comment,
            activeAppearances[identity] ??
                const _CoverCommentAppearance.plain(),
          );
          _sizes[identity] = layout.size;
          _textInsets[identity] = layout.insets;
          minWidth = math.max(minWidth, layout.minWidth);
          maxHeight = math.max(maxHeight, layout.size.height);
        }
        _capacity =
            _bubbleWidth >= minWidth &&
                bounds.maxHeight >=
                    maxHeight * _popExtent + _edgeInset + _bottomInset
            ? math.min(3, source.length)
            : 0;
        // Reflow edits and resizes against the full pop extent, not just the pill.
        final placed = <_CoverBubble>[];
        _visible.removeWhere((bubble) {
          final size = _sizes[_commentIdentity(bubble.comment)];
          if (size == null || placed.length >= _capacity) return true;
          final rect = _collisionRect(size, bubble.position);
          if (placed.any(
            (other) => rect.overlaps(
              _collisionRect(
                _sizes[_commentIdentity(other.comment)]!,
                other.position,
              ),
            ),
          )) {
            final position = _findPosition(size, placed);
            if (position == null) return true;
            bubble.position = position;
          }
          placed.add(bubble);
          return false;
        });
        final items =
            _reduced && _visibleCover && source.isNotEmpty && _capacity > 0
            ? [
                _CoverBubble(
                  source.first,
                  _coverCommentPositions.first,
                  -1,
                  _coverCommentHighlights.first,
                )..entering = false,
              ]
            : _visible;
        return IgnorePointer(
          child: Stack(
            key: _boundsKey,
            fit: StackFit.expand,
            children: [
              for (final bubble in items)
                Positioned.fromRect(
                  key: ValueKey('cover-bubble-position-${bubble.serial}'),
                  rect: _rect(
                    _sizes[_commentIdentity(bubble.comment)]!,
                    bubble.position,
                  ),
                  child: AnimatedOpacity(
                    key: ValueKey('cover-bubble-${bubble.serial}'),
                    opacity: bubble.hiding ? 0 : 1,
                    duration: _reduced ? Duration.zero : _exit,
                    curve: Curves.ease,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(
                        begin: _reduced ? 1 : 0,
                        end: bubble.entering ? 0 : 1,
                      ),
                      duration: _reduced ? Duration.zero : _enter,
                      curve: _popCurve,
                      builder: (context, scale, child) =>
                          Transform.scale(scale: scale, child: child),
                      child: _surface(bubble, _commentTextStyle),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _surface(_CoverBubble bubble, TextStyle textStyle) {
    final comment = bubble.comment;
    final identity = _commentIdentity(comment);
    final appearance = bubble.appearance;
    final skin = commentSkins[appearance.skin];
    final hasSkin = skin != null;
    final bubbleDecoration = BoxDecoration(
      color: hasSkin
          ? skin.foreground == Colors.white
                ? const Color(0xF0352848)
                : const Color(0xF0DCE2F0)
          : appearance.highlighted
          ? null
          : const Color(0x99000000),
      gradient: appearance.highlighted && !hasSkin
          ? LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: appearance.colours,
              stops: const [0, .55, 1],
            )
          : null,
      borderRadius: BorderRadius.circular(appearance.highlighted ? 25 : 20),
      boxShadow: appearance.highlighted && !hasSkin
          ? [
              BoxShadow(
                color: appearance.colours.last.withValues(alpha: .12),
                blurRadius: 8,
              ),
            ]
          : null,
    );
    return Container(
      // Skin artwork includes its own background and transparent silhouette.
      // A second pill underneath would show through around the PNG's edges.
      decoration: appearance.highlighted ? null : bubbleDecoration,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (appearance.highlighted)
            Positioned.fill(
              child: _highlightBackground(
                bubble,
                skin,
                _sizes[identity]!,
                bubbleDecoration,
              ),
            ),
          Padding(
            padding: _textInsets[identity]!,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _text(comment),
                maxLines: 2,
                softWrap: true,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.left,
                textWidthBasis: TextWidthBasis.parent,
                style: hasSkin
                    ? textStyle.copyWith(
                        color: skin.foreground,
                        shadows: skin.foreground == Colors.white
                            ? textStyle.shadows
                            : const [],
                      )
                    : textStyle,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _highlightBackground(
    _CoverBubble bubble,
    CommentSkin? skin,
    Size size,
    BoxDecoration decoration,
  ) {
    // Fade only the artwork, keeping the comment text fully legible.
    final background = skin == null
        ? DecoratedBox(decoration: decoration)
        : CommentSkinBackground(
            skin: skin,
            fallback: decoration,
            stretchField: true,
          );
    if (_reduced) return background;

    final rightCap = skin == null
        ? size.width * .35
        : (skin.sourceWidth - skin.textBounds.right) *
              size.height /
              CommentSkin.sourceHeight;
    final sparkleBounds = Rect.fromLTRB(
      size.width - rightCap,
      size.height * (skin == null ? .15 : .35),
      size.width - size.height * .08,
      size.height * .78,
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: bubble.entering ? 0 : 1),
      duration: commentShimmerDuration,
      builder: (context, progress, child) => CommentShimmer(
        progress: progress,
        sparkleBounds: sparkleBounds,
        child: child!,
      ),
      child: background,
    );
  }
}
