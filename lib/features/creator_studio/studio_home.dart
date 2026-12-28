import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../account/account_kit.dart';
import '../notifications/notifications.dart';
import '../notifications/notifications_screen.dart' show NoticeBell;
import '../orders/orders_repository.dart';
import '../orders/orders_screen.dart';
import 'studio_api.dart';

/// Where a to-do in the studio home leads.
void openTodo(BuildContext context, Json todo) {
  final go = todo.s('go');
  final ref = todo.s('ref');
  if (go.startsWith('inbox:')) {
    context.go('/creator/inbox?tab=${go.substring(6)}');
  } else if (go.startsWith('shop:')) {
    context.go('/creator/shop?tab=${go.substring(5)}');
  } else if (go == 'group') {
    context.push('/creator/groups/$ref');
  } else if (go == 'trip') {
    context.push('/creator/trips/$ref');
  }
}

class StudioHomeScreen extends ConsumerWidget {
  const StudioHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final summary = ref.watch(studioSummaryProvider);
    final setup = ref.watch(studioSetupProvider).asData?.value;
    final first = (session?.displayName ?? '').split(' ').first;
    // People come by name. What is left are the creator's own things.
    final todos = [
      for (final t in summary.asData?.value.l('todos') ?? const <Json>[])
        if (!t.s('go').startsWith('inbox:')) t,
    ];
    // Before the page is live nobody can book, so that comes first.
    final early = setup != null && setup.s('status') != 'live';
    return HuePage(
      title: first.isEmpty ? 'Your studio' : 'Hi $first',
      titleScrolls: true,
      gap: 22,
      onRefresh: () async {
        ref.invalidate(studioSummaryProvider);
        ref.invalidate(studioSetupProvider);
        ref.invalidate(creatorMoneyProvider);
        ref.invalidate(creatorOrdersProvider);
        ref.invalidate(inboxProvider);
      },
      actions: [
        const NoticeBell(),
        const SizedBox(width: 8),
        HueRoundButton(
          icon: Icons.person_outline_rounded,
          label: 'Account',
          onTap: () => context.push('/creator-account'),
        ),
      ],
      children: [
        if (early) const _SetupCard(),
        const _NeedsYou(),
        summary.when(
          loading: () => const HueLoading(height: 190),
          error: (e, _) => HueError(
            error: e,
            onRetry: () => ref.invalidate(studioSummaryProvider),
          ),
          data: (s) => _Money(summary: s),
        ),
        if (!early) const _SetupCard(),
        if (todos.isNotEmpty)
          HueGroup(
            title: 'Your trips',
            children: [
              for (final t in todos)
                HueRow(
                  icon: t.s('mark') == 'GROUP'
                      ? Icons.groups_2_outlined
                      : Icons.edit_note_rounded,
                  title: t.s('title'),
                  sub: t.s('sub'),
                  onTap: () => openTodo(context, t),
                ),
            ],
          ),
        HueGroup(
          title: 'Your page',
          children: [
            HueRow(
              icon: Icons.storefront_outlined,
              title: 'See your page',
              sub: 'The way travellers see it',
              onTap: () => context.push('/storefront/profile'),
            ),
            HueRow(
              icon: Icons.sell_outlined,
              title: 'Services and prices',
              sub: switch (setup?.s('status')) {
                'live' => 'Taking bookings',
                null => '',
                _ => 'Not taking bookings',
              },
              onTap: () => context.push('/creator/services'),
            ),
            HueRow(
              icon: Icons.schedule_rounded,
              title: 'Call hours',
              onTap: () => context.push('/creator/hours'),
            ),
          ],
        ),
      ],
    );
  }
}

/// The people who wait, the closest deadline first.
class _NeedsYou extends ConsumerWidget {
  const _NeedsYou();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(creatorOrdersProvider);
    final list = orders.value;
    if (list == null) {
      return orders.hasError
          ? HueError(
              error: orders.error!,
              onRetry: () => ref.invalidate(creatorOrdersProvider),
            )
          : const HueLoading(height: 90);
    }
    final (now, _) = splitOrders(list);
    if (now.isEmpty) {
      return HueCard(
        color: Hue.mint,
        onTap: () => context.go('/creator/inbox'),
        child: Row(
          children: [
            Icon(Icons.check_circle_outline_rounded, color: Hue.green),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'All caught up',
                    style: Hue.body(15, weight: FontWeight.w700),
                  ),
                  Text(
                    'New DMs, calls and requests show up here.',
                    style: Hue.body(13, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    const most = 3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HueSectionHeader(
          'Needs you',
          action: now.length > most ? 'All ${now.length}' : 'Inbox',
          onAction: () => context.go('/creator/inbox'),
        ),
        const SizedBox(height: 8),
        OrderCard(orders: now.take(most).toList()),
      ],
    );
  }
}

/// What they made, this week, and how the page does.
class _Money extends ConsumerWidget {
  const _Money({required this.summary});
  final Json summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = summary.m('stats');
    final week = ref.watch(creatorMoneyProvider).asData?.value.m('last7Days');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HueCard(
          color: Hue.brick,
          onTap: () => context.push('/creator/earn'),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Earned so far',
                      style: Hue.body(13, color: Colors.white),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        formatInr(summary.m('earnings').d('total')),
                        style: Hue.display(32, color: Colors.white),
                      ),
                    ),
                    if ((week?.i('orders') ?? 0) > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${formatInr(week!.d('earnedInr'))} from bookings in the last 7 days',
                        style: Hue.body(13, color: Colors.white),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right_rounded, color: Colors.white),
            ],
          ),
        ),
        const SizedBox(height: 10),
        HueStats([
          (formatInrCompact(stats.i('views')).replaceAll('₹', ''), 'Trip views'),
          ('${stats.i('unlocks')}', 'Trips taken'),
          ('${stats.i('trips')}', 'Your trips'),
        ]),
      ],
    );
  }
}

/// Progress through the guided setup, until the page is live or the creator
/// has finished it on purpose.
class _SetupCard extends ConsumerWidget {
  const _SetupCard();

  static const _names = {
    'page': 'Photo and bio',
    'services': 'Services and prices',
    'hours': 'Call hours',
    'promo': 'A group of products',
    'trip': 'Your first trip',
    'live': 'Go live',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(studioSetupProvider).asData?.value;
    if (s == null) return const SizedBox.shrink();
    final open = s.l('steps').where((x) => !x.b('done')).toList();
    if (open.isEmpty || s.s('seen') == 'done') return const SizedBox.shrink();
    return HueCard(
      onTap: () => context.push('/creator/setup'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  s.i('done') == 0 ? 'Set up your page' : 'Finish your page',
                  style: Hue.body(16, weight: FontWeight.w700),
                ),
              ),
              Text(
                '${s.i('done')} of ${s.i('total')}',
                style: Hue.body(13, color: Hue.muted),
              ),
              Icon(Icons.chevron_right_rounded, color: Hue.muted),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Next: ${_names[open.first.s('key')] ?? ''}',
            style: Hue.body(13, color: Hue.muted),
          ),
          const SizedBox(height: 12),
          HueProgress(s.i('total') == 0 ? 0 : s.i('done') / s.i('total')),
        ],
      ),
    );
  }
}
