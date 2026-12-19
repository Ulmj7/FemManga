import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/network/api_failure.dart';
import 'admin_api.dart';
import 'chapter_folder.dart';
import 'chapter_images.dart';

class AdminEditor extends StatefulWidget {
  const AdminEditor({
    super.key,
    required this.api,
    required this.accountId,
    this.seriesId,
    this.series,
    this.chapter = false,
  });

  final AdminApi api;
  final String accountId;
  final String? seriesId;
  final AdminSeries? series;
  final bool chapter;

  @override
  State<AdminEditor> createState() => _AdminEditorState();
}

class _AdminEditorState extends State<AdminEditor> {
  static const _imageExtensions = ['jpg', 'jpeg', 'png', 'webp'];
  late final _title = TextEditingController(text: widget.series?.title);
  final _number = TextEditingController();
  final _chapterTitle = TextEditingController();
  late final _description = TextEditingController(
    text: widget.series?.description,
  );
  List<PlatformFile> _images = const [];
  ChapterFolder? _folder;
  double? _uploadProgress;
  String? _error, _notice;
  bool _busy = false;
  static const _statuses = {
    'ongoing': 'Ongoing',
    'completed': 'Completed',
    'hiatus': 'On hiatus',
    'incomplete': 'Incomplete',
  };
  late String _status = widget.series?.status ?? 'ongoing';
  late bool _adult = widget.series?.adult ?? false;
  bool get _editing => widget.series != null;

