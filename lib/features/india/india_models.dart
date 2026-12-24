/// The states of India, as `GET /planner/guide/states` gives them, and all
/// their places, as `GET /planner/guide/india/places` does.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/where.dart';
import '../places/place_page_models.dart';
import '../planner/planner_models.dart' show PlacePhoto;
import '../planner/planner_repository.dart';
import '../../shared/hue/hue_kit.dart' show Hue;

String _s(Object? v) => v is String ? v : '';
double _d(Object? v) => v is num ? v.toDouble() : 0;

class IndiaState {
  const IndiaState({
    required this.id,
    required this.name,
    this.region = '',
    this.culture = '',
    this.next = '',
    this.lat = 0,
    this.lng = 0,
    this.places = 0,
    this.photo,
  });
  final String id;
  final String name;

  /// North, West, Central, South, East, Northeast or Islands.
  final String region;

  /// "Kathakali, houseboats and Onam".
  final String culture;

  /// A festival of this month or the next: "Pongal in January". Can be empty.
  final String next;
  final double lat;
  final double lng;
  final int places;
  final PlacePhoto? photo;

  Color get tint => Hue.dark ? _night : _day;

  Color get _night => switch (region) {
    'North' => const Color(0xFF3B2B22),
    'West' => const Color(0xFF3A331E),
    'Central' => const Color(0xFF322B3D),
    'South' => const Color(0xFF1D3B34),
    'East' => const Color(0xFF432A2D),
    'Northeast' => const Color(0xFF2C3823),
    _ => const Color(0xFF20343F),
  };

  Color get _day => switch (region) {
    'North' => const Color(0xFFFCEDE3),
    'West' => const Color(0xFFFFF0CC),
    'Central' => const Color(0xFFEFE7F6),
    'South' => const Color(0xFFD8EEE7),
    'East' => const Color(0xFFFBE4E3),
    'Northeast' => const Color(0xFFE3EFD3),
    _ => const Color(0xFFD6EAF5),
  };

  factory IndiaState.fromJson(Map<String, dynamic> m) => IndiaState(
    id: _s(m['id']),
    name: _s(m['name']),
    region: _s(m['region']),
    culture: _s(m['culture']),
    next: _s(m['next']),
    lat: _d(m['lat']),
    lng: _d(m['lng']),
    places: _d(m['places']).round(),
    photo: PlacePhoto.free(m['photo']),
  );
}

/// A place in any state, to find those nearby.
class IndiaPlace {
  const IndiaPlace(this.stateId, this.state, this.spot);
  final String stateId;
  final String state;
  final PlaceSpot spot;

  factory IndiaPlace.fromJson(Map<String, dynamic> m) =>
      IndiaPlace(_s(m['stateId']), _s(m['state']), PlaceSpot.fromJson(m));
}

final indiaStatesProvider = FutureProvider<List<IndiaState>>(
  (ref) => ref.watch(plannerRepositoryProvider).indiaStates(),
);

/// Asked for only once we know where they are.
final indiaPlacesProvider = FutureProvider<List<IndiaPlace>>(
  (ref) => ref.watch(plannerRepositoryProvider).indiaPlaces(),
);

typedef NearPlace = ({IndiaPlace place, double km});

/// Places in reach of where they are, the closest first. Worked out on the
/// phone.
final nearMeProvider = Provider<List<NearPlace>>((ref) {
  final where = ref.watch(whereProvider);
  if (where == null) return const [];
  final all = ref.watch(indiaPlacesProvider).asData?.value ?? const [];
  return [
    for (final p in all)
      if (p.spot.lat != null && p.spot.lng != null)
        (place: p, km: where.kmTo(p.spot.lat!, p.spot.lng!)),
  ].where((p) => p.km <= 500).toList()..sort((a, b) => a.km.compareTo(b.km));
});

/// "In town", or "About 140 km".
String kmWords(double km) => km < 15
    ? 'Close by'
    : 'About ${km < 100 ? (km / 5).round() * 5 : (km / 10).round() * 10} km';
