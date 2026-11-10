import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dollsmanga_mobile_app/core/history/reading_history_api.dart';
import 'package:dollsmanga_mobile_app/core/history/reading_history_sync.dart';
import 'package:dollsmanga_mobile_app/core/local_state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/community_harness.dart';

class _Memory implements LocalStorage {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String v) async => value = v;
}

String uuid(int n) =>
    '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

ReadingCheckpoint cp(String chapter, double progress, [DateTime? at]) =>
    ReadingCheckpoint(
      mangaId: ApiHarness.seriesA,
      chapterId: chapter,
      pageId: 'p',
      pageIndex: 0,
      relativeOffset: 0,
      updatedAt: at ?? DateTime.utc(2026, 10, 24, 12),
      progress: progress,
    );

ResponseBody get _ok => jsonReply({'message': 'History updated'});
ResponseBody get _synced => jsonReply({'message': 'History synchronized'});

void main() {
  late ApiHarness h;
  late LocalState local;
  late _Memory disk;
  late ReadingHistorySync sync;
  late DateTime clock;

  ReadingHistoryApi api() => ReadingHistoryApi(
    authenticated: h.writer,
    optional: h.reader,
    currentUserId: () => h.accountId,
  );

  Future<void> boot(
    WidgetTester tester, {
    bool bind = true,
    void Function(ApiHarness h)? routes,
    Future<void> Function()? prepare,
  }) async {
    h = ApiHarness();
    await drive(tester, h.start());
    routes?.call(h);
    disk = _Memory();
    local = LocalState(disk);
    await drive(tester, local.restore());
    await prepare?.call();
    clock = DateTime.utc(2026, 10, 24, 12);
    sync = ReadingHistorySync(api: api(), local: local, now: () => clock);
    if (bind) sync.bindUser(h.accountId);
    addTearDown(() {
      sync.dispose();
      local.dispose();
      h.dispose();
    });
  }

  /// Moves both clocks, then lets the fake HTTP work finish.
  Future<void> elapse(WidgetTester tester, Duration d) async {
    clock = clock.add(d);
    await tester.pump(d);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 5));
    }
  }

  List<RequestOptions> saves() => h.calls('POST', 'user/history');
  List<RequestOptions> syncs() => h.calls('POST', 'user/sync/history');

  group('percent', () {
    test('only the very end is 100, and bad values are 0', () {
      expect(ReadingHistorySync.percent(0), 0);
      expect(ReadingHistorySync.percent(.4599), 45);
      expect(ReadingHistorySync.percent(.999), 99);
      expect(ReadingHistorySync.percent(.9994), 99);
      expect(ReadingHistorySync.percent(.9995), 100);
      expect(ReadingHistorySync.percent(1), 100);
      expect(ReadingHistorySync.percent(double.nan), 0);
      expect(ReadingHistorySync.percent(-1), 0);
    });
  });

  group('live position', () {
    testWidgets('opening a chapter reports where the viewer is, not 100', (
      tester,
    ) async {
      await boot(
        tester,
        routes: (h) => h.on('POST', 'user/history', (_) => _ok),
      );

      local.checkpoint(cp(uuid(1), 0.0));
      expect(saves(), isEmpty, reason: 'a short wait lets the position settle');
      await elapse(tester, const Duration(seconds: 2));

      expect(saves(), hasLength(1));
      expect(saves().single.data, {'episodeId': uuid(1), 'progress': 0});
      expect(sync.hasPending, isFalse);
    });

    testWidgets('scrolling is throttled and only the latest position is sent', (
      tester,
    ) async {
      await boot(
        tester,
        routes: (h) => h.on('POST', 'user/history', (_) => _ok),
      );
      local.checkpoint(cp(uuid(1), .10));
      await elapse(tester, const Duration(seconds: 2));
      expect(saves().last.data['progress'], 10);

      for (final p in [.30, .35, .40]) {
        local.checkpoint(cp(uuid(1), p));
        await elapse(tester, const Duration(seconds: 1));
      }
      expect(saves(), hasLength(1), reason: 'still inside the throttle window');

      await elapse(tester, const Duration(seconds: 14));
      expect(saves(), hasLength(2));
      expect(saves().last.data['progress'], 40);
    });

    testWidgets('an unchanged position is not sent twice', (tester) async {
      await boot(
        tester,
        routes: (h) => h.on('POST', 'user/history', (_) => _ok),
      );
      local.checkpoint(cp(uuid(1), .5));
      await elapse(tester, const Duration(seconds: 2));
      local.checkpoint(cp(uuid(1), .5));
      await elapse(tester, const Duration(seconds: 40));
      expect(saves(), hasLength(1));
    });

    testWidgets('a position that moves in flight waits for the next window', (
      tester,
    ) async {
      final gate = Completer<ResponseBody>();
      var calls = 0;
      await boot(
        tester,
        routes: (h) => h.on('POST', 'user/history', (_) {
          calls++;
          return calls == 1 ? gate.future : _ok;
        }),
      );
      local.checkpoint(cp(uuid(1), .10));
      await elapse(tester, const Duration(seconds: 2));
      expect(saves(), hasLength(1));

      local.checkpoint(cp(uuid(1), .80));
      gate.complete(_ok);
      await elapse(tester, const Duration(milliseconds: 100));
      expect(saves(), hasLength(1), reason: 'no immediate second request');
      expect(sync.hasPending, isTrue);

      await elapse(tester, const Duration(seconds: 16));
      expect(saves(), hasLength(2));
      expect(saves().last.data['progress'], 80);
    });

    testWidgets('only real episode ids of a signed-in account are sent', (
      tester,
    ) async {
      await boot(
        tester,
        routes: (h) => h.on('POST', 'user/history', (_) => _ok),
      );
      local.checkpoint(cp('demo-chapter-1', .5));
      expect(sync.pendingCount, 0, reason: 'a demo id is never even queued');
      await elapse(tester, const Duration(seconds: 5));
      expect(saves(), isEmpty);

      sync.bindUser(null);
      local.checkpoint(cp(uuid(2), .5));
      expect(sync.pendingCount, 0, reason: 'nobody is signed in');
      await elapse(tester, const Duration(seconds: 5));
      expect(saves(), isEmpty);
    });

    testWidgets('pausing the app sends immediately', (tester) async {
      await boot(
        tester,
        routes: (h) => h.on('POST', 'user/history', (_) => _ok),
      );
      local.checkpoint(cp(uuid(1), .25));
      sync.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(
        saves(),
        isEmpty,
        reason: 'deferred so other observers save first',
      );
      await elapse(tester, const Duration(milliseconds: 50));
      expect(saves(), hasLength(1));
      expect(saves().single.data['progress'], 25);
    });
  });

  group('failures', () {
    testWidgets('a failed send is kept and retried as a dated sync', (
      tester,
    ) async {
      var calls = 0;
      await boot(
        tester,
        routes: (h) {
          h.on('POST', 'user/history', (_) {
            calls++;
            return errorReply(500, 'Серверийн алдаа');
          });
          h.on('POST', 'user/sync/history', (_) => _synced);
        },
      );
      local.checkpoint(cp(uuid(1), .5, DateTime.utc(2026, 10, 24, 11, 59)));
      await elapse(tester, const Duration(seconds: 2));
      expect(calls, 1);
      expect(sync.hasPending, isTrue);
      expect(syncs(), isEmpty);

      await elapse(tester, const Duration(seconds: 30));

      expect(saves(), hasLength(1));
      expect(syncs().single.data, {
        'items': [
          {
            'episodeId': uuid(1),
            'progress': 50,
            'readAt': '2026-10-24T11:59:00.000Z',
          },
        ],
      });
      expect(sync.hasPending, isFalse);
    });

    testWidgets('a Retry-After of zero does not become a request loop', (
      tester,
    ) async {
      // A retry goes out as a dated sync; both routes are limited. Answers 200
      // after 50 tries, so a loop fails the test instead of hanging it.
      ResponseBody limited(RequestOptions _) =>
          saves().length + syncs().length < 50
          ? errorReply(
              429,
              'Түр хүлээнэ үү',
              headers: {
                'retry-after': ['0'],
              },
            )
          : _ok;
      await boot(
        tester,
        routes: (h) {
          h.on('POST', 'user/history', limited);
          h.on('POST', 'user/sync/history', limited);
        },
      );
      local.checkpoint(cp(uuid(1), .5));
      await elapse(tester, const Duration(seconds: 2));
      expect(saves(), hasLength(1));

      await elapse(tester, const Duration(seconds: 1));
      expect(syncs(), isEmpty, reason: 'waits at least the first delay');

      await elapse(tester, const Duration(seconds: 2));
      expect(syncs(), hasLength(1));
      // Ends mid-wait on purpose; stop its timer before the framework checks.
      sync.dispose();
    });

    testWidgets('a rate limit is waited out for as long as the server says', (
      tester,
    ) async {
      var limited = true;
      await boot(
        tester,
        routes: (h) {
          h.on(
            'POST',
            'user/history',
            (_) => errorReply(
              429,
              'Түр хүлээнэ үү',
              headers: {
                'retry-after': ['45'],
              },
            ),
          );
          h.on('POST', 'user/sync/history', (_) {
            if (limited) {
              limited = false;
              return errorReply(
                429,
                'Түр хүлээнэ үү',
                headers: {
                  'retry-after': ['45'],
                },
              );
            }
            return _synced;
          });
        },
      );
      local.checkpoint(cp(uuid(1), .5));
      await elapse(tester, const Duration(seconds: 2));
      expect(saves(), hasLength(1));

      await elapse(tester, const Duration(seconds: 40));
      expect(syncs(), isEmpty, reason: 'still inside the 45 second wait');

      await elapse(tester, const Duration(seconds: 6));
      expect(syncs(), hasLength(1));
      expect(
        sync.hasPending,
        isTrue,
        reason: 'rate limited again, still queued',
      );
      // Ends mid-wait on purpose; stop its timer before the framework checks.
      sync.dispose();
    });

    testWidgets('an episode the server refuses is dropped, not retried', (
      tester,
    ) async {
      await boot(
        tester,
        routes: (h) => h.on(
          'POST',
          'user/history',
          (_) => errorReply(404, 'Episode not found'),
        ),
      );
      local.checkpoint(cp(uuid(1), .5));
      await elapse(tester, const Duration(seconds: 2));
      expect(sync.hasPending, isFalse);

      await elapse(tester, const Duration(minutes: 5));
      expect(saves(), hasLength(1));
      expect(syncs(), isEmpty);
    });
  });

  group('migration and accounts', () {
    testWidgets('the first account adopts old local history in batches of 50', (
      tester,
    ) async {
      late List<String> expected;
      await boot(
        tester,
        bind: false,
        routes: (h) => h.on('POST', 'user/sync/history', (_) => _synced),
        prepare: () async {
          expected = [for (var i = 1; i <= 120; i++) uuid(i)];
          for (final id in expected) {
            local.history[id] = cp(id, .5, DateTime.utc(2026, 10, 20, 8, 30));
          }
          local.history['demo-1'] = cp('demo-1', .5);
        },
      );

      sync.bindUser(h.accountId);
      await elapse(tester, const Duration(seconds: 2));

      final batches = syncs().map((r) => (r.data['items'] as List)).toList();
      expect(batches.map((b) => b.length), [50, 50, 20]);
      expect(saves(), isEmpty);
      final sent = batches.expand((b) => b).map((i) => (i as Map)['episodeId']);
      expect(sent.toSet(), expected.toSet());
      expect(
        (batches.first.first as Map)['readAt'],
        '2026-10-20T08:30:00.000Z',
      );
      expect(sync.hasPending, isFalse);
    });

    testWidgets(
      'a second account does not adopt the first account\'s history',
      (tester) async {
        await boot(
          tester,
          bind: false,
          routes: (h) => h.on('POST', 'user/sync/history', (_) => _synced),
          prepare: () async => local.history[uuid(1)] = cp(uuid(1), .5),
        );

        sync.bindUser('account-one');
        sync.bindUser('account-two');
        expect(sync.pendingCount, 0);
      },
    );

    testWidgets(
      'queued positions belong to their account and survive a restart',
      (tester) async {
        await boot(
          tester,
          routes: (h) {
            h.on('POST', 'user/history', (_) => errorReply(500, 'Алдаа'));
            h.on('POST', 'user/sync/history', (_) => _synced);
          },
        );
        local.checkpoint(cp(uuid(1), .5));
        await elapse(tester, const Duration(seconds: 2));
        expect(sync.pendingCount, 1);
        await local.flush();

        sync.bindUser('someone-else');
        expect(sync.pendingCount, 0, reason: 'not theirs');
        await elapse(tester, const Duration(minutes: 2));
        expect(syncs(), isEmpty, reason: 'another account never sends it');

        // A fresh start reads the queue back from the device.
        final restored = LocalState(disk);
        await drive(tester, restored.restore());
        final second = ReadingHistorySync(
          api: api(),
          local: restored,
          now: () => clock,
        );
        addTearDown(() {
          second.dispose();
          restored.dispose();
        });
        second.bindUser(h.accountId);
        expect(second.pendingCount, 1);
        restored.history[uuid(1)] = cp(uuid(1), .5);
        await elapse(tester, const Duration(seconds: 3));
        expect(syncs(), hasLength(1));
        expect(second.hasPending, isFalse);
      },
    );

    testWidgets('one refused row does not block the rest of a batch', (
      tester,
    ) async {
      await boot(
        tester,
        bind: false,
        routes: (h) {
          h.on(
            'POST',
            'user/sync/history',
            (_) => errorReply(
              400,
              'Оруулсан мэдээллийг шалгана уу',
              code: 'VALIDATION_ERROR',
            ),
          );
          h.on('POST', 'user/history', (r) {
            return r.data['episodeId'] == uuid(2)
                ? errorReply(404, 'Episode not found')
                : _ok;
          });
        },
        prepare: () async {
          for (final i in [1, 2, 3]) {
            local.history[uuid(i)] = cp(uuid(i), .5);
          }
        },
      );

      sync.bindUser(h.accountId);
      await elapse(tester, const Duration(seconds: 2));

      expect(syncs(), hasLength(1));
      expect(saves().map((r) => r.data['episodeId']), [
        uuid(1),
        uuid(2),
        uuid(3),
      ]);
      expect(sync.hasPending, isFalse);
    });
  });

  group('reading back', () {
    testWidgets('the account\'s latest position per series is available', (
      tester,
    ) async {
      await boot(
        tester,
        routes: (h) => h.on(
          'GET',
          'user/history',
          (_) => jsonReply([
            {
              'episodeId': uuid(1),
              'seriesId': ApiHarness.seriesA,
              'progress': 100,
              'readAt': '2026-10-10T00:00:00Z',
            },
            {
              'episodeId': uuid(2),
              'seriesId': ApiHarness.seriesA,
              'progress': 40,
              'readAt': '2026-10-12T00:00:00Z',
            },
            {
              'episodeId': uuid(3),
              'seriesId': 'other',
              'progress': 70,
              'readAt': '2026-10-13T00:00:00Z',
            },
          ]),
        ),
      );

      await drive(tester, sync.pull());

      final remote = sync.remoteCheckpointFor(ApiHarness.seriesA)!;
      expect(remote.chapterId, uuid(2));
      expect(remote.progress, .4);
      expect(remote.pageId, isEmpty);
      expect(remote.updatedAt, DateTime.utc(2026, 10, 12));
      expect(sync.remoteCheckpointFor('unknown'), isNull);
    });

    testWidgets(
      'a failed pull keeps what was already loaded and never throws',
      (tester) async {
        var fail = false;
        await boot(
          tester,
          routes: (h) => h.on('GET', 'user/history', (_) {
            return fail
                ? errorReply(500, 'Алдаа')
                : jsonReply([
                    {
                      'episodeId': uuid(1),
                      'seriesId': ApiHarness.seriesA,
                      'progress': 10,
                    },
                  ]);
          }),
        );
        await drive(tester, sync.pull());
        fail = true;
        await drive(tester, sync.pull());

        expect(sync.remoteCheckpointFor(ApiHarness.seriesA), isNotNull);
        expect(sync.error, 'Алдаа');
      },
    );

    testWidgets('signing out forgets the previous account\'s server history', (
      tester,
    ) async {
      await boot(
        tester,
        routes: (h) => h.on(
          'GET',
          'user/history',
          (_) => jsonReply([
            {
              'episodeId': uuid(1),
              'seriesId': ApiHarness.seriesA,
              'progress': 10,
            },
          ]),
        ),
      );
      await drive(tester, sync.pull());
      sync.bindUser(null);
      expect(sync.remoteCheckpointFor(ApiHarness.seriesA), isNull);
    });
  });
}
