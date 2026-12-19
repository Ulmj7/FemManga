import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/catalog.dart';
import '../../core/catalog_loader.dart';
import '../../core/network/api_failure.dart';
import 'admin_api.dart';
import 'admin_editor.dart';

class AdminSeriesPage extends ConsumerStatefulWidget {
  const AdminSeriesPage({
    super.key,
    required this.api,
    required this.accountId,
    required this.seriesId,
  });

  final AdminApi api;
  final String accountId;
  final String seriesId;

  @override
  ConsumerState<AdminSeriesPage> createState() => _AdminSeriesPageState();
}

class _AdminSeriesPageState extends ConsumerState<AdminSeriesPage> {
  late Future<AdminSeries> _series = _load();
  bool _deleting = false;

  Future<AdminSeries> _load() =>
      widget.api.series(widget.seriesId, widget.accountId);

  void _reload() {
    final next = _load();
    setState(() {
      _series = next;
    });
  }

  Future<void> _refreshCatalog() async {
    final loader = ref.read(catalogLoaderProvider);
    loader?.retryDetail(widget.seriesId);
    await loader?.refresh();
  }

  Future<void> _openEditor({AdminSeries? series}) async {
    final saved = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AdminEditor(
        api: widget.api,
        accountId: widget.accountId,
        seriesId: widget.seriesId,
        series: series,
        chapter: series == null,
      ),
    );
    if (!mounted || saved == null) return;
    _reload();
    await _refreshCatalog();
  }

  Future<void> _delete(AdminSeries series, {AdminChapter? chapter}) async {
    final label = chapter == null
        ? series.title
        : 'Chapter ${chapterNumberLabel(chapter.number)}';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete $label?'),
        content: Text(
          chapter == null
              ? 'This permanently deletes the manhwa, its chapters, and any linked reels.'
              : 'This permanently removes the chapter and its pages from the reader.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _deleting) return;
    setState(() => _deleting = true);
    try {
      if (chapter == null) {
        await widget.api.deleteSeries(widget.seriesId, widget.accountId);
      } else {
        await widget.api.deleteChapter(chapter.id, widget.accountId);
      }
      if (!mounted) return;
      if (chapter != null) _reload();
      await _refreshCatalog();
      if (mounted && chapter == null) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(ApiFailure.from(error).message)));
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<AdminSeries>(
    future: _series,
    builder: (context, snapshot) {
      final series = snapshot.data;
      return PopScope(
        canPop: !_deleting,
        child: Scaffold(
          appBar: AppBar(
            title: Text(series?.title ?? 'Manhwa'),
            actions: [
              IconButton(
                tooltip: 'Refresh chapters',
                onPressed: _deleting ? null : _reload,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: switch (snapshot) {
                AsyncSnapshot(hasError: true, :final error) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(ApiFailure.from(error!).message),
                ),
                _ when series == null => const CircularProgressIndicator(),
                _ => ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_deleting ||
                        snapshot.connectionState == ConnectionState.waiting)
                      const LinearProgressIndicator(),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: FilledButton.icon(
                        onPressed: _deleting ? null : () => _openEditor(),
                        icon: const Icon(Icons.upload_file_outlined),
                        label: const Text('Upload chapter'),
                      ),
                    ),
                    if (series.adult)
                      const ListTile(
                        key: ValueKey('admin-series-adult-note'),
                        leading: Icon(Icons.eighteen_up_rating_outlined),
                        title: Text('18+ manhwa'),
                        subtitle: Text(
                          'Hidden from readers you have not approved as adults.',
                        ),
                      ),
                    if (series.description.isNotEmpty)
                      ListTile(
                        title: const Text('Description'),
                        subtitle: Text(series.description),
                      ),
                    ListTile(
                      leading: const Icon(Icons.edit_outlined),
                      title: const Text('Edit manhwa'),
                      onTap: _deleting
                          ? null
                          : () => _openEditor(series: series),
                    ),
                    ListTile(
                      leading: const Icon(Icons.delete_outline),
                      title: const Text('Delete manhwa'),
                      onTap: _deleting ? null : () => _delete(series),
                    ),
                    const Divider(),
                    const ListTile(title: Text('Chapters')),
                    if (series.chapters.isEmpty)
                      const ListTile(title: Text('No chapters published')),
                    for (final chapter in series.chapters)
                      ListTile(
                        key: ValueKey(chapter.id),
                        title: Text(
                          'Chapter ${chapterNumberLabel(chapter.number)}',
                        ),
                        subtitle: Text(chapter.title),
                        trailing: IconButton(
                          tooltip:
                              'Delete chapter ${chapterNumberLabel(chapter.number)}',
                          onPressed: _deleting
                              ? null
                              : () => _delete(series, chapter: chapter),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ),
                  ],
                ),
              },
            ),
          ),
        ),
      );
    },
  );
}
