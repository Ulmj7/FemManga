import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/catalog.dart';
import '../../core/catalog_loader.dart';
import '../../core/home_feed_data.dart';
import '../auth/auth_navigation.dart';
import 'admin_api.dart';
import 'admin_editor.dart';
import 'admin_media_page.dart';

class AdminPage extends ConsumerWidget {
  const AdminPage({super.key});

  Future<void> _openEditor(
    BuildContext context,
    WidgetRef ref,
    AdminApi api,
    String accountId, {
    MangaDetailData? series,
  }) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          AdminEditor(api: api, accountId: accountId, series: series),
    );
    if (!context.mounted || saved != true) return;
    final loader = ref.read(catalogLoaderProvider);
    if (series != null) loader?.retryDetail(series.id);
    await loader?.refresh();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            series == null ? 'Chapter published' : 'Series updated',
          ),
        ),
      );
    }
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
              itemCount: manga.length + 1,
              itemBuilder: (context, index) {
                if (index > 0) {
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
                    trailing: canEdit ? const Icon(Icons.edit_outlined) : null,
                    onTap: canEdit
                        ? () => _openEditor(
                            context,
                            ref,
                            api,
                            accountId,
                            series: series,
                          )
                        : null,
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (session.user case final user?)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(user.email),
                      ),
                    if (canEdit)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: FilledButton.icon(
                          onPressed: () =>
                              _openEditor(context, ref, api, accountId),
                          icon: const Icon(Icons.upload_file_outlined),
                          label: const Text('Upload chapter'),
                        ),
                      ),
                    if (canEdit)
                      for (final effects in [false, true])
                        ListTile(
                          leading: Icon(
                            effects
                                ? Icons.toll_outlined
                                : Icons.video_library_outlined,
                          ),
                          title: Text(
                            effects ? 'Effect prices' : 'Manage Reels',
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
                    ListTile(
                      title: const Text('Reader catalog'),
                      trailing: loader == null
                          ? null
                          : IconButton(
                              tooltip: 'Refresh catalog',
                              onPressed: () => loader.refresh(),
                              icon: const Icon(Icons.refresh),
                            ),
                    ),
                    if (catalog.home.state == FeedState.loading)
                      const LinearProgressIndicator(),
                    if (loader?.homeError case final error?)
                      ListTile(title: Text(error)),
                    if (manga.isEmpty && catalog.home.state == FeedState.ready)
                      const ListTile(title: Text('No titles in the catalog')),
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
