import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/catalog.dart';
import '../../../core/network/api_failure.dart';
import '../application/account_controller.dart';
import '../application/bookmarks_controller.dart';
import '../domain/account_profile.dart';

import 'package:go_router/go_router.dart';

import '../../home/home_routes.dart';
import '../../manga_detail/manga_detail_routes.dart';
import '../../premium/premium_navigation.dart';

class AccountDetailsPanel extends ConsumerWidget {
  const AccountDetailsPanel({
    super.key,
    this.showAgeControls = true,
    this.ownerId,
  });
  final bool showAgeControls;
  final String? ownerId;
  Future<void> _age(
    BuildContext context,
    AccountController account,
    bool confirmed,
  ) async {
    final owner = account.userId, epoch = account.epoch;
    final consent = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          confirmed ? '18+ насны баталгаажуулалт' : 'Баталгаажуулалт цуцлах',
        ),
        content: Text(
          confirmed
              ? 'Та 18 нас хүрсэн гэдгээ баталж байна уу?'
              : 'Насны баталгаажуулалтаа цуцлах уу?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Болих'),
          ),
          FilledButton(
            key: const ValueKey('account-age-consent'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(confirmed ? 'Би 18 нас хүрсэн' : 'Цуцлах'),
          ),
        ],
      ),
    );
    if (consent != true ||
        !context.mounted ||
        owner == null ||
        account.userId != owner ||
        account.epoch != epoch) {
      return;
    }
    try {
      final recorded = await account.setAgeConfirmed(
        confirmed,
        consent: confirmed,
      );
      if (confirmed && !recorded && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Насны баталгаажуулалт хадгалагдаагүй байна. Дахин оролдоно уу.',
            ),
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(ApiFailure.from(error).message)));
      }
    }
  }

  Future<void> _requestAdultAccess(
    BuildContext context,
    AccountController account,
  ) async {
    final epoch = account.epoch;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('18+ эрх хүсэх'),
        content: const Text('Та 18 нас хүрсэн бол хүсэлтээ админд илгээнэ үү.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Болих'),
          ),
          FilledButton(
            key: const ValueKey('account-send-adult-request'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Би 18 нас хүрсэн, хүсэлт илгээх'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted || account.epoch != epoch) {
      return;
    }
    try {
      await account.requestAdultVerification();
    } catch (error) {
      if (context.mounted && account.epoch == epoch) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(ApiFailure.from(error).message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountControllerProvider);
    if (account == null) {
      return const SizedBox.shrink();
    }
    return ListenableBuilder(
      listenable: account,
      builder: (context, _) {
        if (account.userId == null ||
            (ownerId != null && ownerId != account.userId)) {
          return const SizedBox.shrink();
        }
        final data = account.data;
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Бүртгэлийн мэдээлэл',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (account.isMock)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Жишээ өгөгдөл · өөрчлөлтүүд серверт илгээгдэхгүй.',
                  ),
                ),
              if (account.loading) const LinearProgressIndicator(),
              if (account.error != null) ...[
                Text(account.error!),
                OutlinedButton(
                  onPressed: account.load,
                  child: const Text('Дахин ачаалах'),
                ),
              ],
              if (data != null) ...[
                Wrap(
                  spacing: 20,
                  runSpacing: 8,
                  children: [
                    Text('Оноо: ${data.points?.toString() ?? '—'}'),
                    Text('Түвшин: ${data.level?.toString() ?? '—'}'),
                    Text('Байр: ${data.rank?.toString() ?? '—'}'),
                  ],
                ),
                if (data.premiumUntil != null)
                  Text(
                    'Premium хүртэл: ${data.premiumUntil!.toLocal().toString().split(' ').first}',
                  ),
                if (data.premiumDaysLeft != null)
                  Text('Premium үлдсэн хоног: ${data.premiumDaysLeft}'),
                if (ref.watch(premiumAvailableProvider))
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: OutlinedButton.icon(
                      key: const ValueKey('account-premium-plans'),
                      onPressed: context.openPremiumPlans,
                      icon: const Icon(Icons.workspace_premium_outlined),
                      label: Text(
                        data.premiumUntil == null
                            ? 'Premium эрх авах'
                            : 'Premium эрх сунгах',
                      ),
                    ),
                  ),
                if (data.adultApproved case final approved?) ...[
                  ListTile(
                    key: const ValueKey('account-adult-status'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.eighteen_up_rating_outlined),
                    title: const Text('18+ манхва'),
                    trailing:
                        data.adultVerification == AdultVerification.pending
                        ? IconButton(
                            tooltip: 'Төлөв шинэчлэх',
                            onPressed: account.loading || account.busy
                                ? null
                                : account.load,
                            icon: const Icon(Icons.refresh),
                          )
                        : null,
                    subtitle: Text(
                      approved
                          ? 'Насанд хүрсэн гэж админ баталгаажуулсан.'
                          : switch (data.adultVerification) {
                              AdultVerification.pending =>
                                'Хүсэлтийг админ хянаж байна.',
                              AdultVerification.declined =>
                                'Админ хүсэлтээс татгалзсан.',
                              _ => 'Админ баталгаажуулаагүй тул харагдахгүй.',
                            },
                    ),
                  ),
                  // Every signed-in reader Admin has not approved can ask, even
                  // when the status could not be read: the server ignores a
                  // repeat request and answers with the real status.
                  if (!approved &&
                      data.adultVerification != AdultVerification.pending)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.icon(
                        key: const ValueKey('account-request-adult'),
                        onPressed: account.busy
                            ? null
                            : () => _requestAdultAccess(context, account),
                        icon: const Icon(Icons.how_to_reg_outlined),
                        label: Text(
                          data.adultVerification == AdultVerification.declined
                              ? 'Дахин хүсэлт илгээх'
                              : '18+ эрх хүсэх',
                        ),
                      ),
                    ),
                ] else if (showAgeControls)
                  SwitchListTile(
                    key: const ValueKey('account-age-switch'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('18+ насны баталгаажуулалт'),
                    subtitle: Text(
                      data.ageConfirmedAt == null
                          ? 'Баталгаажаагүй'
                          : 'Баталгаажсан',
                    ),
                    value: data.ageConfirmedAt != null,
                    onChanged: account.busy
                        ? null
                        : (value) => _age(context, account, value),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class AccountBookmarksPanel extends ConsumerWidget {
  const AccountBookmarksPanel({super.key, this.expanded = false, this.ownerId});
  final bool expanded;
  final String? ownerId;
  void _all(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .78,
        child: const SingleChildScrollView(
          child: AccountBookmarksPanel(expanded: true),
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookmarks = ref.watch(bookmarksControllerProvider);
    if (bookmarks == null) {
      return const SizedBox.shrink();
    }
    final catalog = ref.watch(catalogProvider);
    return ListenableBuilder(
      listenable: bookmarks,
      builder: (context, _) {
        if (bookmarks.userId == null ||
            (ownerId != null && ownerId != bookmarks.userId)) {
          return const SizedBox.shrink();
        }
        final items = bookmarks.items;
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Хадгалсан манга',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (bookmarks.syncing) const LinearProgressIndicator(),
              if (bookmarks.pendingCount > 0)
                Text('Синк хүлээгдэж байна: ${bookmarks.pendingCount}'),
              if (bookmarks.error != null) Text(bookmarks.error!),
              if (bookmarks.error != null ||
                  bookmarks.pendingCount > 0 ||
                  !bookmarks.loaded)
                OutlinedButton(
                  onPressed: bookmarks.syncing
                      ? null
                      : () async {
                          try {
                            await bookmarks.synchronize();
                          } catch (_) {}
                        },
                  child: const Text('Дахин синк хийх'),
                ),
              if (bookmarks.loaded && items.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Хадгалсан манга алга.'),
                ),
              for (final item in expanded ? items : items.take(6))
                ListTile(
                  key: ValueKey('account-bookmark-${item.seriesId}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    item.title ?? catalog.find(item.seriesId)?.title ?? 'Манга',
                  ),
                  onTap: () => context.push(
                    MangaDetailRoutes.location(HomeRoutes.home, item.seriesId),
                  ),
                  trailing: IconButton(
                    tooltip: 'Хадгалснаас хасах',
                    icon: const Icon(Icons.bookmark_remove_outlined),
                    onPressed: () async {
                      try {
                        await bookmarks.setSaved(item.seriesId, false);
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(ApiFailure.from(e).message)),
                          );
                        }
                      }
                    },
                  ),
                ),
              if (!expanded && items.length > 6)
                TextButton(
                  onPressed: () => _all(context),
                  child: const Text('Бүгдийг харах'),
                ),
            ],
          ),
        );
      },
    );
  }
}

class AccountHistoryPanel extends ConsumerWidget {
  const AccountHistoryPanel({super.key, this.ownerId});
  final String? ownerId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(accountSnapshotProvider);
    if (ownerId != null && data?.identity.id != ownerId) {
      return const SizedBox.shrink();
    }
    final items = data?.historyPreview ?? const <AccountHistoryPreview>[];
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Сүүлд уншсан', style: Theme.of(context).textTheme.titleMedium),
          for (final item in items)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(item.title ?? 'Манга'),
              subtitle: item.number == null
                  ? null
                  : Text('Бүлэг ${chapterNumberLabel(item.number!)}'),
              onTap: () => context.push(
                MangaDetailRoutes.location(HomeRoutes.home, item.seriesId),
              ),
            ),
        ],
      ),
    );
  }
}
