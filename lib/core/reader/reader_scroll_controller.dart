import 'package:flutter/widgets.dart';

/// Exposes handoff state without reaching into protected ScrollPosition APIs.
class ReaderScrollController extends ScrollController {
  ReaderScrollController({super.initialScrollOffset, super.keepScrollOffset});

  bool get dragging => hasClients && _readerPosition.dragging;
  double get velocity => hasClients ? _readerPosition.velocity : 0;
  _ReaderScrollPosition get _readerPosition =>
      position as _ReaderScrollPosition;

  /// Reflow compensation is applied during layout, before paint. It does not
  /// interrupt a drag or ballistic activity like jumpTo would.
  void preserveLayoutAnchor(double delta) {
    if (hasClients && delta.isFinite && delta.abs() > .001) {
      _readerPosition.anchorCorrection += delta;
    }
  }

  void freeze() {
    if (hasClients) _readerPosition.goIdle();
  }

  void resumeFling(double velocity) {
    if (hasClients && velocity.isFinite && velocity.abs() > 1) {
      _readerPosition.goBallistic(velocity);
    }
  }

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _ReaderScrollPosition(
    physics: physics,
    context: context,
    initialPixels: initialScrollOffset,
    keepScrollOffset: keepScrollOffset,
    oldPosition: oldPosition,
  );
}

class _ReaderScrollPosition extends ScrollPositionWithSingleContext {
  _ReaderScrollPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
  });

  bool get dragging => activity is DragScrollActivity;
  double get velocity => activity?.velocity ?? 0;
  double anchorCorrection = 0;

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    if (anchorCorrection.abs() > .001) {
      final correction = anchorCorrection;
      anchorCorrection = 0;
      correctPixels(
        (pixels + correction)
            .clamp(minScrollExtent, maxScrollExtent)
            .toDouble(),
      );
      // Ask the viewport to lay out again at the corrected anchor before paint.
      return false;
    }
    return super.applyContentDimensions(minScrollExtent, maxScrollExtent);
  }
}
