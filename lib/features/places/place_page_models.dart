/// Pages about a place and about a country, as `GET /planner/guide/places/:id`
/// and `/planner/guide/countries/:id` give them.
library;

import '../planner/month_guide_models.dart';
import '../planner/planner_models.dart';

String _s(Object? v) => v is String ? v : '';
double? _n(Object? v) => v is num ? v.toDouble() : null;
int _i(Object? v) => v is num ? v.round() : 0;
Map<String, dynamic> _m(Object? v) => v is Map ? v.cast() : const {};
List<T> _list<T>(Object? v, T Function(Map<String, dynamic>) read) => [
  if (v is List)
    for (final row in v)
      if (row is Map) read(row.cast<String, dynamic>()),
];

const monthsOfYear = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// Whose flag stands beside a name.
String flagOf(String country) => switch (country) {
  'Thailand' => '🇹🇭',
  'Vietnam' => '🇻🇳',
  'Japan' => '🇯🇵',
  'Indonesia' || 'Bali' => '🇮🇩',
  'Malaysia' => '🇲🇾',
  'Andaman' || 'Kerala' => '🇮🇳',
  'Korea' => '🇰🇷',
  'Nepal' => '🇳🇵',
  'Bhutan' => '🇧🇹',
  'Philippines' => '🇵🇭',
  'Kazakhstan' => '🇰🇿',
  'China' => '🇨🇳',
  'Georgia' => '🇬🇪',
  'Armenia' => '🇦🇲',
  'Azerbaijan' => '🇦🇿',
  'Sri Lanka' => '🇱🇰',
  _ => '',
};

/// What a page is about.
enum GuideKind {
  place('places'),
  country('countries'),
  state('states');

  const GuideKind(this.path);

  /// As the API has it: `/planner/guide/<path>/:id`.
  final String path;
}

/// Something to see, to do, to eat at, or a part of town.
class PlaceSpot {
  const PlaceSpot({
    required this.name,
    this.text = '',
    this.area = '',
    this.goodFor = '',
    this.takes = '',
    this.ahead = false,
    this.lat,
    this.lng,
    this.links = const [],
    this.source = const GuideSource(),
    this.type = '',
    this.page = '',
    this.photo,
  });
  final String name;
  final String text;
  final String area;
  final String goodFor;

  /// "Half a day".
  final String takes;

  /// A source says to book it ahead.
  final bool ahead;
  final double? lat;
  final double? lng;
  final List<BookingLink> links;
  final GuideSource source;

  /// In a state: Heritage, Nature or Town.
  final String type;

  /// The id of its own page. Empty: it has none.
  final String page;
  final PlacePhoto? photo;

  factory PlaceSpot.fromJson(Map<String, dynamic> m) => PlaceSpot(
    name: _s(m['name']),
    text: _s(m['text']),
    area: _s(m['area']),
    goodFor: _s(m['goodFor']),
    takes: _s(m['takes']),
    ahead: m['ahead'] == true,
    lat: _n(m['lat']),
    lng: _n(m['lng']),
    links: BookingLink.list(m['partners']),
    source: GuideSource.fromJson(m['source']),
    type: _s(m['type']),
    page: _s(m['page']),
    photo: PlacePhoto.free(m['photo']),
  );
}

/// One month of a place: why then, and what is on.
class PlaceSeason {
  const PlaceSeason({
    required this.month,
    this.why = const [],
    this.festivals = const [],
  });

  /// 1 is January.
  final int month;
  final List<GuideLine> why;
  final List<GuideLine> festivals;

  factory PlaceSeason.fromJson(Map<String, dynamic> m) => PlaceSeason(
    month: _i(m['month']).clamp(1, 12),
    why: _list(m['why'], GuideLine.fromJson),
    festivals: _list(m['festivals'], GuideLine.fromJson),
  );
}

/// A place in short, on the page of its country.
class PlaceCard {
  const PlaceCard({
    required this.id,
    required this.name,
    required this.country,
    this.lat,
    this.lng,
    this.full = false,
    this.tagline = '',
    this.best = '',
  });
  final String id;
  final String name;
  final String country;
  final double? lat;
  final double? lng;

  /// We looked into it; the others only have a short page.
  final bool full;
  final String tagline;

  /// "November to February".
  final String best;

  factory PlaceCard.fromJson(Map<String, dynamic> m) => PlaceCard(
    id: _s(m['id']),
    name: _s(m['place']),
    country: _s(m['country']),
    lat: _n(m['lat']),
    lng: _n(m['lng']),
    full: m['full'] == true,
    tagline: _s(m['tagline']),
    best: _s(m['best']),
  );
}

