import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/catalog.dart';
import '../../core/network/api_failure.dart';
import 'admin_api.dart';

class AdminEditor extends StatefulWidget {
  const AdminEditor({
    super.key,
    required this.api,
    required this.accountId,
    this.series,
  });

  final AdminApi api;
  final String accountId;
  final MangaDetailData? series;

  @override
  State<AdminEditor> createState() => _AdminEditorState();
}

class _AdminEditorState extends State<AdminEditor> {
  final _picker = ImagePicker();
  final _title = TextEditingController();
  final _number = TextEditingController();
  final _chapterTitle = TextEditingController();
  late final _description = TextEditingController(
    text: widget.series?.description,
  );
  List<XFile> _images = const [];
  String? _error;
  bool _busy = false;
  bool get _editing => widget.series != null;

  @override
  void dispose() {
    _title.dispose();
    _number.dispose();
    _chapterTitle.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() => _busy = true);
    try {
      final images = _editing
          ? [?(await _picker.pickImage(source: ImageSource.gallery))]
          : await _picker.pickMultiImage();
      if (mounted && images.isNotEmpty) {
        setState(() {
          _images = images;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not open the photo picker.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final number = double.tryParse(_number.text.trim());
    if (!_editing &&
        (title.isEmpty ||
            number == null ||
            !number.isFinite ||
            number < 0 ||
            number > 100000 ||
            _images.isEmpty ||
            _images.length > 500)) {
      setState(() {
        _error =
            'Enter a series title, a chapter number from 0 to 100,000, '
            'and choose 1–500 page images.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.series case final series?) {
        await widget.api.edit(
          seriesId: series.id,
          description: _description.text,
          cover: _images.firstOrNull,
          accountId: widget.accountId,
        );
      } else {
        await widget.api.upload(
          seriesTitle: title,
          chapterNumber: _number.text.trim(),
          chapterTitle: _chapterTitle.text.trim(),
          pages: _images,
          accountId: widget.accountId,
        );
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error is ApiFailure
              ? error.message
              : 'Could not read the selected images.';
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      scrollable: true,
      title: Text(widget.series?.title ?? 'Upload a chapter'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_editing)
            TextField(
              controller: _description,
              enabled: !_busy,
              decoration: const InputDecoration(labelText: 'Introduction'),
              maxLength: 8000,
              minLines: 3,
              maxLines: 7,
            )
          else ...[
            TextField(
              controller: _title,
              enabled: !_busy,
              decoration: const InputDecoration(labelText: 'Series title'),
              maxLength: 150,
            ),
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
          OutlinedButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(Icons.photo_library_outlined),
            label: Text(_editing ? 'Choose cover' : 'Choose page images'),
          ),
          if (_images.isNotEmpty)
            Text(
              _editing
                  ? _images.single.name
                  : '${_images.length} pages selected',
            ),
          if (_busy) const LinearProgressIndicator(),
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
          child: Text(_editing ? 'Save' : 'Publish'),
        ),
      ],
    ),
  );
}
