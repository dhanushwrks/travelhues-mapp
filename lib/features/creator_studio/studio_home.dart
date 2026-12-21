import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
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
      onRefresh: () async => ref.invalidate(studioSummaryProvider),
      actions: [
        HueRoundButton(
          icon: Icons.notifications_none_rounded,
          label: 'Inbox',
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
                  color: Hue.green,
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
                label: 'Host a group trip',
                go: '/creator/group',
              ),
              (
                icon: Icons.add_shopping_cart_rounded,
                label: 'Add a product',
                go: '/creator/shop?tab=Marketplace&add=1',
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
                      Icon(a.icon, color: Hue.green),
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
              if (a.label != 'Add a product') const SizedBox(width: 8),
            ],
          ],
        ),
        const HueSectionHeader('Needs you'),
        if (summary.hasValue && todos.isEmpty)
          HueCard(
            child: Text(
              'All caught up. New DMs, calls and offers show up here.',
              style: Hue.body(13, color: Hue.muted),
            ),
          ),
        for (final t in todos) _TodoRow(todo: t),
      ],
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
      'DEAL' => (Hue.ink, Hue.peach),
      'GROUP' => (Hue.green, Colors.white),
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
          const Icon(Icons.chevron_right_rounded, color: Hue.muted),
        ],
      ),
    );
  }
}

// ───────────────────────────── Earn ─────────────────────────────

class StudioEarnScreen extends ConsumerWidget {
  const StudioEarnScreen({super.key});

  static const _colors = {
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
                              ? const ColoredBox(color: Hue.sand)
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
                                : const Border(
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
    'Requests' => 'custom_plan',
    _ => 'dm',
  };

  @override
  Widget build(BuildContext context) {
    final orders = ref.watch(studioInboxProvider(_kind));
    return HuePage(
      back: true,
      title: 'Inbox',
      sub: 'Paid DMs, calls and custom plan requests',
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
                  child: Text(
                    'Nothing here yet.',
                    style: Hue.body(13, color: Hue.muted),
                  ),
                )
              : Column(
                  children: [
                    for (final o in list) ...[
                      HueCard(
                        padding: const EdgeInsets.all(12),
                        onTap: () => _thread(o),
                        child: Row(
                          children: [
                            HueAvatar(
                              name: o.m('buyer').s('displayName'),
                              image: o.m('buyer').s('avatarUrl'),
                              size: 44,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    o.m('buyer').s('displayName').isEmpty
                                        ? 'Traveller'
                                        : o.m('buyer').s('displayName'),
                                    style: Hue.body(
                                      14,
                                      weight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    _preview(o),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Hue.body(12, color: Hue.muted),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  formatInr(o.d('youGetInr')),
                                  style: Hue.body(13, weight: FontWeight.w700),
                                ),
                                HueBadge(
                                  o.s('status').replaceAll('_', ' '),
                                  bg: Hue.hair,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  String _preview(Json o) {
    final call = o.m('call');
    if (call.isNotEmpty) {
      final at = call.s('startsAt').replaceFirst('T', ' ');
      return 'Call ${at.length > 16 ? at.substring(0, 16) : at}';
    }
    final details = o.m('details');
    for (final v in details.values) {
      if (v is String && v.trim().isNotEmpty) return v;
    }
    return 'Open to reply';
  }

  Future<void> _thread(Json order) async {
    final reply = TextEditingController();
    await showHueSheet<void>(
      context,
      title: order.m('buyer').s('displayName').isEmpty
          ? 'Conversation'
          : order.m('buyer').s('displayName'),
      sub:
          '${order.s('kind').replaceAll('_', ' ')} · ${formatInr(order.d('amountInr'))}',
      builder: (sheetContext, setSheet) {
        final messages = ref.watch(orderMessagesProvider(order.s('id')));
        final me = order.m('creator').s('id');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            messages.when(
              loading: () => const HueLoading(height: 100),
              error: (e, _) => HueError(
                error: e,
                onRetry: () => ref.invalidate(orderMessagesProvider),
              ),
              data: (list) => Column(
                children: [
                  if (list.isEmpty)
                    Text(
                      'No messages yet.',
                      style: Hue.body(13, color: Hue.muted),
                    ),
                  for (final m in list)
                    Align(
                      alignment: m.s('senderId') == me
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        constraints: const BoxConstraints(maxWidth: 290),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: m.s('senderId') == me ? Hue.ink : Hue.white,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          m.s('body'),
                          style: Hue.body(
                            14,
                            color: m.s('senderId') == me
                                ? Colors.white
                                : Hue.ink,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: reply,
              minLines: 1,
              maxLines: 4,
              style: Hue.body(14),
              decoration: InputDecoration(
                hintText: 'Write a reply',
                filled: true,
                fillColor: Hue.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: Hue.line),
                ),
              ),
            ),
            const SizedBox(height: 10),
            HueButton(
              'Send',
              onPressed: () async {
                final text = reply.text.trim();
                if (text.isEmpty) return;
                try {
                  await ref.read(studioApiProvider).send(order.s('id'), text);
                  reply.clear();
                  ref.invalidate(orderMessagesProvider(order.s('id')));
                } catch (e) {
                  if (sheetContext.mounted) hueToast(sheetContext, hueError(e));
                }
              },
            ),
          ],
        );
      },
    );
    reply.dispose();
  }
}