/// The page of a place or of a country. What it does not have is empty.
class GuidePage {
  const GuidePage({
    required this.id,
    required this.name,
    required this.country,
    this.kind = GuideKind.place,
    this.countryId = '',
    this.cover = '',
    this.tagline = '',
    this.intro = '',
    this.lat,
    this.lng,
    this.daysFrom = 0,
    this.daysTo = 0,
    this.daysText = '',
    this.months = const [],
    this.best = '',
    this.bestText = '',
    this.bestSource = const GuideSource(),
    this.perDay = 0,
    this.places = const [],
    this.sights = const [],
    this.areas = const [],
    this.food = const [],
    this.eatAt = const [],
    this.activities = const [],
    this.around = const [],
    this.arriving = const [],
    this.ease = '',
    this.easeText = '',
    this.easeSource = const GuideSource(),
    this.know = const [],
    this.scams = const [],
    this.safety = const [],
    this.tips = const [],
    this.seasons = const [],
    this.trending = const [],
    this.sources = const [],
    this.checkedOn,
    this.capital = '',
    this.languages = '',
    this.culture = '',
    this.photo,
    this.history = const [],
    this.festivals = const [],
    this.arts = const [],
    this.permit,
    this.full = true,
    this.wide = '',
    this.wideParts = const {},
    this.within,
  });
  final String id;
  final String name;
  final String country;
  final GuideKind kind;

  /// Written in full. When not, some lines are about all of [wide], and
  /// [within] is the island with a page.
  final bool full;
  final String wide;

  /// Which: food, around, know, tips.
  final Set<String> wideParts;

  /// Where the lines of [part] hold: in the place, or in the whole country.
  String whereOf(String part) => wideParts.contains(part) ? wide : name;
  final ({String id, String name})? within;
  bool get isCountry => kind == GuideKind.country;
  bool get isState => kind == GuideKind.state;

  /// The page of its country. Empty: there is none.
  final String countryId;

  /// A StockArt key, for when there is no photo.
  final String cover;
  final String tagline;
  final String intro;
  final double? lat;
  final double? lng;

  /// How long people stay. 0: not known.
  final int daysFrom;
  final int daysTo;
  final String daysText;

  /// Twelve of best, good, fair or poor; or none.
  final List<String> months;

  /// "November to February".
  final String best;
  final String bestText;
  final GuideSource bestSource;

  /// Our rough guide for one person at the Budget level, in rupees.
  final double perDay;

  /// Of a country.
  final List<PlaceCard> places;
  final List<PlaceSpot> sights;
  final List<PlaceSpot> areas;
  final List<GuideLine> food;
  final List<PlaceSpot> eatAt;
  final List<PlaceSpot> activities;
  final List<GuideLine> around;
  final List<GuideLine> arriving;
  final String ease;
  final String easeText;
  final GuideSource easeSource;
  final List<GuideLine> know;
  final List<GuideLine> scams;
  final List<GuideLine> safety;
  final List<GuideLine> tips;
  final List<PlaceSeason> seasons;
  final List<GuidePoint> trending;
  final List<GuideSource> sources;
  final DateTime? checkedOn;

  // Of a state.
  final String capital;
  final String languages;

  /// What it is known for: "Kathakali, houseboats and Onam".
  final String culture;
  final PlacePhoto? photo;
  final List<GuideLine> history;
  final List<GuideLine> festivals;
  final List<GuideLine> arts;

  /// What Indians need to go there. Null: nothing.
  final GuideLine? permit;

  /// "2 to 3 days".
  String get days => daysFrom < 1
      ? ''
      : daysFrom == daysTo
      ? '$daysFrom ${daysFrom == 1 ? 'day' : 'days'}'
      : '$daysFrom to $daysTo days';

  /// "Hanoi, Vietnam".
  String get fullName => isCountry ? name : '$name, $country';

  /// For what is written with a card of the month's guides.
  MonthGuideCard get card =>
      MonthGuideCard(id: id, place: name, country: country, cover: cover);

