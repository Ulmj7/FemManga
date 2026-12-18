import 'dart:async';

import 'package:flutter/widgets.dart';

/// Refreshes the visible LAN demo catalog and pauses while it is offscreen.
class CatalogAutoRefresh extends StatefulWidget {
  const CatalogAutoRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
  });

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<CatalogAutoRefresh> createState() => _CatalogAutoRefreshState();
}

class _CatalogAutoRefreshState extends State<CatalogAutoRefresh> {
  static const _interval = Duration(seconds: 5);
  late final AppLifecycleListener _lifecycle;
  bool _visible = false;
  bool _foreground = false;
  bool _refreshing = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _foreground = state == AppLifecycleState.resumed;
        _schedule(immediate: _foreground);
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible =
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) != false;
    if (visible == _visible) return;
    _visible = visible;
    _schedule(immediate: visible);
  }

  void _schedule({bool immediate = false}) {
    _timer?.cancel();
    if (!_foreground || !_visible || _refreshing) return;
    _timer = Timer(immediate ? Duration.zero : _interval, _refresh);
  }

  Future<void> _refresh() async {
    _refreshing = true;
    try {
      await widget.onRefresh();
    } finally {
      _refreshing = false;
      if (mounted) _schedule();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
