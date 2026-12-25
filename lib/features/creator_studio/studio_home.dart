import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../notifications/notifications.dart';
import '../notifications/notifications_screen.dart' show NoticeBell;
import '../orders/orders_screen.dart';
import 'studio_api.dart';

/// Where a to-do in the studio home leads.
void openTodo(BuildContext context, Json todo) {
  final go = todo.s('go');
  final ref = todo.s('ref');
  if (go.startsWith('inbox:')) {
    context.push('/creator/inbox?tab=${go.substring(6)}');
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
    final first = (session?.displayName ?? '').split(' ').first;
    final todos = summary.asData?.value.l('todos') ?? const [];
    return HuePage(
      title: first.isEmpty ? 'Your studio' : 'Hi $first',
      sub: 'Trips, group trips, shop and earnings',
      onRefresh: () async {
        ref.invalidate(studioSummaryProvider);
        ref.invalidate(studioSetupProvider);
        ref.invalidate(inboxProvider);
      },
      actions: [
        const NoticeBell(),
        const SizedBox(width: 8),
        HueRoundButton(
          icon: Icons.inbox_rounded,
          label: 'Requests inbox',
          badge: todos.where((t) => t.s('go').startsWith('inbox:')).length,
          onTap: () => context.push('/creator/inbox'),
        ),
        const SizedBox(width: 8),
        HueRoundButton(
          icon: Icons.person_outline_rounded,
          label: 'Account',
          onTap: () => context.push('/creator-account'),
        ),
      ],
      children: [
        const _SetupCard(),
        summary.when(
          loading: () => const HueLoading(height: 260),
          error: (e, _) => HueError(
            error: e,
            onRetry: () => ref.invalidate(studioSummaryProvider),
          ),
          data: (s) {
            final e = s.m('earnings');
            final stats = s.m('stats');
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HueCard(
                  color: Hue.brick,
                  onTap: () => context.go('/creator/earn'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('EARNED SO FAR', style: Hue.label(color: Hue.peach)),
                      const SizedBox(height: 4),
                      Text(
                        formatInr(e.d('total')),
                        style: Hue.display(34, color: Colors.white),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Unlocks, calls, DMs, custom plans and group trips',
                        style: Hue.body(12, color: Colors.white70),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final x in [
                      (l: 'Views', v: stats.i('views')),
                      (l: 'Unlocks', v: stats.i('unlocks')),
                      (l: 'Trips', v: stats.i('trips')),
                    ]) ...[
                      Expanded(
                        child: HueCard(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Column(
                            children: [
                              Text(
                                formatInrCompact(x.v).replaceAll('₹', ''),
                                style: Hue.display(22),
                              ),
                              Text(x.l, style: Hue.body(12, color: Hue.muted)),
                            ],
                          ),
                        ),
                      ),
                      if (x.l != 'Trips') const SizedBox(width: 10),
                    ],
                  ],
                ),
              ],
            );
          },
        ),
        Row(
          children: [
            for (final a in [
              (
                icon: Icons.route_rounded,
                label: 'Build a trip',
                go: '/creator/build',
              ),
              (
                icon: Icons.groups_2_outlined,
                label: 'Group trip',
                go: '/creator/group',
              ),
              (
                icon: Icons.smart_display_outlined,
                label: 'Trip video',
                go: '/creator/videos',
              ),
              (
                icon: Icons.add_shopping_cart_rounded,
                label: 'Promo item',
                go: '/creator/shop?tab=Promo%20items&add=1',
              ),
            ]) ...[
              Expanded(
                child: HueCard(
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 6,
                  ),
                  radius: 18,
                  onTap: () => a.go.startsWith('/creator/shop')
                      ? context.go(a.go)
                      : context.push(a.go),
                  child: Column(
                    children: [
                      Icon(a.icon, color: Hue.link),
                      const SizedBox(height: 6),
                      Text(
                        a.label,
                        textAlign: TextAlign.center,
                        style: Hue.body(12, weight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
              if (a.label != 'Promo item') const SizedBox(width: 8),
            ],
          ],
        ),
        const HueSectionHeader('Needs you'),
        if (summary.hasValue && todos.isEmpty)
          HueCard(
            child: Text(
              'All caught up. New DMs, calls and requests show up here.',
              style: Hue.body(13, color: Hue.muted),
            ),
          ),
        for (final t in todos) _TodoRow(todo: t),
        const HueSectionHeader('Your page'),
        const _Manage(),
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
          Text(
            s.i('done') == 0 ? 'Set up your page' : 'Finish your page',
            style: Hue.display(21),
          ),
          const SizedBox(height: 4),
          Text(
            'Next: ${_names[open.first.s('key')] ?? ''}. ${s.i('done')} of ${s.i('total')} done.',
            style: Hue.body(13, color: Hue.muted),
          ),
          const SizedBox(height: 12),
          HueProgress(s.i('total') == 0 ? 0 : s.i('done') / s.i('total')),
          const SizedBox(height: 14),
          HueButton(
            s.i('done') == 0 ? 'Start' : 'Continue',
            onPressed: () => context.push('/creator/setup'),
          ),
        ],
      ),
    );
  }
}

/// Everything set up once stays one tap away.
class _Manage extends ConsumerWidget {
  const _Manage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(studioSetupProvider).asData?.value.s('status');
    final rows = [
      (
        icon: Icons.sell_outlined,
        label: 'Services and prices',
        note: switch (status) {
          'live' => 'Taking bookings',
          null => '',
          _ => 'Not taking bookings',
        },
        go: '/creator/services',
      ),
      (
        icon: Icons.schedule_rounded,
        label: 'Call hours',
        note: '',
        go: '/creator/hours',
      ),
      (
        icon: Icons.person_outline_rounded,
        label: 'Profile',
        note: '',
        go: '/account/edit',
      ),
    ];
    return HueCard(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Column(
        children: [
          for (final r in rows)
            ListTile(
              leading: Icon(r.icon, color: Hue.link),
              title: Text(
                r.label,
                style: Hue.body(14, weight: FontWeight.w600),
              ),
              subtitle: r.note.isEmpty
                  ? null
                  : Text(r.note, style: Hue.body(12, color: Hue.muted)),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: Hue.muted,
              ),
              onTap: () => context.push(r.go),
            ),
        ],
      ),
    );
  }
}

