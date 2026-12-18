import 'package:flutter/material.dart';

import '../../core/catalog.dart';
import '../../core/network/api_failure.dart';
import 'admin_api.dart';

class AdminSchedulePage extends StatefulWidget {
  const AdminSchedulePage({
    super.key,
    required this.api,
    required this.accountId,
    required this.manga,
  });

  final AdminApi api;
  final String accountId;
  final List<MangaDetailData> manga;

  @override
  State<AdminSchedulePage> createState() => _AdminSchedulePageState();
}

class _AdminSchedulePageState extends State<AdminSchedulePage> {
  late Future<List<AdminRelease>> _releases = _fetch();
  bool _deleting = false;

  Future<List<AdminRelease>> _fetch() => widget.api.schedule(widget.accountId);

  void _reload() {
    final releases = _fetch();
    setState(() {
      _releases = releases;
    });
  }

  Future<void> _edit([AdminRelease? release]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReleaseEditor(
        api: widget.api,
        accountId: widget.accountId,
        manga: widget.manga,
        release: release,
      ),
    );
    if (mounted && saved == true) _reload();
  }

  Future<void> _delete(AdminRelease release) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove scheduled release?'),
        content: Text('${release.seriesTitle} · ${release.date}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _deleting = true);
    try {
      await widget.api.deleteRelease(release.id, widget.accountId);
      if (mounted) _reload();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_message(error))));
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Manage Schedule'),
      actions: [
        IconButton(
          tooltip: 'Refresh schedule',
          onPressed: _deleting ? null : _reload,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<List<AdminRelease>>(
        future: _releases,
        builder: (context, snapshot) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const Text('Dates use Ulaanbaatar time. Readers see the next 30 days.'),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: _deleting || widget.manga.isEmpty
                    ? null
                    : () => _edit(),
                icon: const Icon(Icons.add),
                label: const Text('Add release'),
              ),
            ),
            if (widget.manga.isEmpty)
              const Text('Add a manhwa before scheduling a release.'),
            if (_deleting ||
                snapshot.connectionState == ConnectionState.waiting)
              const LinearProgressIndicator(),
            if (snapshot.hasError)
              ListTile(title: Text(_message(snapshot.error!))),
            if (snapshot.data case final releases?)
              if (releases.isEmpty)
                const ListTile(title: Text('No scheduled releases'))
              else
                for (final release in releases)
                  ListTile(
                    title: Text(release.seriesTitle),
                    subtitle: Text(
                      [
                        release.date,
                        if (release.description.isNotEmpty) release.description,
                      ].join('\n'),
                    ),
                    onTap: _deleting ? null : () => _edit(release),
                    trailing: IconButton(
                      tooltip: 'Remove release',
                      onPressed: _deleting ? null : () => _delete(release),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ),
          ],
        ),
      ),
    ),
  );
}

String _message(Object error) =>
    error is ApiFailure ? error.message : 'Could not update the schedule.';

class _ReleaseEditor extends StatefulWidget {
  const _ReleaseEditor({
    required this.api,
    required this.accountId,
    required this.manga,
    required this.release,
  });

  final AdminApi api;
  final String accountId;
  final List<MangaDetailData> manga;
  final AdminRelease? release;

  @override
  State<_ReleaseEditor> createState() => _ReleaseEditorState();
}

class _ReleaseEditorState extends State<_ReleaseEditor> {
  late String? _seriesId = widget.release?.seriesId;
  late DateTime? _date = DateTime.tryParse(widget.release?.date ?? '');
  late final _description = TextEditingController(
    text: widget.release?.description,
  );
  bool _saving = false;
  String? _error;

  static String _dateLabel(DateTime date) =>
      date.toIso8601String().split('T').first;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateTime.now().toUtc().add(const Duration(hours: 8));
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? today,
      currentDate: today,
      firstDate: DateTime(1),
      lastDate: DateTime(9999, 12, 31),
    );
    if (mounted && picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.saveRelease(
        id: widget.release?.id,
        accountId: widget.accountId,
        seriesId: _seriesId!,
        date: _dateLabel(_date!),
        description: _description.text.trim(),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = _message(error);
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      scrollable: true,
      title: Text(widget.release == null ? 'Add release' : 'Edit release'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _seriesId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Manhwa'),
            onChanged: _saving ? null : (id) => setState(() => _seriesId = id),
            items: [
              if (widget.release case final release?
                  when !widget.manga.any(
                    (manga) => manga.id == release.seriesId,
                  ))
                DropdownMenuItem(
                  value: release.seriesId,
                  child: Text(
                    release.seriesTitle,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              for (final manga in widget.manga)
                DropdownMenuItem(
                  value: manga.id,
                  child: Text(manga.title, overflow: TextOverflow.ellipsis),
                ),
            ],
          ),
          OutlinedButton.icon(
            onPressed: _saving ? null : _pickDate,
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text(
              _date == null ? 'Choose release date' : _dateLabel(_date!),
            ),
          ),
          TextField(
            controller: _description,
            enabled: !_saving,
            maxLength: 300,
            decoration: const InputDecoration(
              labelText: 'Release note (optional)',
            ),
          ),
          if (_saving) const LinearProgressIndicator(),
          if (_error case final error?)
            Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving || _seriesId == null || _date == null
              ? null
              : _save,
          child: const Text('Save'),
        ),
      ],
    ),
  );
}
