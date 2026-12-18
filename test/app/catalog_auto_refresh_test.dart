import 'dart:async';

import 'package:dollsmanga_mobile_app/core/widgets/catalog_auto_refresh.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('polls only while visible and waits for each request', (
    tester,
  ) async {
    final requests = <Completer<void>>[];
    Future<void> refresh() {
      final request = Completer<void>();
      requests.add(request);
      return request.future;
    }

    const interval = Duration(seconds: 5);
    Future<void> show({required bool visible}) => tester.pumpWidget(
      TickerMode(
        enabled: visible,
        child: CatalogAutoRefresh(onRefresh: refresh, child: const SizedBox()),
      ),
    );

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await show(visible: true);
    await tester.pump(Duration.zero);
    expect(requests, hasLength(1));
    await tester.pump(interval);
    expect(requests, hasLength(1));

    requests.last.complete();
    await tester.pump();
    await tester.pump(interval);
    expect(requests, hasLength(2));

    await show(visible: false);
    requests.last.complete();
    await tester.pump();
    await tester.pump(interval);
    expect(requests, hasLength(2));

    await show(visible: true);
    await tester.pump(Duration.zero);
    expect(requests, hasLength(3));
    requests.last.complete();
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(interval);
    expect(requests, hasLength(3));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(Duration.zero);
    expect(requests, hasLength(4));
    await tester.pumpWidget(const SizedBox());
    requests.last.complete();
    await tester.pump(interval);
    expect(requests, hasLength(4));
  });
}