  @override
  void dispose() {
    unawaited(_folder?.discard());
    unawaited(ChapterImages.discard(_images));
    _title.dispose();
    _number.dispose();
    _chapterTitle.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pick({bool folder = false}) async {
    if (widget.chapter && !folder) return _pickImages();
    setState(() {
      _busy = true;
      _error = _notice = null;
    });
    try {
      final selection = folder ? await ChapterFolder.pick() : null;
      final images = folder
          ? selection?.pages ?? const <PlatformFile>[]
          : [
              ?await FilePicker.pickFile(
                type: FileType.custom,
                allowedExtensions: _imageExtensions,
              ),
            ];
      if (!mounted) {
        await selection?.discard();
        return;
      }
      if (images.isEmpty) return;
      final previous = _folder;
      final replaced = _images;
      setState(() {
        _folder = selection;
        _images = folder ? _ordered(images) : images;
      });
      await previous?.discard();
      // Cleanup runs in the background; the dialog need not wait for it.
      if (previous == null) unawaited(ChapterImages.discard(replaced));
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error is PlatformException && error.code == 'invalid_folder'
              ? error.message
              : folder
              ? 'Could not read the chapter folder.'
              : 'Could not select image files.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// A folder keeps its file order, the way the server would sort it.
  static List<PlatformFile> _ordered(Iterable<PlatformFile> pages) =>
      pages.toList()..sort((a, b) => comparePageNames(a.name, b.name));

  /// Gallery picks add to the chapter in tap order, so a long one can come in
  /// batches. The gallery hides file names, so the strip's order is the order.
  Future<void> _pickImages() async {
    setState(() {
      _busy = true;
      _error = _notice = null;
    });
    try {
      final (:pages, :skipped) = await ChapterImages.pick();
      if (!mounted) {
        unawaited(ChapterImages.discard(pages));
        return;
      }
      final folder = _folder;
      final kept = folder == null ? _images : const <PlatformFile>[];
      final names = {for (final page in kept) page.name};
      final added = [
        for (final page in pages)
          if (names.add(page.name)) page,
      ];
      final repeated = pages.length - added.length;
      setState(() {
        if (added.isNotEmpty) {
          _folder = null;
          _images = [...kept, ...added];
        }
        _notice = [
          if (skipped > 0)
            'Skipped $skipped ${skipped == 1 ? 'file that is' : 'files that are'} '
                'not JPG, PNG or WebP.',
          if (repeated > 0)
            'Skipped $repeated already chosen '
                '${repeated == 1 ? 'image' : 'images'}.',
        ].join(' ');
        if (_notice!.isEmpty) _notice = null;
      });
      // Cleanup runs in the background; the dialog need not wait for it.
      unawaited(
        ChapterImages.discard(pages.where((page) => !added.contains(page))),
      );
      if (added.isNotEmpty && folder != null) unawaited(folder.discard());
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not open your images.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearPages() async {
    final folder = _folder, pages = _images;
    setState(() {
      _folder = null;
      _images = const [];
      _notice = null;
    });
    if (folder != null) unawaited(folder.discard());
    unawaited(ChapterImages.discard(pages));
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final number = double.tryParse(_number.text.trim());
    if (widget.chapter &&
        (number == null ||
            !number.isFinite ||
            number < 0 ||
            number > 100000 ||
            _images.isEmpty ||
            _images.length > 500)) {
      setState(() {
        _error =
            'Enter a chapter number from 0 to 100,000 '
            'and choose 1–500 page images.';
      });
      return;
    }
    if (!widget.chapter && title.isEmpty) {
      setState(() => _error = 'Enter a manhwa title.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      String? id = widget.seriesId;
      if (_editing) {
        await widget.api.edit(
          seriesId: id!,
          title: title,
          description: _description.text,
          status: _status,
          adult: _adult,
          cover: _images.firstOrNull,
          accountId: widget.accountId,
        );
      } else if (widget.chapter) {
        await widget.api.upload(
          seriesId: id!,
          chapterNumber: _number.text.trim(),
          chapterTitle: _chapterTitle.text.trim(),
          // Upload in the order the strip shows, whatever the files are called.
          pages: numberedPages(_images),
          accountId: widget.accountId,
          onProgress: (sent, total) {
            if (mounted && total > 0) {
              setState(() => _uploadProgress = sent / total);
            }
          },
        );
      } else {
        id = await widget.api.createSeries(
          title: title,
          description: _description.text,
          adult: _adult,
          accountId: widget.accountId,
        );
      }
      if (!mounted) return;
      Navigator.pop(context, id);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error is ApiFailure
              ? error.message
              : 'Could not save. Check the selected images and try again.';
          _busy = false;
          _uploadProgress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      scrollable: true,
      title: Text(
        widget.chapter
            ? 'Upload chapter'
            : _editing
            ? 'Edit manhwa'
            : 'Add manhwa',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.chapter) ...[
            TextField(
              controller: _title,
              enabled: !_busy,
              decoration: const InputDecoration(labelText: 'Manhwa title'),
              maxLength: 150,
            ),
            TextField(
              controller: _description,
              enabled: !_busy,
              decoration: const InputDecoration(labelText: 'Description'),
              maxLength: 8000,
              minLines: 3,
              maxLines: 7,
            ),
            if (_editing)
              DropdownButtonFormField<String>(
                initialValue: _statuses.containsKey(_status)
                    ? _status
                    : 'ongoing',
                decoration: const InputDecoration(
                  labelText: 'Publication status',
                ),
                items: [
                  for (final status in _statuses.entries)
                    DropdownMenuItem(
                      value: status.key,
                      child: Text(status.value),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _status = value!),
              ),
            SwitchListTile(
              key: const ValueKey('admin-series-adult'),
              contentPadding: EdgeInsets.zero,
              title: const Text('18+ manhwa'),
              subtitle: const Text(
                'Only readers you approve as adults can find and read it.',
              ),
              value: _adult,
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _adult = value),
            ),
          ] else ...[
            TextField(
              controller: _number,
              enabled: !_busy,
              decoration: const InputDecoration(labelText: 'Chapter number'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            TextField(
              controller: _chapterTitle,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'Chapter title (optional)',
              ),
              maxLength: 150,
            ),
          ],
          if (_editing || widget.chapter)
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _pick(),
              icon: Icon(
                widget.chapter && _images.isNotEmpty && _folder == null
                    ? Icons.add_photo_alternate_outlined
                    : Icons.photo_library_outlined,
              ),
              label: Text(
                _editing
                    ? 'Choose cover'
                    : _images.isNotEmpty && _folder == null
                    ? 'Add more images'
                    : 'Choose page images',
              ),
            ),
          if (widget.chapter &&
              !kIsWeb &&
              defaultTargetPlatform == TargetPlatform.android) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _pick(folder: true),
              icon: const Icon(Icons.folder_open_outlined),
              label: const Text('Choose chapter folder'),
            ),
          ],
          if (_images.isNotEmpty && _editing) Text(_images.single.name),
          if (_images.isNotEmpty && widget.chapter) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _images.length == 1
                        ? '1 page selected'
                        : '${_images.length} pages selected',
                  ),
                ),
                TextButton(
                  onPressed: _busy ? null : _clearPages,
                  child: const Text('Clear'),
                ),
              ],
            ),
            _PageStrip(
              pages: _images,
              enabled: !_busy,
              onReorder: (from, to) => setState(() {
                final pages = [..._images];
                pages.insert(to, pages.removeAt(from));
                _images = pages;
              }),
              onRemove: (page) {
                setState(() => _images = [..._images]..remove(page));
                if (_folder == null) unawaited(ChapterImages.discard([page]));
              },
            ),
            Text(
              'Hold and drag a page to move it. Pages upload in this order.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (_notice case final notice?)
            Text(notice, style: Theme.of(context).textTheme.bodySmall),
          if (_busy)
            LinearProgressIndicator(
              value: _uploadProgress == 1 ? null : _uploadProgress,
            ),
          if (_busy && _uploadProgress == 1) const Text('Validating pages…'),
          if (_error case final error?)
            Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(
            widget.chapter
                ? 'Publish'
                : _editing
                ? 'Save'
                : 'Create',
          ),
        ),
      ],
    ),
  );
}

