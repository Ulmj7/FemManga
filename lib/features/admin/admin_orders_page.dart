import 'package:flutter/material.dart';

import '../../core/network/api_failure.dart';
import '../../core/tugrik.dart';
import 'admin_api.dart';
import 'admin_users_page.dart';

String _message(Object error) => error is ApiFailure
    ? error.message
    : 'Could not update the purchase requests.';

String _months(int months) => months == 1 ? '1 month' : '$months months';

/// Readers' plan purchases. Approving one books its months as reading access.
class AdminOrdersPage extends StatefulWidget {
  const AdminOrdersPage({
    super.key,
    required this.api,
    required this.accountId,
  });

  final AdminApi api;
  final String accountId;

  @override
  State<AdminOrdersPage> createState() => _AdminOrdersPageState();
}

class _AdminOrdersPageState extends State<AdminOrdersPage> {
  bool _all = false;
  bool _busy = false;
  late Future<({int pendingCount, List<AdminOrder> orders})> _orders = _fetch();

  Future<({int pendingCount, List<AdminOrder> orders})> _fetch() =>
      widget.api.orders(widget.accountId, all: _all);

  void _reload() {
    final orders = _fetch();
    setState(() {
      _orders = orders;
    });
  }

  void _say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _approve(AdminOrder order) async {
    setState(() => _busy = true);
    AdminUserDetail detail;
    try {
      detail = await widget.api.user(order.userId, widget.accountId);
    } catch (error) {
      if (mounted) {
        _say(_message(error));
        setState(() => _busy = false);
      }
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    final approved = await showDialog<Object?>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AccessPeriodDialog(
        title: 'Approve ${order.planName}',
        detail: detail,
        months: order.months,
        saveLabel: 'Approve',
        onSave: (startMonth, _) => widget.api.approveOrder(
          id: order.id,
          startMonth: startMonth,
          accountId: widget.accountId,
        ),
      ),
    );
    if (!mounted || approved == null) return;
    _say('Approved. ${order.userName} can read every chapter in that period.');
    _reload();
  }

  Future<void> _reject(AdminOrder order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reject this request?'),
        content: Text(
          '${order.userName} · ${order.planName} · ${tugrik(order.price)}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _busy = true);
    try {
      await widget.api.rejectOrder(order.id, widget.accountId);
      if (mounted) _reload();
    } catch (error) {
      if (mounted) _say(_message(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Purchase requests'),
      actions: [
        IconButton(
          tooltip: 'Refresh requests',
          onPressed: _busy ? null : _reload,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: FutureBuilder(
            future: _orders,
            builder: (context, snapshot) {
              final orders = snapshot.data?.orders;
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(
                          snapshot.data == null
                              ? 'Waiting'
                              : 'Waiting (${snapshot.data!.pendingCount})',
                        ),
                        icon: const Icon(Icons.hourglass_top_rounded),
                      ),
                      const ButtonSegment(
                        value: true,
                        label: Text('All'),
                        icon: Icon(Icons.history),
                      ),
                    ],
                    selected: {_all},
                    onSelectionChanged: _busy
                        ? null
                        : (selection) {
                            _all = selection.single;
                            _reload();
                          },
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Approve a request after the reader has paid. You choose '
                    'the starting month; the plan decides how many months.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (_busy ||
                      snapshot.connectionState == ConnectionState.waiting)
                    const LinearProgressIndicator(),
                  if (snapshot.hasError)
                    ListTile(title: Text(_message(snapshot.error!))),
                  if (orders != null && orders.isEmpty)
                    ListTile(
                      title: Text(
                        _all
                            ? 'No purchase requests yet'
                            : 'No requests are waiting',
                      ),
                    ),
                  for (final order in orders ?? const <AdminOrder>[])
                    Card(
                      margin: const EdgeInsets.only(top: 10),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${order.planName} · ${_months(order.months)}'
                              ' · ${tugrik(order.price)}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text('${order.userName} · ${order.userEmail}'),
                            Text(
                              [
                                'Requested '
                                    '${order.createdAt.split('T').first}',
                                if (order.status != 'pending') order.status,
                                if (order.accessFrom case final from?)
                                  'access $from – ${order.accessUntil}',
                              ].join(' · '),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (order.status == 'pending')
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  TextButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () => _reject(order),
                                    icon: const Icon(Icons.close),
                                    label: const Text('Reject'),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () => _approve(order),
                                    icon: const Icon(Icons.check),
                                    label: const Text('Approve'),
                                  ),
                                ],
                              ),
                          ],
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
