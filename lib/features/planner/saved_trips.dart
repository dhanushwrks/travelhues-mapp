import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../reels/wishlist.dart' show HeartButton;
import 'planner_models.dart';
import 'planner_repository.dart';
import 'travel_booking.dart' show signInFirst;

/// Ready-made and creators' trips this person kept, newest first. Hearts on
/// trips read it.
final savedTripsProvider = AsyncNotifierProvider<SavedTrips, List<TripCard>>(
  SavedTrips.new,
  // Without a connection the hearts are simply empty.
  retry: (_, _) => null,
);

class SavedTrips extends AsyncNotifier<List<TripCard>> {
  final _busy = <String>{};

  @override
  Future<List<TripCard>> build() async {
    if (ref.watch(sessionProvider).value == null) return const [];
    return ref.watch(plannerRepositoryProvider).savedTrips();
  }

  /// Fills or empties the heart at once, and puts it back if that fails.
  Future<void> toggle(TripCard trip, {required bool save}) async {
    if (!_busy.add(trip.id)) return;
    final repo = ref.read(plannerRepositoryProvider);
    _show(trip, save);
    try {
      await (save ? repo.saveTrip(trip.id) : repo.unsaveTrip(trip.id));
      // What was there before is not known when the list never came.
      if (ref.mounted && !state.hasValue) ref.invalidateSelf();
    } catch (_) {
      if (ref.mounted) _show(trip, !save);
      rethrow;
    } finally {
      _busy.remove(trip.id);
    }
  }

  void _show(TripCard trip, bool saved) {
    final now = state.value;
    if (now == null) return;
    state = AsyncData([
      if (saved) trip,
      for (final t in now)
        if (t.id != trip.id) t,
    ]);
  }
}

/// Saves a trip for later, or takes it out again.
class SaveTripHeart extends ConsumerWidget {
  const SaveTripHeart(this.trip, {super.key, this.onPhoto = false});
  final TripCard trip;
  final bool onPhoto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved =
        ref.watch(savedTripsProvider).value?.any((t) => t.id == trip.id) ??
        false;
    return HeartButton(
      saved: saved,
      name: trip.title,
      onPhoto: onPhoto,
      onTap: () async {
        final router = GoRouter.maybeOf(context);
        // Taking it out may take this heart away too.
        final page = Navigator.of(context).context;
        final list = ref.read(savedTripsProvider.notifier);
        if (ref.read(sessionProvider).value == null) {
          signInFirst(context);
          return;
        }
        try {
          await list.toggle(trip, save: !saved);
          if (!page.mounted) return;
          hueToast(
            page,
            saved ? 'Removed from Saved' : 'Itinerary saved for later',
            action: saved
                ? 'Undo'
                : router == null
                ? null
                : 'See saved',
            onAction: () => saved
                ? list.toggle(trip, save: true).ignore()
                : router?.push('/account/saved'),
          );
        } catch (e) {
          if (page.mounted) hueToast(page, hueError(e));
        }
      },
    );
  }
}
