import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../planner/planner_repository.dart';
import 'share_intent.dart';

/// A confirmation shared from the mail app, waiting for its trip to open.
final sharedBookingProvider = NotifierProvider<SharedBooking, SharedIn?>(
  SharedBooking.new,
);

class SharedBooking extends Notifier<SharedIn?> {
  @override
  SharedIn? build() => null;
  void set(SharedIn? shared) => state = shared;
}

/// Asks which trip a shared confirmation belongs to.
class AddSharedScreen extends ConsumerWidget {
  const AddSharedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shared = ref.watch(sharedBookingProvider);
    final signedIn = ref.watch(sessionProvider).value != null;
    void cancel() {
      ref.read(sharedBookingProvider.notifier).set(null);
      context.go('/trips');
    }

    return HuePage(
      back: true,
      onBack: cancel,
      title: 'Which trip is it for?',
      sub:
          shared?.file?.fileName ??
          'We read the booking and put it on the right day.',
      children: [
        if (shared == null)
          Text(
            'There is nothing to add. Share the email or ticket again.',
            style: Hue.body(14, color: Hue.muted),
          )
        else if (!signedIn)
          HueButton(
            'Sign in to add it',
            onPressed: () => context.push(
              '/login/user?next=${Uri.encodeComponent('/trips/add')}',
            ),
          )
        else
          ref
              .watch(myPlansProvider)
              .when(
                loading: () => const HueLoading(height: 200),
                error: (e, _) => HueError(
                  error: e,
                  onRetry: () => ref.invalidate(myPlansProvider),
                ),
                data: (all) {
                  final trips = all
                      .where((p) => p.share.role != 'viewer')
                      .toList();
                  if (trips.isEmpty) {
                    return HueCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Make a trip first', style: Hue.display(20)),
                          const SizedBox(height: 4),
                          Text(
                            'It takes a minute. We keep your booking and add it as soon as the trip is there.',
                            style: Hue.body(13, color: Hue.muted, height: 1.4),
                          ),
                          const SizedBox(height: 14),
                          HueButton(
                            'Plan a trip',
                            onPressed: () => context.go('/trips/new'),
                          ),
                        ],
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (final p in trips) ...[
                        HueCard(
                          padding: const EdgeInsets.all(12),
                          onTap: () =>
                              context.go('/trips/plan/${p.id}?tab=bookings'),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: SizedBox(
                                  width: 56,
                                  height: 56,
                                  child: StockArt(p.cover),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.title,
                                      style: Hue.body(
                                        15,
                                        weight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      p.dateRange,
                                      style: Hue.body(13, color: Hue.muted),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right_rounded,
                                color: Hue.muted,
                              ),
                            ],
                          ),
                        ),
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
