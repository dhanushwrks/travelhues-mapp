import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';
import 'planner_repository.dart';

/// Behind the red button: what people open the app to do, one tap away from
/// every tab. With a trip, its bookings and questions come first.
Future<void> showStartSheet(BuildContext context) async {
  final go = await showHueSheet<String>(
    context,
    title: 'What do you want to do?',
    builder: (_, _) => const _Start(),
  );
  if (go != null && context.mounted) await context.push(go);
}

class _Start extends ConsumerWidget {
  const _Start();

  @override
  Widget build(BuildContext sheetContext, WidgetRef ref) {
    final signedIn = ref.watch(sessionProvider).value != null;
    final plans = signedIn
        ? ref.watch(myPlansProvider).asData?.value ?? const <PlanSummary>[]
        : const <PlanSummary>[];
    final trip = plans
        .where((p) => p.share.role != 'viewer' && !p.isPast())
        .firstOrNull;
    final options = [
      (
        icon: Icons.add_road_rounded,
        title: 'Plan a new trip',
        sub: 'A few quick answers, then days you can change',
        go: '/trips/new',
      ),
      if (trip != null) ...[
        (
          icon: Icons.confirmation_number_outlined,
          title: 'Add a booking',
          sub: 'Upload a ticket for ${trip.title}, or type it in',
          go: '/trips/plan/${trip.id}?tab=bookings&add=1',
        ),
        (
          icon: Icons.auto_awesome_rounded,
          title: 'Ask Niya',
          sub: 'Our AI knows ${trip.title} and can change the plan',
          go: '/trips/plan/${trip.id}?ask=',
        ),
      ],
      (
        icon: Icons.support_agent_rounded,
        title: 'Get help from a creator',
        sub: 'Talk to someone who has been there',
        go: '/help?tab=Creator',
      ),
    ];
    return Column(
      children: [
        for (final (i, o) in options.indexed) ...[
          if (i > 0) const SizedBox(height: 10),
          HueCard(
            padding: const EdgeInsets.all(14),
            onTap: () => Navigator.of(sheetContext).pop(o.go),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: i == 0 ? Hue.brand : Hue.brandSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    o.icon,
                    size: 22,
                    color: i == 0 ? Colors.white : Hue.link,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        o.title,
                        style: Hue.body(16, weight: FontWeight.w700),
                      ),
                      Text(
                        o.sub,
                        style: Hue.body(13, color: Hue.muted, height: 1.35),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: Hue.muted),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
