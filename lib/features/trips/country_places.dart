import '../../shared/models/person.dart' show CountryItem;
import '../../shared/models/story.dart';
import '../studio/studio_providers.dart' show TripPlace;
import 'trip_destination.dart';

/// Well-known places inside the open countries, so each country has places to
/// tap even before creators post stories there. Add a row to list another.
const popularPlaces = <TripPlace>[
  TripPlace(name: 'Bali', country: 'ID', lat: -8.4095, lng: 115.1889),
  TripPlace(name: 'Jakarta', country: 'ID', lat: -6.2088, lng: 106.8456),
  TripPlace(name: 'Bangkok', country: 'TH', lat: 13.7563, lng: 100.5018),
  TripPlace(name: 'Phuket', country: 'TH', lat: 7.8804, lng: 98.3923),
  TripPlace(name: 'Singapore City', country: 'SG', lat: 1.3521, lng: 103.8198),
  TripPlace(name: 'Sentosa', country: 'SG', lat: 1.2494, lng: 103.8303),
];

/// A place to plan a trip to, with the open country it sits in and a cover
/// picture from a story there when one exists.
class CountryPlace {
  const CountryPlace({
    required this.place,
    required this.country,
    this.coverUrl = '',
  });

  final TripPlace place;
  final CountryItem country;
  final String coverUrl;
}

/// Places for the open [countries], grouped in the countries' order: the
/// well-known places first, then story destinations not already listed.
/// With [onlyCountry], just that country's places.
List<CountryPlace> placesInCountries(
  List<CountryItem> countries,
  List<Story> stories, {
  String onlyCountry = '',
  List<TripPlace> known = popularPlaces,
}) {
  final byCountry = <String, List<CountryPlace>>{};
  final seen = <String>{};
  final covers = <String, String>{};
  for (final story in stories) {
    final name = story.destination.name.trim().toLowerCase();
    if (name.isEmpty || story.coverUrl.isEmpty) continue;
    covers.putIfAbsent(name, () => story.coverUrl);
  }

  void add(TripPlace place) {
    final country = findCountry(place.country, countries);
    if (country == null) return;
    final code = country.code.toUpperCase();
    final name = place.name.trim();
    if (name.isEmpty) return;
    if (!seen.add('${name.toLowerCase()}|$code')) return;
    // A place named like its country ("Singapore") adds nothing to the list.
    if (name.toLowerCase() == country.name.toLowerCase() &&
        known.any(
          (p) => findCountry(p.country, countries)?.code.toUpperCase() == code,
        )) {
      return;
    }
    byCountry
        .putIfAbsent(code, () => [])
        .add(
          CountryPlace(
            place: TripPlace(
              name: name,
              country: code,
              lat: place.lat,
              lng: place.lng,
            ),
            country: country,
            coverUrl: covers[name.toLowerCase()] ?? '',
          ),
        );
  }

  known.forEach(add);
  for (final story in stories) {
    final d = story.destination;
    if (d.lat.abs() < 0.0001 && d.lng.abs() < 0.0001) continue;
    add(TripPlace(name: d.name, country: d.country, lat: d.lat, lng: d.lng));
  }

  final only = onlyCountry.trim().toUpperCase();
  return [
    for (final country in countries)
      if (only.isEmpty || country.code.toUpperCase() == only)
        ...?byCountry[country.code.toUpperCase()],
  ];
}

/// The well-known place with this name in [country].
TripPlace? findKnownPlace(
  String name,
  String country, {
  List<TripPlace> known = popularPlaces,
}) {
  final wanted = name.trim().toLowerCase();
  final code = country.trim().toUpperCase();
  for (final place in known) {
    if (place.name.toLowerCase() == wanted &&
        place.country.toUpperCase() == code) {
      return place;
    }
  }
  return null;
}
