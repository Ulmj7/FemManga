import 'package:flutter/material.dart';

import '../catalog.dart';

class ReaderPage extends StatefulWidget {
  const ReaderPage({super.key, required this.page, this.onReady});

  final ChapterPage page;
  final VoidCallback? onReady;

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  int retry = 0;
  bool _readyReported = false;

  @override
  void didUpdateWidget(covariant ReaderPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page.id != widget.page.id ||
        oldWidget.page.image.location != widget.page.image.location) {
      _readyReported = false;
    }
  }

  Widget _frame(
    BuildContext context,
    Widget child,
    int? frame,
    bool synchronous,
  ) {
    if (!_readyReported &&
        widget.onReady != null &&
        (synchronous || frame != null)) {
      _readyReported = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onReady?.call();
      });
    }
    return child;
  }

  @override
  Widget build(BuildContext context) {
    Widget error(BuildContext context, Object error, StackTrace? stack) =>
        Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Хуудасны файл ачаалсангүй.'),
                TextButton(
                  onPressed: () => setState(() => retry++),
                  child: const Text('Дахин оролдох'),
                ),
              ],
            ),
          ),
        );

    final image = widget.page.image;
    return image.asset
        ? Image.asset(
            image.location,
            key: ValueKey(retry),
            fit: BoxFit.contain,
            frameBuilder: _frame,
            errorBuilder: error,
          )
        : Image.network(
            image.location,
            key: ValueKey(retry),
            fit: BoxFit.contain,
            frameBuilder: _frame,
            errorBuilder: error,
          );
  }
}
