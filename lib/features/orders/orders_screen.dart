import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import '../creator_studio/service_forms.dart';
import '../creator_studio/studio_api.dart';
import 'order_labels.dart';
import 'orders_repository.dart';

/// `/orders`: a traveler's DMs, calls and plan requests.
class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
                for (final o in list) ...[
                  OrderTile(order: o),
                  const SizedBox(height: 10),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

/// One order in a list, for either side of it.
class OrderTile extends StatelessWidget {
  const OrderTile({super.key, required this.order});
  final Json order;

  @override
  Widget build(BuildContext context) {
    final mine = order.s('role') == 'creator';
    final other = order.m(mine ? 'buyer' : 'creator');
    final name = other.s('displayName').isEmpty
        ? (mine ? 'Traveller' : 'Creator')
        : other.s('displayName');
    final waiting = isWaitingOrder(order);
    final due =
        mine && isOpenOrder(order) && (waiting || order.s('kind') != 'call')
        ? momentLabel(order.s('dueAt'))
        : '';
    return HueCard(
      padding: const EdgeInsets.all(12),
      onTap: () => context.push('/orders/${order.s('id')}'),
      child: Row(
        children: [
          HueAvatar(name: name, image: other.s('avatarUrl'), size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: Hue.body(14, weight: FontWeight.w700)),
                Text(
                  [
                    if (!mine) serviceName(order.s('kind')),
                    orderPreview(order),
                  ].where((v) => v.isNotEmpty).join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.body(12, color: Hue.muted),
                ),
                if (due.isNotEmpty)
                  Text(
                    '${waiting
                        ? 'Accept'
                        : order.s('kind') == 'dm'
                        ? 'Answer'
                        : 'Deliver'} by $due',
                    style: Hue.body(
                      12,
                      weight: FontWeight.w600,
                      color: Hue.orange,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatInr(order.d(mine ? 'youGetInr' : 'amountInr')),
                style: Hue.body(13, weight: FontWeight.w700),
              ),
              HueBadge(
                statusLabel(order),
                bg: isOpenOrder(order) ? Hue.blush : Hue.hair,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