class _TodoRow extends StatelessWidget {
  const _TodoRow({required this.todo});
  final Json todo;

  @override
  Widget build(BuildContext context) {
    final mark = todo.s('mark');
    final (bg, fg) = switch (mark) {
      'DM' || 'CALL' => (Hue.blush, Hue.rust),
      'PLAN' => (Hue.mint, Hue.green),
      'DEAL' => (Hue.panel, Hue.peach),
      'GROUP' => (Hue.leaf, Colors.white),
      _ => (Hue.hair, Hue.ink),
    };
    return HueCard(
      padding: const EdgeInsets.all(12),
      onTap: () => openTodo(context, todo),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              mark,
              style: Hue.body(10, weight: FontWeight.w800, color: fg),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  todo.s('title'),
                  style: Hue.body(14, weight: FontWeight.w700),
                ),
                Text(
                  todo.s('sub'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.body(12, color: Hue.muted),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: Hue.muted),
        ],
      ),
    );
  }
}

// ───────────────────────────── Earn ─────────────────────────────

class StudioEarnScreen extends ConsumerWidget {
  const StudioEarnScreen({super.key});

  static Map<String, Color> get _colors => {
    'unlocks': Hue.green,
    'bookings': Color(0xFF3F7A64),
    'calls': Hue.orange,
    'dms': Hue.peach,
    'custom': Hue.clay,
    'products': Hue.ink2,
    'groups': Hue.ink,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final earnings = ref.watch(studioEarningsProvider);
    return HuePage(
      title: 'Earnings',
      sub: 'What you have made, by source',
      onRefresh: () async => ref.invalidate(studioEarningsProvider),
      children: [
        earnings.when(
          loading: () => const HueLoading(height: 300),
          error: (e, _) => HueError(
            error: e,
            onRetry: () => ref.invalidate(studioEarningsProvider),
          ),
          data: (e) {
            final rows = e.l('rows');
            final total = e.d('total');
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HueCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ALL TIME', style: Hue.label()),
                      Text(formatInr(total), style: Hue.display(32)),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: SizedBox(
                          height: 14,
                          child: total <= 0
                              ? ColoredBox(color: Hue.sand)
                              : Row(
                                  children: [
                                    for (final r in rows.where(
                                      (r) => r.d('amount') > 0,
                                    ))
                                      Expanded(
                                        flex: (r.d('amount') * 100 / total)
                                            .round()
                                            .clamp(1, 100),
                                        child: ColoredBox(
                                          color: _colors[r.s('key')] ?? Hue.ink,
                                        ),
                                      ),
                                  ],
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                HueCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < rows.length; i++)
                        Container(
                          decoration: BoxDecoration(
                            border: i == 0
                                ? null
                                : Border(
                                    top: BorderSide(color: Hue.hair),
                                  ),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: _colors[rows[i].s('key')] ?? Hue.ink,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      rows[i].s('label'),
                                      style: Hue.body(
                                        14,
                                        weight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      rows[i].s('sub'),
                                      style: Hue.body(12, color: Hue.muted),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                formatInr(rows[i].d('amount')),
                                style: Hue.body(14, weight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(e.s('note'), style: Hue.body(12, color: Hue.muted)),
              ],
            );
          },
        ),
        HueCard(
          color: Hue.mint,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('PARTNER PROGRAMMES', style: Hue.label(color: Hue.green)),
              const SizedBox(height: 6),
              Text(
                'Stays 5 to 6% · Activities 7 to 8% · eSIMs 12% · Gear 5 to 6%',
                style: Hue.body(13, color: Hue.green),
              ),
              const SizedBox(height: 4),
              Text(
                'Sample rates. Final rates come with each partner agreement.',
                style: Hue.body(11, color: Hue.green),
              ),
            ],
          ),
        ),
        HueButton(
          'Payout details',
          secondary: true,
          onPressed: () => context.push('/creator-account'),
        ),
      ],
    );
  }
}

// ───────────────────────────── Inbox ─────────────────────────────

class StudioInboxScreen extends ConsumerStatefulWidget {
  const StudioInboxScreen({super.key, this.tab = 'DMs'});
  final String tab;

