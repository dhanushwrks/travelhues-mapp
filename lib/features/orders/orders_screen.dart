import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import '../creator_studio/service_forms.dart';
import '../creator_studio/studio_api.dart';
import 'order_labels.dart';
import 'order_live.dart';
import 'orders_repository.dart';

/// `/orders`: a traveler's DMs, calls and plan requests.
class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(orderLiveProvider);
    final orders = ref.watch(myOrdersProvider);
    return HuePage(
      back: true,
      title: 'Calls and DMs',
      sub: 'What you booked with creators',
      onRefresh: () async => ref.invalidate(myOrdersProvider),
      children: [
        orders.when(
          loading: () => const HueLoading(height: 240),
          error: (e, _) => HueError(
            error: e,
            onRetry: () => ref.invalidate(myOrdersProvider),
          ),
          data: (all) {
            // Unpaid checkouts that ran out are noise, not history.
            final list = all
                .where(
                  (o) =>
                      o.s('kind') != 'content' &&
                      !const {'expired', 'cancelled'}.contains(o.s('status')),
                )
                .toList();
            if (list.isEmpty) {
              return HueCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Ask someone who has been there',
                      style: Hue.body(15, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Send a Priority DM, book a call or get a plan made for you.',
                      style: Hue.body(13, color: Hue.muted),
                    ),
                    const SizedBox(height: 12),
                    HueButton(
                      'Find a creator',
                      onPressed: () => context.push('/orders/ask'),
                    ),
                  ],
                ),
              );
            }
            return Column(
              children: [
                HueButton(
                  'Ask a creator',
                  icon: Icons.forum_outlined,
                  onPressed: () => context.push('/orders/ask'),
                ),
                const SizedBox(height: 16),
                OrderSections(orders: list),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Orders in one card: what needs them first, the closest deadline on top,
/// then the rest with the newest first.
class OrderSections extends StatelessWidget {
  const OrderSections({super.key, required this.orders});
  final List<Json> orders;

  @override
  Widget build(BuildContext context) {
    final (now, rest) = splitOrders(orders);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (now.isNotEmpty) ...[
          const HueSectionHeader('Needs you'),
          const SizedBox(height: 8),
          OrderCard(orders: now),
        ],
        if (rest.isNotEmpty) ...[
          if (now.isNotEmpty) ...[
            const SizedBox(height: 22),
            const HueSectionHeader('Everything else'),
            const SizedBox(height: 8),
          ],
          OrderCard(orders: rest),
        ],
      ],
    );
  }
}

/// What needs them, and the rest.
(List<Json> now, List<Json> rest) splitOrders(List<Json> orders) {
  String newest(Json o) => [
    o.m('last').s('at'),
    o.s('deliveredAt'),
    o.s('paidAt'),
    o.s('createdAt'),
  ].reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
  // Without a deadline, like an unread thank you: after the ones that have one.
  String due(Json o) => isOpenOrder(o) && o.s('dueAt').isNotEmpty
      ? o.s('dueAt')
      : '9${newest(o)}';
  return (
    orders.where(needsMe).toList()..sort((a, b) => due(a).compareTo(due(b))),
    orders.where((o) => !needsMe(o)).toList()
      ..sort((a, b) => newest(b).compareTo(newest(a))),
  );
}

class OrderCard extends StatelessWidget {
  const OrderCard({super.key, required this.orders});
  final List<Json> orders;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Column(
      children: [
        for (final (i, o) in orders.indexed) ...[
          if (i > 0)
            Divider(height: 1, indent: 76, endIndent: 16, color: Hue.hair),
          OrderTile(key: ValueKey(o.s('id')), order: o),
        ],
      ],
    ),
  );
}

/// One order in a list, for either side of it: who, the last words, and what
/// it waits for.
class OrderTile extends StatelessWidget {
  const OrderTile({super.key, required this.order});
  final Json order;

  static IconData _icon(String kind) => switch (kind) {
    'call' => Icons.videocam_rounded,
    'custom_plan' => Icons.route_rounded,
    'plan_review' => Icons.fact_check_rounded,
    _ => Icons.bolt_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final creator = order.s('role') == 'creator';
    final other = order.m(creator ? 'buyer' : 'creator');
    final name = other.s('displayName').isEmpty
        ? (creator ? 'Traveller' : 'Creator')
        : other.s('displayName');
    final now = DateTime.now();
    final unread = order.i('unread');
    final last = order.m('last');
    final at =
        orderTime(last, 'at') ??
        orderTime(order, 'paidAt') ??
        orderTime(order, 'createdAt');
    final words = last.isEmpty
        ? orderPreview(order)
        : [
            if (last.b('mine')) 'You: ',
            last.s('body').isNotEmpty
                ? last.s('body')
                : last.b('file')
                ? 'Sent a file'
                : '',
          ].join();
    final (line, colour) = _line(creator, now);
    return InkWell(
      onTap: () => context.push('/orders/${order.s('id')}'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                HueAvatar(name: name, image: other.s('avatarUrl'), size: 48),
                Positioned(
                  right: -3,
                  bottom: -3,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: Hue.panel,
                      shape: BoxShape.circle,
                      border: Border.all(color: Hue.white, width: 2),
                    ),
                    child: Icon(
                      _icon(order.s('kind')),
                      size: 12,
                      color: Colors.white,
                      semanticLabel: serviceName(order.s('kind')),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Hue.body(15, weight: FontWeight.w700),
                        ),
                      ),
                      if (at != null)
                        Text(
                          shortMoment(at, now),
                          style: Hue.body(
                            12,
                            weight: unread > 0
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: unread > 0 ? Hue.link : Hue.muted,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          words,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Hue.body(
                            13,
                            weight: unread > 0
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: unread > 0 ? Hue.ink : Hue.muted,
                          ),
                        ),
                      ),
                      if (unread > 0) ...[
                        const SizedBox(width: 8),
                        _Count(unread),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    line,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.body(
                      12,
                      weight: FontWeight.w600,
                      color: colour,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// "Answer in 4 h · ₹424", or how it stands.
  (String, Color) _line(bool creator, DateTime now) {
    final kind = order.s('kind');
    final due = orderTime(order, 'dueAt');
    final money = formatInr(order.d(creator ? 'youGetInr' : 'amountInr'));
    final waiting = isWaitingOrder(order);
    if (isOpenOrder(order) && kind == 'call' && !waiting) {
      final link = order.m('call').s('meetingUrl').isNotEmpty;
      return (
        'Booked · ${link
            ? 'link is there'
            : creator
            ? 'add a link'
            : momentLabel(order.m('call').s('startsAt'))}',
        creator && !link ? Hue.orange : Hue.green,
      );
    }
    if (creator && isOpenOrder(order) && due != null) {
      final left = leftLabel(due, now);
      final what = waiting
          ? 'Accept'
          : kind == 'dm'
          ? 'Answer'
          : 'Deliver';
      return (
        left.isEmpty ? '$what now' : '$what in $left · $money',
        isSoon(due, now) ? Hue.link : Hue.orange,
      );
    }
    return (
      '${statusLabel(order)} · $money',
      isOpenOrder(order) ? Hue.orange : Hue.muted,
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.count);
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$count new',
    excludeSemantics: true,
    child: Container(
      constraints: const BoxConstraints(minWidth: 20),
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Hue.brand,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        count > 9 ? '9+' : '$count',
        textScaler: TextScaler.noScaling,
        style: Hue.body(
          11,
          weight: FontWeight.w700,
          color: Colors.white,
          height: 1,
        ),
      ),
    ),
  );
}
