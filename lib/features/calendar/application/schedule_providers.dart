import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/catalog_loader.dart';
import '../domain/schedule.dart';
import '../domain/schedule_repository.dart';

/// `null` keeps the bundled demo, where Calendar groups `Manga.nextRelease` by
/// weekday. `bootstrap()` sets it only for the live catalogue.
final scheduleRepositoryProvider = Provider<ScheduleRepository?>((ref) => null);

/// Auto-disposed, so leaving the schedule tab and coming back asks the server
/// again (the response is `no-store`, admin changes show on the next GET).
final scheduleProvider = FutureProvider.autoDispose<List<ScheduleDay>>(
  (ref) => ref
      .watch(scheduleRepositoryProvider)!
      .fetch(
        days: ref.watch(catalogAutoRefreshProvider)
            ? maxScheduleDays
            : minScheduleDays,
      ),
  retry: (_, _) => null,
);
