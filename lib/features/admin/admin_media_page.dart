import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/catalog.dart';
import '../../core/network/api_failure.dart';
import '../../core/network/profile_cosmetic_prices.dart';
import 'admin_api.dart';

class AdminMediaPage extends StatefulWidget {
  const AdminMediaPage({
    super.key,
    required this.api,
    required this.accountId,
    required this.series,
    this.effects = false,
  });

  final AdminApi api;
  final String accountId;
  final List<MangaDetailData> series;
  final bool effects;

  @override
  State<AdminMediaPage> createState() => _AdminMediaPageState();
}

class _AdminMediaPageState extends State<AdminMediaPage> {
  Future<List<AdminReel>>? _reels;
  Future<List<ProfileCosmeticPrice>>? _prices;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    if (widget.effects) {
      _prices = widget.api.cosmeticPrices();
    } else {
      _reels = widget.api.reels(widget.accountId);
    }
  }

  Future<void> _change(Future<void> Function() save) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await save();
      if (mounted) setState(_load);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(ApiFailure.from(error).message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _upload() async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReelUpload(
        api: widget.api,
        accountId: widget.accountId,
        series: widget.series,
      ),
    );
    if (mounted && saved == true) setState(_load);
  }

  Future<void> _editPrice(ProfileCosmeticPrice effect) async {
    final price = await showDialog<int>(
      context: context,
      builder: (_) => _PriceEditor(effect: effect),
    );
    if (mounted && price != null && price != effect.price) {
      await _change(
        () => widget.api.setCosmeticPrice(effect.id, price, widget.accountId),
      );
    }
  }

  Widget _list<T>({
    required Future<List<T>> future,
    required String empty,
    required Widget Function(T) tile,
  }) => FutureBuilder<List<T>>(
    future: future,
    builder: (_, snapshot) {
      final items = snapshot.data;
      if (snapshot.hasError) {
        return Center(
          child: TextButton(
            onPressed: () => setState(_load),
            child: Text(
              '${ApiFailure.from(snapshot.error!).message} Try again.',
            ),
          ),
        );
      }
      if (items == null) {
        return const Center(child: CircularProgressIndicator());
      }
      if (items.isEmpty) return Center(child: Text(empty));
      return ListView.builder(
        itemCount: items.length,
        itemBuilder: (_, index) => tile(items[index]),
      );
    },
  );

  String _category(String id) => switch (id.split('.').first) {
    'avatar' => 'Avatar decoration',
    'frame' => 'Frame',
    'effect' => 'Effect',
    'background' => 'Background',
    _ => 'Profile item',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.effects ? 'Profile prices' : 'Manage Reels'),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: _saving ? null : () => setState(_load),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          if (_saving) const LinearProgressIndicator(),
          Expanded(
            child: widget.effects
                ? _list(
                    future: _prices!,
                    empty: 'No profile items are available.',
                    tile: (effect) => ListTile(
                      title: Text(effect.name),
                      subtitle: Text(
                        '${_category(effect.id)} · '
                        '${effect.price == 0 ? 'Free' : '${effect.price} COIN'}',
                      ),
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: _saving ? null : () => _editPrice(effect),
                    ),
                  )
                : _list(
                    future: _reels!,
                    empty: 'No reels have been uploaded.',
                    tile: (reel) => SwitchListTile(
                      title: Text(reel.seriesTitle),
                      subtitle: Text(
                        [
                          if (reel.description != null) reel.description!,
                          reel.visible
                              ? 'Visible in Reels'
                              : 'Excluded from Reels',
                        ].join('\n'),
                      ),
                      value: reel.visible,
                      onChanged: _saving
                          ? null
                          : (visible) => _change(
                              () => widget.api.setReelVisibility(
                                reel.id,
                                visible,
                                widget.accountId,
                              ),
                            ),
                    ),
                  ),
          ),
          if (!widget.effects)
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: _saving || widget.series.isEmpty ? null : _upload,
                icon: const Icon(Icons.video_call_outlined),
                label: const Text('Upload reel'),
              ),
            ),
          if (!widget.effects && widget.series.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: Text('Publish a series before uploading a reel.'),
            ),
        ],
      ),
    ),
  );
}

class _PriceEditor extends StatefulWidget {
  const _PriceEditor({required this.effect});

  final ProfileCosmeticPrice effect;

  @override
  State<_PriceEditor> createState() => _PriceEditorState();
}

class _PriceEditorState extends State<_PriceEditor> {
  late final _price = TextEditingController(text: '${widget.effect.price}');
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.effect.name),
    content: Form(
      key: _form,
      child: TextFormField(
        controller: _price,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Price in COIN'),
        validator: (value) {
          final price = int.tryParse(value?.trim() ?? '');
          return price == null || price < 0 || price > 1000000
              ? 'Enter a whole number from 0 to 1,000,000.'
              : null;
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: widget.effect.price == 0
            ? null
            : () => Navigator.pop(context, 0),
        child: const Text('Make free'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(context, int.parse(_price.text.trim()));
          }
        },
        child: const Text('Save'),
      ),
    ],
  );
}

class _ReelUpload extends StatefulWidget {
  const _ReelUpload({
    required this.api,
    required this.accountId,
    required this.series,
  });

  final AdminApi api;
  final String accountId;
  final List<MangaDetailData> series;

  @override
  State<_ReelUpload> createState() => _ReelUploadState();
}

class _ReelUploadState extends State<_ReelUpload> {
  final _caption = TextEditingController();
  String? _seriesId, _error;
  PlatformFile? _video;
  bool _busy = false;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() => _busy = true);
    try {
      final video = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['mp4'],
      );
      if (mounted && video != null) {
        setState(() {
          _video = video;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not select a video file.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _publish() async {
    final series = _seriesId;
    final video = _video;
    if (series == null || video == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.uploadReel(
        seriesId: series,
        description: _caption.text.trim(),
        video: video,
        accountId: widget.accountId,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = ApiFailure.from(error).message;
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
      title: const Text('Upload reel'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Series'),
            items: [
              for (final series in widget.series)
                DropdownMenuItem(
                  value: series.id,
                  child: Text(series.title, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: _busy
                ? null
                : (value) => setState(() => _seriesId = value),
          ),
          TextField(
            controller: _caption,
            enabled: !_busy,
            maxLength: 500,
            decoration: const InputDecoration(labelText: 'Caption (optional)'),
          ),
          OutlinedButton(
            onPressed: _busy ? null : _pick,
            child: const Text('Choose MP4'),
          ),
          if (_video != null) Text(_video!.name),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (_busy) const LinearProgressIndicator(),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy || _seriesId == null || _video == null
              ? null
              : _publish,
          child: const Text('Publish'),
        ),
      ],
    ),
  );
}
