import '../../shared/models/person.dart' show CountryItem;
import '../studio/studio_providers.dart' show TripPlace;

/// The open country a stored value names, whether it holds a two-letter code
/// ("ID") or a name ("Indonesia"). Null when it names none of them.
CountryItem? findCountry(String raw, List<CountryItem> countries) {
  final value = raw.trim();
  if (value.isEmpty) return null;
  for (final country in countries) {
    if (country.code.toUpperCase() == value.toUpperCase() ||
        country.name.toLowerCase() == value.toLowerCase()) {
      return country;
    }
  }
  return null;
}

/// The first trip setup question. Names the country when one is known, so a
/// trip started from a Bali story asks "Where in Indonesia?" with Bali picked.
String whereQuestion(String countryName) => countryName.trim().isEmpty
    ? 'Where are you going?'
    : 'Where in ${countryName.trim()}?';

/// Trip setup with a story's destination already picked.
String planTripFromStory(String storySlug) =>
    '/plans/new?story=${Uri.encodeQueryComponent(storySlug)}';

/// Trip setup that asks where in one country.
String planTripInCountry(String countryCode) =>
    '/plans/new?country=${Uri.encodeQueryComponent(countryCode.toUpperCase())}';

/// Sign-in that comes back to [path] afterwards.
String signInThen(String path) =>
    '/login/user?next=${Uri.encodeComponent(path)}';

/// Trip setup for one place, already picked under "Where in Indonesia?".
String planTripToPlace(TripPlace place) {
  final query = {
    'country': place.country.toUpperCase(),
    'place': place.name,
    'lat': place.lat.toStringAsFixed(5),
    'lng': place.lng.toStringAsFixed(5),
  };
  return Uri(path: '/plans/new', queryParameters: query).toString();
}
