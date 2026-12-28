import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';

/// For someone who is a creator too: opens the other side of the app. The
/// account, trips and messages are the same on both.
class SwitchSide extends ConsumerWidget {
  const SwitchSide({super.key, required this.to});
  final SessionRole to;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final creator = to == SessionRole.tcc;
    return HueCard(
      color: Hue.panel,
      onTap: () {
        final router = GoRouter.of(context);
        // The side is open at once; keeping it for next time takes a moment.
        ref.read(sessionProvider.notifier).openSide(to).ignore();
        router.go(homeForRole(to));
      },
      child: Row(
        children: [
          Icon(
            creator ? Icons.storefront_outlined : Icons.luggage_outlined,
            color: Hue.peach,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  creator ? 'Switch to creator' : 'Switch to travelling',
                  style: Hue.body(
                    16,
                    weight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  creator
                      ? 'Your trips for sale, requests, shop and earnings.'
                      : 'Plan your own trips and keep your bookings.',
                  style: Hue.body(13, color: Colors.white70, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const Icon(Icons.swap_horiz_rounded, color: Hue.peach),
        ],
      ),
    );
  }
}
