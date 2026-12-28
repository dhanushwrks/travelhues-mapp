import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../planner/planner_models.dart';
import 'reel_screen.dart' show TripPlace;
import 'reels_repository.dart';

typedef WaitingPlaces = ({
  String country,
  List<TripPlace> places,
  KeptPlace? kept,
});

/// Places somebody wants on a trip that does not exist yet. They go to plan
/// it, and the new trip opens with these places ready to add.
class PlacesWaiting {
  WaitingPlaces? _waiting;
  ({String trip, WaitingPlaces places})? _ready;

  void keep({
    required String country,
    required List<TripPlace> places,
    KeptPlace? kept,
  }) => _waiting = (country: country, places: places, kept: kept);

  /// A trip was made. One to another country was not for them.
  void made(PlanSummary trip) {
    final waiting = _waiting;
    _waiting = null;
    if (waiting == null) return;
    if (waiting.country.isNotEmpty && !trip.goesTo(waiting.country)) return;
    _ready = (trip: trip.id, places: waiting);
  }

  /// Once: after that they are only under Saved.
  WaitingPlaces? takeFor(String trip) {
    final ready = _ready;
    if (ready == null || ready.trip != trip) return null;
    _ready = null;
    return ready.places;
  }
}

final placesWaitingProvider = Provider<PlacesWaiting>((_) => PlacesWaiting());
