import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../notifications/notifications_screen.dart' show NoticeBell;
import '../orders/order_labels.dart';
import '../orders/order_live.dart';
import '../orders/orders_repository.dart';
import '../orders/orders_screen.dart';
import 'studio_api.dart';

/// `/creator/inbox`: everyone who booked this creator, in one list.
class StudioInboxScreen extends ConsumerStatefulWidget {
  const StudioInboxScreen({super.key, this.tab = ''});
  final String tab;

  @override
  ConsumerState<StudioInboxScreen> createState() => _StudioInboxScreenState();
}

class _StudioInboxScreenState extends ConsumerState<StudioInboxScreen> {
  static const _tabs = ['All', 'DMs', 'Calls', 'Plans'];

  /// Links still say Requests for plans.
  static String _of(String tab) => tab == 'Requests'
      ? 'Plans'
      : _tabs.contains(tab)
      ? tab
      : 'All';

  late String tab = _of(widget.tab);

  @override
  void didUpdateWidget(StudioInboxScreen old) {
    super.didUpdateWidget(old);
    if (old.tab != widget.tab) tab = _of(widget.tab);
  }

  bool _fits(Json o) => switch (tab) {
    'DMs' => o.s('kind') == 'dm',
    'Calls' => o.s('kind') == 'call',
    'Plans' => const {'custom_plan', 'plan_review'}.contains(o.s('kind')),
    _ => true,
  };

  @override
  Widget build(BuildContext context) {
    ref.watch(orderLiveProvider);
    final orders = ref.watch(creatorOrdersProvider);
    final list = orders.value;
    final waiting = list?.where(needsMe).length;
    final shown = (list ?? const <Json>[]).where(_fits).toList();
    return HuePage(
      title: 'Inbox',
      sub: switch (waiting) {
        null => 'DMs, calls and plan requests',
        0 => 'Nobody is waiting for you',
        1 => '1 person is waiting for you',
        final n => '$n are waiting for you',
      },
      actions: const [NoticeBell()],
      tab: tab,
      onRefresh: () async => ref.invalidate(creatorOrdersProvider),
      children: [
        HueSegment(
          options: _tabs,
          value: tab,
          onChanged: (v) => setState(() => tab = v),
        ),
        if (list == null)
          orders.hasError
              ? HueError(
                  error: orders.error!,
                  onRetry: () => ref.invalidate(creatorOrdersProvider),
                )
              : const HueLoading(height: 240)
        else if (shown.isEmpty)
          HueEmpty(
            art: 'lagoon',
            title: switch (tab) {
              'Calls' => 'No calls yet',
              'Plans' => 'No plan requests yet',
              'DMs' => 'No Priority DMs yet',
              _ => 'Nobody has written yet',
            },
            sub: switch (tab) {
              'Calls' => 'When someone asks for a call, accept it here and add your meeting link.',
              'Plans' => 'When someone wants a trip made or checked, you accept it here.',
              'DMs' => 'Paid questions come in here. Answer before the time is up and you get paid.',
              _ => 'Paid questions, calls and plan requests all come in here.',
            },
            action: 'See what you offer',
            onAction: () => context.push('/creator/services'),
          )
        else
          OrderSections(orders: shown),
      ],
    );
  }
}
