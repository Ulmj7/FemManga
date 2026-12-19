import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/catalog.dart';
import '../../core/catalog_loader.dart';
import '../../core/home_feed_data.dart';
import '../auth/auth_navigation.dart';
import 'admin_api.dart';
import 'admin_editor.dart';
import 'admin_home_page.dart';
import 'admin_media_page.dart';
import 'admin_orders_page.dart';
import 'admin_schedule_page.dart';
import 'admin_series_page.dart';
import 'admin_users_page.dart';

class AdminPage extends ConsumerWidget {
  const AdminPage({super.key});

  Future<void> _manage(
    BuildContext context,
    AdminApi api,
    String accountId,
    String seriesId,
  ) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          AdminSeriesPage(api: api, accountId: accountId, seriesId: seriesId),
    ),
  );

  Future<void> _add(
    BuildContext context,
    WidgetRef ref,
    AdminApi api,
    String accountId,
  ) async {
    final id = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AdminEditor(api: api, accountId: accountId),
    );
    if (!context.mounted || id == null) return;
    unawaited(ref.read(catalogLoaderProvider)?.refresh());
    await _manage(context, api, accountId, id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authSessionProvider);
    final loader = ref.watch(catalogLoaderProvider);
    final api = ref.watch(adminApiProvider);
    final accountId = session.user?.id;
    final canEdit = api != null && accountId != null;
    final catalog = ref.watch(catalogProvider);
    final manga = [...catalog.manga]
      ..sort((first, second) => first.title.compareTo(second.title));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Novelle Admin'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => AuthNavigation.signOut(context, ref),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: manga.length + 2,
              itemBuilder: (_, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (session.user case final user?)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(user.email),
                        ),
                      ListTile(
                        title: const Text('Manhwa'),
                        trailing: loader == null
                            ? null
                            : IconButton(
                                tooltip: 'Refresh catalog',
                                onPressed: () => loader.refresh(),
                                icon: const Icon(Icons.refresh),
                              ),
                      ),
                      if (canEdit)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: FilledButton.icon(
                            onPressed: () => _add(context, ref, api, accountId),
                            icon: const Icon(Icons.add),
                            label: const Text('Add manhwa'),
                          ),
                        ),
                      if (catalog.home.state == FeedState.loading)
                        const LinearProgressIndicator(),
                      if (loader?.homeError case final error?)
                        ListTile(title: Text(error)),
                      if (manga.isEmpty &&
                          catalog.home.state == FeedState.ready)
                        const ListTile(title: Text('No titles in the catalog')),
                    ],
                  );
                }
                if (index <= manga.length) {
                  final series = manga[index - 1];
                  final cover = series.cover;
                  return ListTile(
                    leading: cover == null || cover.asset
                        ? const Icon(Icons.auto_stories_outlined)
                        : Image.network(
                            cover.location,
                            width: 40,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const Icon(Icons.auto_stories_outlined),
                          ),
                    title: Text(series.title),
                    subtitle: canEdit
                        ? Text(
                            series.adult
                                ? '18+ · Manage chapters'
                                : 'Manage chapters',
                          )
                        : null,
                    trailing: canEdit ? const Icon(Icons.chevron_right) : null,
                    onTap: canEdit
                        ? () => _manage(context, api, accountId, series.id)
                        : null,
                  );
                }
                if (!canEdit) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Divider(height: 24),
                    _OrdersTile(api: api, accountId: accountId),
                    ListTile(
                      leading: const Icon(Icons.group_outlined),
                      title: const Text('Manage Users'),
                      subtitle: const Text(
                        'Search users and grant reading access',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              AdminUsersPage(api: api, accountId: accountId),
                        ),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.calendar_month_outlined),
                      title: const Text('Manage Schedule'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => AdminSchedulePage(
                            api: api,
                            accountId: accountId,
                            manga: manga,
                          ),
                        ),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.dashboard_customize_outlined),
                      title: const Text('Manage Home'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => AdminHomePage(
                            api: api,
                            accountId: accountId,
                            manga: manga,
                          ),
                        ),
                      ),
                    ),
                    for (final effects in [false, true])
                      ListTile(
                        leading: Icon(
                          effects
                              ? Icons.toll_outlined
                              : Icons.video_library_outlined,
                        ),
                        title: Text(
                          effects ? 'Profile prices' : 'Manage Reels',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => AdminMediaPage(
                              api: api,
                              accountId: accountId,
                              series: manga,
                              effects: effects,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _OrdersTile extends StatefulWidget {
  const _OrdersTile({required this.api, required this.accountId});

  final AdminApi api;
  final String accountId;

  @override
  State<_OrdersTile> createState() => _OrdersTileState();
}

class _OrdersTileState extends State<_OrdersTile> {
  late Future<int> _waiting = _count();

  Future<int> _count() =>
      widget.api.orders(widget.accountId).then((result) => result.pendingCount);

  Future<void> _open() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            AdminOrdersPage(api: widget.api, accountId: widget.accountId),
      ),
    );
    if (!mounted) return;
    final waiting = _count();
    setState(() {
      _waiting = waiting;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<int>(
    future: _waiting,
    builder: (context, snapshot) {
      final waiting = snapshot.data ?? 0;
      return ListTile(
        leading: Badge(
          isLabelVisible: waiting > 0,
          label: Text('$waiting'),
          child: const Icon(Icons.receipt_long_outlined),
        ),
        title: const Text('Purchase requests'),
        subtitle: Text(
          snapshot.hasError
              ? 'Could not load the requests'
              : waiting == 0
              ? 'Approve Premium plans readers buy'
              : waiting == 1
              ? '1 request is waiting'
              : '$waiting requests are waiting',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: _open,
      );
    },
  );
}