  factory GuidePage.fromJson(
    Map<String, dynamic> m, {
    GuideKind kind = GuideKind.place,
  }) {
    final country = kind == GuideKind.country;
    final days = _m(m['days']);
    final best = _m(m['bestText']);
    final ease = _m(m['ease']);
    // A country gives its days as well, a place only the levels.
    final budget = m['budget'] is List
        ? m['budget']
        : _m(m['budget'])['levels'];
    final costs = _list(budget, (row) => _n(row['perDay']) ?? 0);
    List<GuideLine> lines(String key) => _list(m[key], GuideLine.fromJson);
    List<PlaceSpot> spots(String key) => _list(m[key], PlaceSpot.fromJson);
    return GuidePage(
      id: _s(m['id']),
      name: country ? _s(m['country']) : _s(m['place']),
      country: _s(m['country']),
      kind: kind,
      countryId: _s(m['countryId']),
      cover: _s(m['cover']),
      tagline: _s(m['tagline']),
      intro: _s(m['intro']),
      lat: _n(m['lat']),
      lng: _n(m['lng']),
      daysFrom: _i(days['from']),
      daysTo: _i(days['to']),
      daysText: _s(days['text']),
      months: [
        if (m['months'] is List && (m['months'] as List).length == 12)
          for (final level in m['months'] as List) _s(level),
      ],
      best: _s(m['best']),
      bestText: _s(best['text']),
      bestSource: GuideSource.fromJson(best['source']),
      perDay: costs.firstOrNull ?? 0,
      places: _list(m['places'], PlaceCard.fromJson),
      sights: spots('sights'),
      areas: spots('areas'),
      food: lines('food'),
      eatAt: spots('eatAt'),
      activities: spots('activities'),
      around: lines('around'),
      arriving: lines('arriving'),
      ease: _s(ease['level']),
      easeText: _s(ease['text']),
      easeSource: GuideSource.fromJson(ease['source']),
      know: lines('know'),
      scams: lines('scams'),
      safety: lines('safety'),
      tips: lines('tips'),
      // Those of a country are reasons to go, shown on Home.
      seasons: country ? const [] : _list(m['seasons'], PlaceSeason.fromJson),
      trending: _list(m['trending'], GuidePoint.fromJson),
      sources: [
        if (m['sources'] is List)
          for (final row in m['sources'] as List) GuideSource.fromJson(row),
      ],
      checkedOn: DateTime.tryParse(_s(m['checkedOn'])),
      capital: _s(m['capital']),
      languages: _s(m['languages']),
      culture: _s(m['culture']),
      photo: PlacePhoto.free(m['photo']),
      history: lines('history'),
      festivals: lines('festivals'),
      arts: lines('arts'),
      full: m['full'] != false,
      wide: _s(_m(m['wide'])['name']),
      wideParts: {
        if (_m(m['wide'])['parts'] case final List parts)
          for (final part in parts) _s(part),
      },
      within: m['within'] is Map
          ? (id: _s(_m(m['within'])['id']), name: _s(_m(m['within'])['name']))
          : null,
      permit: m['permit'] is Map ? GuideLine.fromJson(_m(m['permit'])) : null,
    );
  }
}

/// A country with a page, for Discover.
class GuideCountry {
  const GuideCountry({
    required this.id,
    required this.name,
    this.cover = '',
    this.tagline = '',
  });
  final String id;
  final String name;
  final String cover;
  final String tagline;

  factory GuideCountry.fromJson(Map m) => GuideCountry(
    id: '${m['id'] ?? ''}',
    name: '${m['name'] ?? ''}',
    cover: '${m['cover'] ?? ''}',
    tagline: '${m['tagline'] ?? ''}',
  );
}

/// A town, island or beach with a page, for Discover.
class GuideTown {
  const GuideTown({
    required this.id,
    required this.name,
    required this.country,
    this.tagline = '',
    this.best = '',
    this.beach = false,
    this.full = false,
  });
  final String id;
  final String name;

  /// As we plan it: Kerala and Andaman are trips of their own.
  final String country;
  final String tagline;

  /// "November to January".
  final String best;
  final bool beach;

  /// Written in full. The others have the map, the weather and the basics.
  final bool full;

  factory GuideTown.fromJson(Map m) => GuideTown(
    id: '${m['id'] ?? ''}',
    name: '${m['place'] ?? ''}',
    country: '${m['country'] ?? ''}',
    tagline: '${m['tagline'] ?? ''}',
    best: '${m['best'] ?? ''}',
    beach: m['beach'] == true,
    full: m['full'] == true,
  );

  String get land =>
      const {'Kerala', 'Andaman'}.contains(country) ? 'India' : country;
}

class GuideList {
  const GuideList({this.countries = const [], this.towns = const []});
  final List<GuideCountry> countries;
  final List<GuideTown> towns;

  factory GuideList.fromJson(Map<String, dynamic> m) => GuideList(
    countries: [
      for (final c in (m['countries'] as List? ?? const []).whereType<Map>())
        GuideCountry.fromJson(c),
    ],
    towns: [
      for (final p in (m['places'] as List? ?? const []).whereType<Map>())
        GuideTown.fromJson(p),
    ],
  );
}