  @override
  ConsumerState<StudioInboxScreen> createState() => _StudioInboxScreenState();
}

class _StudioInboxScreenState extends ConsumerState<StudioInboxScreen> {
  late String tab = const ['DMs', 'Calls', 'Requests'].contains(widget.tab)
      ? widget.tab
      : 'DMs';

  String get _kind => switch (tab) {
    'Calls' => 'call',
    'Requests' => 'custom_plan,plan_review',
    _ => 'dm',
  };

  @override
  Widget build(BuildContext context) {
    final orders = ref.watch(studioInboxProvider(_kind));
    return HuePage(
      back: true,
      title: 'Inbox',
      sub: 'Paid DMs, calls and custom plan requests',
      tab: tab,
      onRefresh: () async => ref.invalidate(studioInboxProvider),
      children: [
        HueSegment(
          options: const ['DMs', 'Calls', 'Requests'],
          value: tab,
          onChanged: (v) => setState(() => tab = v),
        ),
        orders.when(
          loading: () => const HueLoading(),
          error: (e, _) => HueError(
            error: e,
            onRetry: () => ref.invalidate(studioInboxProvider),
          ),
          data: (list) => list.isEmpty
              ? HueCard(
                  child: Text(switch (tab) {
                    'Calls' => 'When someone asks for a call, it shows up here. Accept it, then add your meeting link.',
                    'Requests' => 'When someone asks for an itinerary or a review, it shows up here for you to accept.',
                    _ => 'Paid questions show up here. Reply before the deadline to get paid.',
                  }, style: Hue.body(13, color: Hue.muted)),
                )
              : Column(
                  children: [
                    for (final o in list) ...[
                      OrderTile(order: o),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}
