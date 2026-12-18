part of 'reader_notes_section.dart';

/// A full-width paragraph determines the space available for the bottom sprite.
class _ReaderNoteSkinGeometry {
  const _ReaderNoteSkinGeometry({
    required this.commentText,
    required this.commentMaxLines,
    required this.showComment,
    required this.avatarRect,
  });

  final _ReaderNoteTextConfig commentText;
  final int commentMaxLines;
  final bool showComment;
  final Rect avatarRect;

  factory _ReaderNoteSkinGeometry.resolve(
    BuildContext context,
    Size size,
    ReaderNote item,
    CommentSkin skin,
  ) {
    final coverWidth = math.min(size.height * 2 / 3, size.width * .42);
    final contentWidth = math.max(0.0, size.width - coverWidth - 28);
    final nameWidth = math.max(0.0, contentWidth - 52);
    double headerTextHeight(String text, TextStyle style) {
      final painter = _ReaderNoteTextConfig.of(
        context,
        style,
      ).painter(text, maxLines: 1)..layout(maxWidth: nameWidth);
      final height = painter.height;
      painter.dispose();
      return height;
    }

    final time = item.timeLabel;
    final headerHeight = math.max(
      44.0,
      headerTextHeight(item.displayName, _readerNoteNameStyle) +
          (time == null ? 0 : 2 + headerTextHeight(time, _readerNoteTimeStyle)),
    );
    final commentTop = 16 + headerHeight + 12;
    final bodyHeight = math.max(0.0, size.height - commentTop - 16);
    final commentText = _ReaderNoteTextConfig.of(
      context,
      _readerNoteCommentStyle,
    );
    var maxLines = 3;
    var commentHeight = 0.0;
    var showComment = false;
    if (item.comment.isNotEmpty && contentWidth > 0 && bodyHeight > 0) {
      // One paragraph painter handles native wrapping, emoji, bidi and ellipsis.
      // Reduce only its line cap when accessibility text cannot fit the body.
      final painter = commentText.painter(item.comment, maxLines: maxLines)
        ..layout(minWidth: contentWidth, maxWidth: contentWidth);
      while (maxLines > 1 && painter.height > bodyHeight) {
        painter.maxLines = --maxLines;
        painter.layout(minWidth: contentWidth, maxWidth: contentWidth);
      }
      showComment = painter.height <= bodyHeight;
      if (showComment) commentHeight = painter.height;
      painter.dispose();
    }

    final availableAvatarHeight = math.max(
      0.0,
      size.height - commentTop - commentHeight - 8,
    );
    final avatarAspect =
        skin.homeAvatarBounds.width / skin.homeAvatarBounds.height;
    final avatarWidth = math.min(
      math.min(128.0, contentWidth),
      availableAvatarHeight * avatarAspect,
    );
    final avatarHeight = avatarWidth / avatarAspect;
    return _ReaderNoteSkinGeometry(
      commentText: commentText,
      commentMaxLines: maxLines,
      showComment: showComment,
      // Match the tight source crop's aspect ratio: no square letterboxing.
      avatarRect: Rect.fromLTRB(
        16,
        size.height - avatarHeight,
        16 + avatarWidth,
        size.height,
      ),
    );
  }
}

/// Shared by TextPainter measurement and the native Text widget.
class _ReaderNoteTextConfig {
  const _ReaderNoteTextConfig({
    required this.style,
    required this.scaler,
    required this.direction,
    required this.locale,
    required this.heightBehavior,
  });

  factory _ReaderNoteTextConfig.of(BuildContext context, TextStyle style) {
    final defaults = DefaultTextStyle.of(context);
    var effective = defaults.style.merge(style);
    if (MediaQuery.boldTextOf(context)) {
      effective = effective.copyWith(fontWeight: FontWeight.bold);
    }
    effective = effective.copyWith(
      height: MediaQuery.maybeLineHeightScaleFactorOverrideOf(context),
      letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
      wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
    );
    return _ReaderNoteTextConfig(
      style: effective,
      scaler: MediaQuery.textScalerOf(context),
      direction: Directionality.of(context),
      locale: Localizations.maybeLocaleOf(context),
      heightBehavior:
          defaults.textHeightBehavior ??
          DefaultTextHeightBehavior.maybeOf(context),
    );
  }

  final TextStyle style;
  final TextScaler scaler;
  final TextDirection direction;
  final Locale? locale;
  final ui.TextHeightBehavior? heightBehavior;

  TextPainter painter(String text, {required int maxLines}) => TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: direction,
    textAlign: TextAlign.start,
    textScaler: scaler,
    locale: locale,
    textHeightBehavior: heightBehavior,
    textWidthBasis: TextWidthBasis.parent,
    maxLines: maxLines,
    ellipsis: '\u2026',
  );
}
