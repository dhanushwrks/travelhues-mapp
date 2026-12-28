import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import '../account/account_kit.dart';
import 'studio_api.dart';

/// `/creator/earn`: what came in, where from, and what is still on its way.
class StudioEarnScreen extends ConsumerWidget {
  const StudioEarnScreen({super.key});

  static const _icons = {
    'unlocks': Icons.route_rounded,
    'bookings': Icons.hotel_outlined,
    'calls': Icons.videocam_outlined,
    'dms': Icons.bolt_rounded,
    'custom': Icons.map_outlined,
    'products': Icons.shopping_bag_outlined,
    'groups': Icons.groups_2_outlined,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final earnings = ref.watch(studioEarningsProvider);
    final money = ref.watch(creatorMoneyProvider).asData?.value;
    return HuePage(
      back: true,
      onBack: () =>
          context.canPop() ? context.pop() : context.go('/storefront'),
      title: 'Earnings',
      onRefresh: () async {
        ref.invalidate(studioEarningsProvider);
        ref.invalidate(creatorMoneyProvider);
      },
      children: [
        earnings.when(
          loading: () => const HueLoading(height: 300),
          error: (e, _) => HueError(
            error: e,
            onRetry: () => ref.invalidate(studioEarningsProvider),
          ),
          data: (e) => _earned(context, e, money),
        ),
        HueGroup(
          children: [
            HueRow(
              icon: Icons.account_balance_outlined,
              title: 'Payout details',
              onTap: () => context.push('/creator-account'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _earned(BuildContext context, Json e, Json? money) {
    final total = e.d('total');
    final rows = [...e.l('rows')]
      ..sort((a, b) => b.d('amount').compareTo(a.d('amount')));
    final paid = rows.where((r) => r.d('amount') > 0).toList();
    final none = rows.where((r) => r.d('amount') <= 0).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('All time', style: Hue.body(13, color: Hue.muted)),
        Text(formatInr(total), style: Hue.display(38)),
        if (money != null) ...[
          const SizedBox(height: 16),
          HueStats([
            (formatInr(money.d('pendingInr')), 'On the way'),
            (formatInr(money.d('availableInr')), 'Ready'),
            (formatInr(money.d('paidOutInr')), 'Paid out'),
          ]),
          const SizedBox(height: 6),
          Text(
            'From DMs, calls and plans. It is ready when the traveller is happy, or 3 days after your answer.',
            style: Hue.body(12, color: Hue.muted, height: 1.4),
          ),
        ],
        if (paid.isNotEmpty) ...[
          const SizedBox(height: 24),
          HueGroup(
            title: 'Where it came from',
            children: [
              for (final r in paid)
                _Source(
                  icon: _icons[r.s('key')] ?? Icons.payments_outlined,
                  row: r,
                  // Against the biggest one, so small ones can be compared.
                  share: r.d('amount') / paid.first.d('amount'),
                ),
            ],
          ),
        ],
        if (none.isNotEmpty) ...[
          const SizedBox(height: 24),
          HueGroup(
            title: paid.isEmpty ? 'Ways to earn' : 'Nothing yet from',
            children: [
              for (final r in none)
                HueRow(
                  icon: _icons[r.s('key')] ?? Icons.payments_outlined,
                  title: r.s('label'),
                  onTap: switch (r.s('key')) {
                    'unlocks' => () => context.go('/creator/trips'),
                    'groups' => () => context.push('/creator/group'),
                    'products' => () => context.go(
                      '/creator/shop?tab=Promo%20items',
                    ),
                    'calls' ||
                    'dms' ||
                    'custom' => () => context.push('/creator/services'),
                    _ => null,
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(e.s('note'), style: Hue.body(12, color: Hue.muted, height: 1.4)),
        ],
      ],
    );
  }
}

class _Source extends StatelessWidget {
  const _Source({required this.icon, required this.row, required this.share});
  final IconData icon;
  final Json row;
  final double share;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: MergeSemantics(
      child: Row(
        children: [
          Icon(icon, size: 22, color: Hue.link),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        row.s('label'),
                        style: Hue.body(15, weight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatInr(row.d('amount')),
                      style: Hue.body(15, weight: FontWeight.w700),
                    ),
                  ],
                ),
                Text(row.s('sub'), style: Hue.body(13, color: Hue.muted)),
                const SizedBox(height: 8),
                HueProgress(share.clamp(0, 1).toDouble()),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
