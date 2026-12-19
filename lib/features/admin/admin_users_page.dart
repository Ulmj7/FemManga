import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/network/api_failure.dart';
import 'admin_api.dart';

String _message(Object error) =>
    error is ApiFailure ? error.message : 'Could not load the users.';

String _accessLabel(AdminUser user) {
  if (user.role == 'ADMIN') return 'Admin · reads every chapter';
  final access = user.access;
  return switch (access.status) {
    'active' =>
      'Reading access until ${access.until}'
          '${access.daysLeft == null ? '' : ' · ${access.daysLeft} days left'}',
    'scheduled' => 'Access starts ${access.from} · until ${access.until}',
    _ => 'Free chapters only',
  };
}

/// Months are counted in Ulaanbaatar time, the same calendar the server uses.
DateTime _thisMonth() {
  final now = DateTime.now().toUtc().add(const Duration(hours: 8));
  return DateTime(now.year, now.month);
}

String _monthKey(DateTime month) =>
    '${month.year.toString().padLeft(4, '0')}-'
    '${month.month.toString().padLeft(2, '0')}';

String _day(DateTime day) => day.toIso8601String().split('T').first;

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

class AdminUsersPage extends StatefulWidget {
  const AdminUsersPage({super.key, required this.api, required this.accountId});

  final AdminApi api;
  final String accountId;

  @override
  State<AdminUsersPage> createState() => _AdminUsersPageState();
}

