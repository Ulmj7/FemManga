import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/catalog.dart';
import '../../core/catalog_loader.dart';
import '../../core/network/api_failure.dart';
import 'admin_api.dart';

const _sections = {
  'HERO': ('Featured carousel', 8),
  'NEW_RELEASE': ('New releases', 10),
  'LATEST_CHAPTER': ('Latest chapters', 10),
  'RECOMMENDED': ('Recommendations', 10),
  'COMPLETED': ('Completed', 10),
  'TOP_PICKS': ('Top picks', 5),
  'MANHWA_RANK': ('Manhwa ranks · Rank tab top 3', 3),
};

class AdminHomePage extends ConsumerStatefulWidget {
  const AdminHomePage({
    super.key,
    required this.api,
    required this.accountId,
    required this.manga,
  });

  final AdminApi api;
  final String accountId;
  final List<MangaDetailData> manga;

  @override
  ConsumerState<AdminHomePage> createState() => _AdminHomePageState();
}

class _AdminHomePageState extends ConsumerState<AdminHomePage> {
  final _announcement = TextEditingController();
  final _modes = <String, String>{};
  final _picks = <String, List<String>>{};
  String? _announcementId, _error;
  bool _loading = true, _saving = false, _continueReading = true, _notes = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _announcement.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final layout = await widget.api.homeLayout(widget.accountId);
      if (!mounted) return;
      final sections = layout['sections'] as Map;
      setState(() {
        for (final key in _sections.keys) {
          final section = sections[key] as Map?;
          _modes[key] = section?['mode'] as String? ?? 'auto';
          _picks[key] = List<String>.from(section?['seriesIds'] as List? ?? []);
        }
        _continueReading = layout['continueReading'] != false;
        _notes = layout['readerNotes'] != false;
        final note = layout['announcement'] as Map?;
        _announcementId = note?['seriesId'] as String?;
        _announcement.text = note?['text'] as String? ?? '';
        _loading = false;
      });
    } catch (error) {
      if (mounted) setState(() => _error = ApiFailure.from(error).message);
    }
  }

  Future<void> _save() async {
    final text = _announcement.text.trim();
    if (text.isNotEmpty && _announcementId == null) {
      setState(() => _error = 'Choose a manhwa for the announcement.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.api.saveHomeLayout({
        'sections': {
          for (final key in _sections.keys)
            key: {'mode': _modes[key], 'seriesIds': _picks[key]},
        },
        'continueReading': _continueReading,
        'readerNotes': _notes,
        'announcement': text.isEmpty
            ? null
            : {'seriesId': _announcementId, 'text': text},
      }, widget.accountId);
      if (!mounted) return;
      await ref.read(catalogLoaderProvider)?.refresh();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Home published')));
      }
    } catch (error) {
      if (mounted) setState(() => _error = ApiFailure.from(error).message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _add(String section) async {
    final selected = _picks[section]!;
    final candidates = widget.manga.where(
      (manga) => !selected.contains(manga.id),
    );
    final id = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Choose manhwa'),
        children: [
          for (final manga in candidates)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, manga.id),
              child: Text(manga.title),
            ),
          if (candidates.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No more titles'),
            ),
        ],
      ),
    );
    if (id != null && mounted) setState(() => selected.add(id));
  }

  void _move(List<String> items, int index, int destination) {
    setState(() {
      final item = items.removeAt(index);
      items.insert(destination, item);
    });
  }

  Widget _section(
    String key,
    String name,
    int limit,
    Map<String, String> titles,
  ) {
    final items = _picks[key]!;
    return ExpansionTile(
      title: Text(name),
      subtitle: Text(switch (_modes[key]) {
        'hidden' => 'Hidden',
        'manual' => '${items.length} selected',
        _ => 'Automatic',
      }),
      children: [
        Padding(
          // Room above the field so its floating label is not clipped.
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: DropdownButtonFormField<String>(
            key: ValueKey('$key-${_modes[key]}'),
            initialValue: _modes[key],
            decoration: const InputDecoration(
              labelText: 'Visibility and content',
            ),
            items: const [
              DropdownMenuItem(value: 'auto', child: Text('Automatic')),
              DropdownMenuItem(value: 'manual', child: Text('Select titles')),
              DropdownMenuItem(value: 'hidden', child: Text('Hidden')),
            ],
            onChanged: _saving
                ? null
                : (value) => setState(() => _modes[key] = value!),
          ),
        ),
        if (_modes[key] == 'manual') ...[
          if (key == 'COMPLETED')
            const ListTile(
              subtitle: Text(
                'Only manhwa marked Completed appear in this row.',
              ),
            ),
          for (var index = 0; index < items.length; index++)
            ListTile(
              title: Text(titles[items[index]] ?? 'Unavailable manhwa'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Move up',
                    onPressed: _saving || index == 0
                        ? null
                        : () => _move(items, index, index - 1),
                    icon: const Icon(Icons.keyboard_arrow_up),
                  ),
                  IconButton(
                    tooltip: 'Move down',
                    onPressed: _saving || index == items.length - 1
                        ? null
                        : () => _move(items, index, index + 1),
                    icon: const Icon(Icons.keyboard_arrow_down),
                  ),
                  IconButton(
                    tooltip: 'Remove from section',
                    onPressed: _saving
                        ? null
                        : () => setState(() => items.removeAt(index)),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
          TextButton.icon(
            onPressed: _saving || items.length >= limit
                ? null
                : () => _add(key),
            icon: const Icon(Icons.add),
            label: const Text('Add title'),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final titles = {for (final manga in widget.manga) manga.id: manga.title};
    return Scaffold(
      appBar: AppBar(title: const Text('Manage Home')),
      body: _loading
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : TextButton(onPressed: _load, child: Text(_error!)),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    for (final entry in _sections.entries)
                      _section(
                        entry.key,
                        entry.value.$1,
                        entry.value.$2,
                        titles,
                      ),
                    SwitchListTile(
                      title: const Text('Continue reading'),
                      value: _continueReading,
                      onChanged: _saving
                          ? null
                          : (value) => setState(() => _continueReading = value),
                    ),
                    SwitchListTile(
                      title: const Text('Reader notes'),
                      value: _notes,
                      onChanged: _saving
                          ? null
                          : (value) => setState(() => _notes = value),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          TextField(
                            controller: _announcement,
                            enabled: !_saving,
                            maxLength: 500,
                            maxLines: 3,
                            decoration: const InputDecoration(
                              labelText: 'Home announcement',
                            ),
                          ),
                          DropdownButtonFormField<String>(
                            initialValue: titles.containsKey(_announcementId)
                                ? _announcementId
                                : null,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Linked manhwa',
                            ),
                            items: [
                              for (final manga in titles.entries)
                                DropdownMenuItem(
                                  value: manga.key,
                                  child: Text(manga.value),
                                ),
                            ],
                            onChanged: _saving
                                ? null
                                : (id) => setState(() => _announcementId = id),
                          ),
                          if (_error case final error?)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(
                                error,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _saving ? null : _save,
                            child: Text(
                              _saving ? 'Publishing…' : 'Publish Home',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