/// The chosen pages in upload order, numbered as readers will see them.
class _PageStrip extends StatelessWidget {
  const _PageStrip({
    required this.pages,
    required this.enabled,
    required this.onReorder,
    required this.onRemove,
  });

  final List<PlatformFile> pages;
  final bool enabled;
  final ReorderCallback onReorder;
  final ValueChanged<PlatformFile> onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // A dialog sizes itself from its content's width, which a lazy list cannot
    // report; a fixed width answers that, and the column still stretches it.
    return SizedBox(
      width: 280,
      height: 104,
      child: ReorderableListView.builder(
        key: const ValueKey('chapter-page-strip'),
        scrollDirection: Axis.horizontal,
        buildDefaultDragHandles: false,
        itemCount: pages.length,
        onReorderItem: enabled ? onReorder : (_, _) {},
        itemBuilder: (context, index) {
          final page = pages[index];
          final path = kIsWeb ? null : page.path;
          return Padding(
            key: ObjectKey(page),
            padding: const EdgeInsets.only(right: 6, top: 4, bottom: 4),
            child: ReorderableDelayedDragStartListener(
              index: index,
              enabled: enabled,
              // No tooltip: on phones it would claim the hold that starts a drag.
              child: Semantics(
                key: ValueKey('page-name:${page.name}'),
                label: 'Page ${index + 1}, ${page.name}',
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    width: 64,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ColoredBox(color: scheme.surfaceContainerHighest),
                        if (path != null && path.isNotEmpty)
                          Image.file(
                            File(path),
                            fit: BoxFit.cover,
                            cacheWidth: 128,
                            errorBuilder: (_, _, _) =>
                                const Icon(Icons.broken_image_outlined),
                          ),
                        Align(
                          alignment: Alignment.bottomLeft,
                          child: _Badge(child: Text('${index + 1}')),
                        ),
                        Align(
                          alignment: Alignment.topRight,
                          child: Semantics(
                            button: true,
                            label: 'Remove page ${index + 1}',
                            child: InkWell(
                              key: ValueKey('remove-page-$index'),
                              onTap: enabled ? () => onRemove(page) : null,
                              child: const _Badge(
                                child: Icon(Icons.close, size: 14),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.all(3),
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .7),
      borderRadius: BorderRadius.circular(4),
    ),
    child: IconTheme.merge(
      data: const IconThemeData(color: Colors.white),
      child: DefaultTextStyle.merge(
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
        child: child,
      ),
    ),
  );
}
