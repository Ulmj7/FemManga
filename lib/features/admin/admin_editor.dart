import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/network/api_failure.dart';
import 'admin_api.dart';
import 'chapter_folder.dart';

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
  String? _error;
  bool _busy = false;
  static const _statuses = {
    'ongoing': 'Ongoing',
    'completed': 'Completed',
    'hiatus': 'On hiatus',
    'incomplete': 'Incomplete',
  };
  late String _status = widget.series?.status ?? 'ongoing';
  bool get _editing => widget.series != null;

  @override
  void dispose() {
    unawaited(_folder?.discard());
    _title.dispose();
    _number.dispose();
    _chapterTitle.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pick({bool folder = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final selection = folder ? await ChapterFolder.pick() : null;
      final images = folder
          ? selection?.pages ?? const <PlatformFile>[]
          : widget.chapter
          ? await FilePicker.pickFiles(
              type: FileType.custom,
              allowedExtensions: _imageExtensions,
            )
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
      setState(() {
        _folder = selection;
        _images = images;
      });
      await previous?.discard();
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
          cover: _images.firstOrNull,
          accountId: widget.accountId,
        );
      } else if (widget.chapter) {
        await widget.api.upload(
          seriesId: id!,
          chapterNumber: _number.text.trim(),
          chapterTitle: _chapterTitle.text.trim(),
          pages: _images,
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
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(_editing ? 'Choose cover' : 'Choose page images'),
            ),
          if (widget.chapter &&
              !kIsWeb &&
              defaultTargetPlatform == TargetPlatform.android)
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _pick(folder: true),
              icon: const Icon(Icons.folder_open_outlined),
              label: const Text('Choose chapter folder'),
            ),
          if (_images.isNotEmpty)
            Text(
              _editing
                  ? _images.single.name
                  : '${_images.length} pages selected',
            ),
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