class _AdminUsersPageState extends State<AdminUsersPage> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<AdminUser> _users = const [];
  int _total = 0;
  bool _loading = true;
  bool _pendingAdult = false;
  String? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    _debounce?.cancel();
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.api.users(
        widget.accountId,
        query: _search.text,
        offset: more ? _users.length : 0,
        pendingAdult: _pendingAdult,
      );
      if (!mounted || request != _request) return;
      setState(() {
        _users = more ? [..._users, ...page.users] : page.users;
        _total = page.total;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = _message(error);
        _loading = false;
      });
    }
  }

  void _searchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _load());
  }

  Future<void> _open(AdminUser user) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdminUserPage(
          api: widget.api,
          accountId: widget.accountId,
          userId: user.id,
        ),
      ),
    );
    if (mounted) unawaited(_load());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Manage Users'),
      actions: [
        IconButton(
          tooltip: 'Refresh users',
          onPressed: _loading ? null : () => _load(),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              TextField(
                controller: _search,
                onChanged: _searchChanged,
                onSubmitted: (_) => _load(),
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  labelText: 'Search by name or email',
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: FilterChip(
                  key: const ValueKey('admin-pending-adult'),
                  label: const Text('18+ requests'),
                  selected: _pendingAdult,
                  onSelected: (selected) {
                    setState(() {
                      _pendingAdult = selected;
                      _users = const [];
                      _total = 0;
                    });
                    _load();
                  },
                ),
              ),
              if (!_pendingAdult)
                Text(
                  'Without access, readers get the first 3 chapters of each '
                  'manhwa. Access covers whole months in Ulaanbaatar time.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              if (_loading) const LinearProgressIndicator(),
              if (_error case final error?) ListTile(title: Text(error)),
              if (!_loading && _error == null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _pendingAdult
                        ? (_total == 1
                              ? '1 pending request'
                              : '$_total pending requests')
                        : (_total == 1 ? '1 user' : '$_total users'),
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
              if (!_loading && _error == null && _users.isEmpty)
                ListTile(
                  title: Text(
                    _pendingAdult
                        ? 'No pending 18+ requests'
                        : 'No users found',
                  ),
                ),
              for (final user in _users)
                ListTile(
                  leading: Icon(
                    user.role == 'ADMIN'
                        ? Icons.admin_panel_settings_outlined
                        : user.access.status == 'active'
                        ? Icons.verified_outlined
                        : Icons.person_outline,
                  ),
                  title: Text(user.name),
                  subtitle: Text(
                    '${user.email}\n${_accessLabel(user)}'
                    '${user.adultRequest?.status == 'pending' ? ' · 18+ request pending' : ''}'
                    '${user.adult && user.role != 'ADMIN' ? ' · 18+ approved' : ''}',
                  ),
                  isThreeLine: true,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(user),
                ),
              if (!_loading && _users.length < _total)
                Align(
                  child: OutlinedButton(
                    onPressed: () => _load(more: true),
                    child: const Text('Load more'),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class AdminUserPage extends StatefulWidget {
  const AdminUserPage({
    super.key,
    required this.api,
    required this.accountId,
    required this.userId,
  });

  final AdminApi api;
  final String accountId;
  final String userId;

  @override
  State<AdminUserPage> createState() => _AdminUserPageState();
}

class _AdminUserPageState extends State<AdminUserPage> {
  late Future<AdminUserDetail> _detail = _fetch();
  bool _busy = false;

  Future<AdminUserDetail> _fetch() =>
      widget.api.user(widget.userId, widget.accountId);

  void _reload() {
    final detail = _fetch();
    setState(() {
      _detail = detail;
    });
  }

  Future<void> _grant(AdminUserDetail detail) async {
    final updated = await showDialog<AdminUserDetail>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AccessPeriodDialog(
        title: 'Grant reading access',
        detail: detail,
        onSave: (startMonth, months) => widget.api.grantAccess(
          userId: widget.userId,
          startMonth: startMonth,
          months: months,
          accountId: widget.accountId,
        ),
      ),
    );
    if (mounted && updated != null) {
      setState(() {
        _detail = Future.value(updated);
      });
    }
  }

  Future<void> _setAdult(
    AdminUser user,
    bool adult, {
    String? requestId,
  }) async {
    if (adult) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Approve ${user.name} as an adult?'),
          content: const Text(
            'They will be able to find and read 18+ manhwa. '
            'Only approve readers you know are 18 or older.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const ValueKey('admin-user-adult-confirm'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Approve'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    setState(() => _busy = true);
    try {
      final updated = await widget.api.setAdult(
        userId: widget.userId,
        adult: adult,
        accountId: widget.accountId,
        requestId: requestId,
      );
      if (mounted) setState(() => _detail = Future.value(updated));
    } catch (error) {
      if (mounted) {
        if (error is ApiFailure && error.isConflict) _reload();
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_message(error))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke(AdminPass period) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove access period?'),
        content: Text('${period.from} – ${period.until}'),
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
    setState(() => _busy = true);
    try {
      await widget.api.revokeAccess(
        userId: widget.userId,
        passId: period.id,
        accountId: widget.accountId,
      );
      if (mounted) _reload();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_message(error))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Reading access'),
      actions: [
        IconButton(
          tooltip: 'Refresh user',
          onPressed: _busy ? null : _reload,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<AdminUserDetail>(
        future: _detail,
        builder: (context, snapshot) {
          final detail = snapshot.data;
          final user = detail?.user;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (_busy || snapshot.connectionState == ConnectionState.waiting)
                const LinearProgressIndicator(),
              if (snapshot.hasError)
                ListTile(title: Text(_message(snapshot.error!))),
              if (detail != null && user != null) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(user.name),
                  subtitle: Text(
                    '${user.email}\n'
                    'Joined ${user.createdAt.split('T').first}',
                  ),
                  isThreeLine: true,
                ),
                Text(
                  _accessLabel(user),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                if (user.role != 'ADMIN')
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      onPressed: _busy ? null : () => _grant(detail),
                      icon: const Icon(Icons.add),
                      label: const Text('Grant access'),
                    ),
                  ),
                const SizedBox(height: 8),
                if (user.adultRequest case final request?
                    when request.status == 'pending') ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.eighteen_up_rating_outlined),
                    title: const Text('18+ verification requested'),
                    subtitle: Text(
                      'Requested ${request.requestedAt.split('T').first}',
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        key: const ValueKey('admin-approve-adult-request'),
                        onPressed: _busy
                            ? null
                            : () =>
                                  _setAdult(user, true, requestId: request.id),
                        child: const Text('Approve'),
                      ),
                      OutlinedButton(
                        key: const ValueKey('admin-decline-adult-request'),
                        onPressed: _busy
                            ? null
                            : () =>
                                  _setAdult(user, false, requestId: request.id),
                        child: const Text('Decline'),
                      ),
                    ],
                  ),
                ] else
                  SwitchListTile(
                    key: const ValueKey('admin-user-adult'),
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.eighteen_up_rating_outlined),
                    title: const Text('Adult (18+)'),
                    subtitle: Text(
                      user.role == 'ADMIN'
                          ? 'Administrators always see 18+ manhwa.'
                          : user.adult
                          ? 'Can find and read 18+ manhwa.'
                          : user.adultRequest?.status == 'declined'
                          ? 'The 18+ verification request was declined.'
                          : 'Treated as a child: 18+ manhwa stays hidden.',
                    ),
                    value: user.adult,
                    onChanged: user.role == 'ADMIN' || _busy
                        ? null
                        : (value) => _setAdult(user, value),
                  ),
                const Divider(height: 32),
                Text(
                  'Access periods',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                if (detail.passes.isEmpty)
                  const ListTile(title: Text('No access periods yet')),
                for (final period in detail.passes)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${period.from} – ${period.until}'),
                    subtitle: Text(
                      '${period.months == 1 ? '1 month' : '${period.months} months'}'
                      ' · ${period.status}',
                    ),
                    trailing: IconButton(
                      tooltip: 'Remove access period',
                      onPressed: _busy ? null : () => _revoke(period),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    ),
  );
}

/// Picks a starting month (and, unless [months] is fixed, how many months)
/// and pops with whatever [onSave] returns.
class AccessPeriodDialog extends StatefulWidget {
  const AccessPeriodDialog({
    super.key,
    required this.title,
    required this.detail,
    required this.onSave,
    this.months,
    this.saveLabel = 'Grant',
  });

  final String title;
  final AdminUserDetail detail;
  final Future<Object?> Function(String startMonth, int months) onSave;
  final int? months;
  final String saveLabel;

  @override
  State<AccessPeriodDialog> createState() => _AccessPeriodDialogState();
}

class _AccessPeriodDialogState extends State<AccessPeriodDialog> {
  static const _maxMonths = 120;
  late final DateTime _first = _thisMonth();
  late DateTime _start = _suggestedStart();
  late int _months = widget.months ?? 1;
  bool _saving = false;
  String? _error;

  /// Continue right after the access the user already has, if any.
  DateTime _suggestedStart() {
    var start = _first;
    for (final period in widget.detail.passes) {
      final until = DateTime.tryParse(period.until);
      if (until == null) continue;
      final next = DateTime(until.year, until.month + 1);
      if (next.isAfter(start)) start = next;
    }
    return start;
  }

  List<DateTime> get _choices {
    final last = DateTime(_start.year, _start.month + 24);
    return [
      for (
        var month = _first;
        !month.isAfter(last);
        month = DateTime(month.year, month.month + 1)
      )
        month,
    ];
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await widget.onSave(_monthKey(_start), _months);
      if (mounted) Navigator.pop(context, result);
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
  Widget build(BuildContext context) {
    final lastDay = DateTime(_start.year, _start.month + _months, 0);
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        scrollable: true,
        title: Text(widget.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.detail.user.email),
            const SizedBox(height: 12),
            DropdownButtonFormField<DateTime>(
              initialValue: _start,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Starting month'),
              onChanged: _saving
                  ? null
                  : (month) => setState(() => _start = month!),
              items: [
                for (final month in _choices)
                  DropdownMenuItem(
                    value: month,
                    child: Text(
                      '${_monthNames[month.month - 1]} ${month.year}',
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (widget.months case final months?)
              Text(months == 1 ? '1 month' : '$months months')
            else
              Row(
                children: [
                  const Expanded(child: Text('Number of months')),
                  IconButton(
                    tooltip: 'Fewer months',
                    onPressed: _saving || _months <= 1
                        ? null
                        : () => setState(() => _months--),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text(
                    '$_months',
                    key: const ValueKey('grant-months'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  IconButton(
                    tooltip: 'More months',
                    onPressed: _saving || _months >= _maxMonths
                        ? null
                        : () => setState(() => _months++),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            Text('Access from ${_day(_start)} to ${_day(lastDay)}'),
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
            onPressed: _saving ? null : _save,
            child: Text(widget.saveLabel),
          ),
        ],
      ),
    );
  }
}
