/// What fits words like "quiet beaches", as `GET /planner/guide/search` gives
/// it: pages and trips, the best first.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../india/india_models.dart';
import '../india/india_parts.dart';
import '../places/place_page_models.dart';
import '../places/place_parts.dart';
import '../planner/planner_models.dart';
import '../planner/planner_repository.dart';

/// A page of any kind. Exactly one is set.
class SmartPlace {
  const SmartPlace({this.state, this.sight, this.country, this.town});
  final IndiaState? state;
  final IndiaPlace? sight;
  final GuideCountry? country;
  final GuideTown? town;

  String get name =>
      state?.name ?? sight?.spot.name ?? country?.name ?? town?.name ?? '';
}

class SmartFinds {
  const SmartFinds({this.places = const [], this.trips = const []});
  final List<SmartPlace> places;
  final List<TripCard> trips;

  factory SmartFinds.fromJson(Map<String, dynamic> m) {
    final places = <SmartPlace>[];
    final trips = <TripCard>[];
    for (final row in (m['results'] as List? ?? const []).whereType<Map>()) {
      final item = row['item'];
      if (item is! Map) continue;
      final json = item.cast<String, dynamic>();
      switch (row['kind']) {
        case 'state':
          places.add(SmartPlace(state: IndiaState.fromJson(json)));
        case 'sight':
          places.add(SmartPlace(sight: IndiaPlace.fromJson(json)));
        case 'country':
          places.add(SmartPlace(country: GuideCountry.fromJson(json)));
        case 'place':
          places.add(SmartPlace(town: GuideTown.fromJson(json)));
        case 'trip':
          trips.add(TripCard.fromJson(json));
      }
    }
    return SmartFinds(places: places, trips: trips);
  }
}

/// Asked only once they stop typing. The names they see at once do not wait
/// for it, and when it fails they still have those.
final smartSearchProvider = FutureProvider.autoDispose
    .family<SmartFinds, String>((ref, q) async {
      if (q.length < 3) return const SmartFinds();
      var gone = false;
      ref.onDispose(() => gone = true);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (gone) return const SmartFinds();
      return ref.read(plannerRepositoryProvider).smartSearch(q);
    }, retry: (_, _) => null);

/// One page as a card.
class SmartPlaceCard extends StatelessWidget {
  const SmartPlaceCard(this.place, {super.key});
  final SmartPlace place;

  @override
  Widget build(BuildContext context) {
    if (place.sight case final p?) return IndiaPlaceCard(p, over: p.state);
    if (place.state case final s?) {
      return PhotoCard(
        photo: s.photo,
        icon: Icons.temple_hindu_rounded,
        name: s.name,
        over: 'India',
        text: s.culture,
        onTap: () => context.push('/state/${s.id}'),
      );
    }
    if (place.country case final c?) {
      return PhotoCard(
        name: c.name,
        text: c.tagline,
        art: c.cover,
        onTap: () => context.push('/country/${c.id}'),
      );
    }
    return TownCard(place.town!);
  }
}

class TownCard extends StatelessWidget {
  const TownCard(this.town, {super.key});
  final GuideTown town;

  @override
  Widget build(BuildContext context) => PhotoCard(
    ask: PlaceAsk(name: town.name, place: town.name, destination: town.country),
    icon: town.beach ? Icons.beach_access_rounded : Icons.location_city_rounded,
    name: town.name,
    over: town.country,
    text: town.tagline.isNotEmpty
        ? town.tagline
        : town.best.isEmpty
        ? ''
        : 'Best from ${town.best}',
    dot: town.beach ? Hue.leaf : Hue.brand,
    onTap: () => context.push('/place/${town.id}'),
  );
}
