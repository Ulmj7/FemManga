import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/tugrik.dart';
import '../../../core/widgets.dart';
import '../../auth/auth_navigation.dart';
import '../../auth/auth_routes.dart';
import '../data/premium_api.dart';
import 'plan_emblem.dart';

String planDuration(int months) =>
    months % 12 == 0 ? '${months ~/ 12} жил' : '$months сар';

String _durationOf(int months) =>
    months % 12 == 0 ? '${months ~/ 12} жилийн' : '$months сарын';

typedef _View = ({
  List<PremiumPlan> plans,
  List<PremiumOrder> orders,
  PremiumAccess? access,
});

class PremiumScreen extends ConsumerStatefulWidget {
  const PremiumScreen({super.key});

  @override
  ConsumerState<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends ConsumerState<PremiumScreen> {
  Future<_View>? _view;
  String? _loadedFor;
  bool _busy = false;

  Future<_View> _load(PremiumApi api, {required bool signedIn}) async {
    final plans = api.plans();
    final orders = signedIn
        ? api.orders()
        : Future.value(const <PremiumOrder>[]);
    final access = signedIn ? api.access() : Future<PremiumAccess?>.value(null);
    return (plans: await plans, orders: await orders, access: await access);
  }

  Future<void> _refresh() async {
    final api = ref.read(premiumApiProvider);
    if (api == null) return;
    final view = _load(api, signedIn: _loadedFor != null);
    setState(() {
      _view = view;
    });
    await view.catchError((Object _) => _emptyView);
  }

  static const _View _emptyView = (plans: [], orders: [], access: null);

  void _say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _buy(PremiumApi api, PremiumPlan plan) async {
    if (_loadedFor == null) {
      _say('Худалдаж авахын тулд эхлээд нэвтэрнэ үү.');
      unawaited(context.push(AuthRoutes.login));
      return;
    }
    final confirmed = await appSheet<bool>(context, _ConfirmPlan(plan: plan));
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await api.request(plan.id);
      if (!mounted) return;
      _say('Хүсэлт илгээгдлээ. Админ баталгаажуулахыг хүлээнэ үү.');
      unawaited(_refresh());
    } catch (error) {
      if (mounted) _say(ApiFailure.from(error).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel(PremiumApi api, PremiumOrder order) async {
    setState(() => _busy = true);
    try {
      await api.cancel(order.id);
      if (!mounted) return;
      _say('Хүсэлт цуцлагдлаа.');
      unawaited(_refresh());
    } catch (error) {
      if (mounted) _say(ApiFailure.from(error).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.watch(premiumApiProvider);
    final session = ref.watch(authSessionProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Premium эрх')),
      body: api == null
          ? const PageBody(
              children: [
                EmptyState(
                  'Premium багц алга',
                  'Энэ хувилбарт Premium эрх худалдаалагдахгүй.',
                  icon: Icons.workspace_premium_outlined,
                ),
              ],
            )
          : ListenableBuilder(
              listenable: session.changes,
              builder: (context, _) {
                final userId = session.user?.id;
                if (_view == null || userId != _loadedFor) {
                  _loadedFor = userId;
                  _view = _load(api, signedIn: userId != null);
                }
                return FutureBuilder<_View>(
                  future: _view,
                  builder: (context, snapshot) => RefreshIndicator(
                    onRefresh: _refresh,
                    child: _content(context, api, snapshot, session),
                  ),
                );
              },
            ),
    );
  }

  Widget _content(
    BuildContext context,
    PremiumApi api,
    AsyncSnapshot<_View> snapshot,
    AuthSession session,
  ) {
    final view = snapshot.data;
    final pending = view?.orders.where((o) => o.status == 'pending');
    final waiting = pending == null || pending.isEmpty ? null : pending.first;
    final latest = view?.orders.firstOrNull;
    final plans = view?.plans ?? const <PremiumPlan>[];
    final base = plans.isEmpty
        ? null
        : plans.reduce((a, b) => a.months <= b.months ? a : b);
    final best = plans.length < 2
        ? null
        : plans.reduce(
            (a, b) => a.price / a.months <= b.price / b.months ? a : b,
          );
    final isAdmin = session.isAdmin;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _Hero(),
                const SizedBox(height: 16),
                if (_busy ||
                    snapshot.connectionState == ConnectionState.waiting)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: LinearProgressIndicator(),
                  ),
                if (snapshot.hasError)
                  EmptyState(
                    'Багцуудыг ачаалж чадсангүй',
                    ApiFailure.from(snapshot.error!).message,
                    icon: Icons.cloud_off_outlined,
                    action: OutlinedButton(
                      onPressed: _refresh,
                      child: const Text('Дахин ачаалах'),
                    ),
                  ),
                if (view?.access case final access?)
                  if (_accessNote(access) case final note?) ...[
                    _Notice(
                      icon: Icons.verified_rounded,
                      color: AppColors.success,
                      title: note.$1,
                      body: note.$2,
                    ),
                    const SizedBox(height: 12),
                  ],
                if (waiting != null) ...[
                  _Notice(
                    icon: Icons.hourglass_top_rounded,
                    color: AppColors.warning,
                    title: 'Хүсэлт хүлээгдэж байна',
                    body:
                        '${waiting.planName} · ${planDuration(waiting.months)}'
                        ' · ${tugrik(waiting.price)}\n'
                        'Төлбөр баталгаажсаны дараа админ таны эрхийг '
                        'идэвхжүүлнэ.',
                    action: TextButton(
                      onPressed: _busy ? null : () => _cancel(api, waiting),
                      child: const Text('Хүсэлт цуцлах'),
                    ),
                  ),
                  const SizedBox(height: 12),
                ] else if (latest?.status == 'rejected') ...[
                  _Notice(
                    icon: Icons.info_outline_rounded,
                    color: AppColors.danger,
                    title: 'Сүүлийн хүсэлт татгалзагдсан',
                    body:
                        '${latest!.planName} багцын хүсэлтийг админ '
                        'татгалзсан. Та дахин сонгож болно.',
                  ),
                  const SizedBox(height: 12),
                ],
                if (plans.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 10),
                    child: Text(
                      'Багцууд',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                for (final plan in plans) ...[
                  _PlanCard(
                    plan: plan,
                    monthlyBase: base == null ? null : base.price / base.months,
                    best: plan.id == best?.id,
                    pending: waiting?.planId == plan.id,
                    onBuy: _busy || waiting != null || isAdmin
                        ? null
                        : () => _buy(api, plan),
                  ),
                  const SizedBox(height: 12),
                ],
                if (plans.isNotEmpty)
                  Text(
                    isAdmin
                        ? 'Админ бүх бүлгийг худалдан авалтгүйгээр уншина.'
                        : 'Эрх бүтэн сараар тоологдоно. Хүсэлтийг тань '
                              'баталгаажуулахдаа админ эхлэх сарыг сонгоно.',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: AppColors.muted),
                    textAlign: TextAlign.center,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  (String, String)? _accessNote(
    PremiumAccess access,
  ) => switch (access.status) {
    'active' => (
      'Таны Premium эрх идэвхтэй',
      '${access.until} хүртэл'
          '${access.daysLeft == null ? '' : ' · ${access.daysLeft} хоног үлдсэн'}',
    ),
    'scheduled' => (
      'Таны Premium эрх удахгүй эхэлнэ',
      'Эхлэх өдөр: ${access.from} · Дуусах өдөр: ${access.until}',
    ),
    _ => null,
  };
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.gold.withValues(alpha: .35)),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.raised, AppColors.surface, AppColors.background],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              PlanEmblem(planId: 'crescent', size: 34),
              PlanEmblem(planId: 'half-moon', size: 42),
              PlanEmblem(planId: 'full-moon', size: 52),
              PlanEmblem(planId: 'golden-sun', size: 68),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'Бүх бүлгийг хязгааргүй унш',
            style: text.headlineSmall?.copyWith(
              color: AppColors.text,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Манхва бүрийн эхний 3 бүлэг үнэгүй. Premium эрхээр бусад бүх '
            'бүлгийг нээгээрэй.',
            style: text.bodyMedium?.copyWith(color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
    this.action,
  });

  final IconData icon;
  final Color color;
  final String title, body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: color.withValues(alpha: .45)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(body),
              ?action,
            ],
          ),
        ),
      ],
    ),
  );
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.monthlyBase,
    required this.best,
    required this.pending,
    required this.onBuy,
  });

  final PremiumPlan plan;
  final double? monthlyBase;
  final bool best, pending;
  final VoidCallback? onBuy;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final base = monthlyBase;
    final saving = base == null || plan.months <= 1
        ? 0
        : (100 * (1 - plan.price / (base * plan.months))).round();
    return Container(
      key: ValueKey('premium-plan-${plan.id}'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: AppColors.surface,
        gradient: best
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.gold.withValues(alpha: .16),
                  AppColors.surface,
                ],
              )
            : null,
        border: Border.all(
          color: best ? AppColors.gold : AppColors.homeCardBorder,
          width: best ? 1.5 : 1,
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (best)
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.gold,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.auto_awesome,
                      size: 14,
                      color: AppColors.buttonText,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Хамгийн ашигтай',
                      style: text.labelMedium?.copyWith(
                        color: AppColors.buttonText,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Row(
            children: [
              PlanEmblem(planId: plan.id),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      plan.name,
                      style: text.titleMedium?.copyWith(
                        color: AppColors.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      plan.months == 1
                          ? planDuration(plan.months)
                          : '${planDuration(plan.months)} · сард '
                                '${tugrik((plan.price / plan.months).round())}',
                      style: text.bodySmall?.copyWith(color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    tugrik(plan.price),
                    style: text.titleLarge?.copyWith(
                      color: AppColors.gold,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (saving > 0)
                    Text(
                      '$saving% хэмнэлт',
                      style: text.labelMedium?.copyWith(
                        color: AppColors.success,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: onBuy,
            icon: Icon(
              pending
                  ? Icons.hourglass_top_rounded
                  : Icons.shopping_bag_outlined,
            ),
            label: Text(pending ? 'Хүлээгдэж байна' : 'Худалдаж авах'),
          ),
        ],
      ),
    );
  }
}

class _ConfirmPlan extends StatelessWidget {
  const _ConfirmPlan({required this.plan});

  final PremiumPlan plan;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: PlanEmblem(planId: plan.id, size: 72)),
        const SizedBox(height: 12),
        Text(
          plan.name,
          textAlign: TextAlign.center,
          style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        Text(
          '${_durationOf(plan.months)} Premium эрх · ${tugrik(plan.price)}',
          textAlign: TextAlign.center,
          style: text.titleSmall?.copyWith(color: AppColors.gold),
        ),
        const SizedBox(height: 12),
        const Text(
          'Хүсэлт илгээсний дараа төлбөрөө төлнө. Админ баталгаажуулмагц '
          'бүх бүлэг танд нээгдэнэ.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context, true),
          icon: const Icon(Icons.send_rounded),
          label: const Text('Хүсэлт илгээх'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Болих'),
        ),
      ],
    );
  }
}
