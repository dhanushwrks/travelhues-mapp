/// The places of a trip in order. A place can come back later in the trip, be
/// in another country, or be a day trip with no night of its own.
library;

/// "Korea, Hong Kong and Macao".
String joinNames(List<String> names) => names.length < 2
    ? names.join()
    : '${names.take(names.length - 1).join(', ')} and ${names.last}';

/// "3 nights", "1 night" or "Day trip".
String nightsText(int n) => n == 0
    ? 'Day trip'
    : n == 1
    ? '1 night'
    : '$n nights';

class RouteStop {
  const RouteStop({
    this.id = '',
    required this.place,
    required this.nights,
    this.country = '',
    this.overnight = false,
    this.early = '',
  });

  /// Set once it is saved.
  final String id;
  final String place;
  final String country;

  /// 0 is a day trip.
  final int nights;

  /// They travel here through the night, which is one hotel night less.
  final bool overnight;

  /// What they do when they land before check-in: `before`, `bags` or nothing.
  final String early;

  factory RouteStop.fromJson(Map<String, dynamic> m) => RouteStop(
    place: '${m['place'] ?? ''}',
    nights: m['nights'] is num ? (m['nights'] as num).toInt() : 0,
    country: '${m['country'] ?? ''}',
    overnight: m['overnight'] == true,
  );

  RouteStop copyWith({int? nights, bool? overnight}) => RouteStop(
    id: id,
    place: place,
    country: country,
    nights: nights ?? this.nights,
    overnight: overnight ?? this.overnight,
    early: early,
  );

  Map<String, dynamic> toJson() => {
    if (id.isNotEmpty) 'id': id,
    'place': place,
    'nights': nights,
    if (country.isNotEmpty) 'country': country,
    'overnight': overnight,
    if (early.isNotEmpty) 'early': early,
  };

  @override
  bool operator ==(Object other) =>
      other is RouteStop &&
      other.id == id &&
      other.place == place &&
      other.nights == nights &&
      other.country == country &&
      other.overnight == overnight &&
      other.early == early;

  @override
  int get hashCode => Object.hash(id, place, nights, country, overnight, early);

  @override
  String toString() =>
      '$place $nights${overnight ? ', overnight' : ''}${country.isEmpty ? '' : ', $country'}';
}

/// Every night of a route, on the way ones included.
int nightsOf(List<RouteStop> route) =>
    route.fold(0, (sum, s) => sum + s.nights + (s.overnight ? 1 : 0));

/// Makes the journey to stop [k] a night journey, or a day one again. The night
/// comes from the place before, or from this one, so the trip stays as long.
/// A place with one night keeps it: the trip gets a day longer instead.
List<RouteStop> turnNight(List<RouteStop> route, int k) {
  final on = !route[k].overnight;
  var from = k - 1;
  while (from >= 0 && route[from].nights == 0) {
    from--;
  }
  final need = on ? 2 : 0;
  final gives = from >= 0 && route[from].nights >= need
      ? from
      : route[k].nights >= need
      ? k
      : -1;
  return [
    for (final (i, s) in route.indexed)
      s.copyWith(
        overnight: i == k ? on : null,
        nights: i == gives ? s.nights + (on ? -1 : 1) : null,
      ),
  ];
}

/// Where the trip is on a day. [to] is set on an evening they travel on.
typedef RouteDay = ({String place, String country, String to});

/// One for every night, and the day they leave.
List<RouteDay> routeDays(List<RouteStop> route) {
  final days = <RouteDay>[];
  RouteStop? here;
  for (final s in route) {
    if (s.overnight) {
      final from = here ?? s;
      days.add((place: from.place, country: from.country, to: s.place));
    }
    for (var n = 0; n < s.nights; n++) {
      days.add((place: s.place, country: s.country, to: ''));
    }
    here = s;
  }
  final last = route.where((s) => s.nights > 0).lastOrNull ?? here;
  if (last != null) {
    days.add((place: last.place, country: last.country, to: ''));
  }
  return days;
}
