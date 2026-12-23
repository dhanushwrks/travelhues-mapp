/// Best places of the coming month, as `GET /planner/month-guides` gives them.
library;

import 'planner_models.dart' show PlacePhoto;

String _s(Object? v) => v is String ? v : '';
double _d(Object? v) => v is num ? v.toDouble() : 0;
List<T> _list<T>(Object? v, T Function(Map<String, dynamic>) read) => [
  if (v is List)
    for (final row in v)
      if (row is Map) read(row.cast<String, dynamic>()),
];

class MonthGuideCard {
  const MonthGuideCard({
    required this.id,
    required this.place,
    required this.country,
    this.month = '',
    this.cover = '',
    this.summary = '',
    this.lat = 0,
    this.lng = 0,
    this.high = 0,
    this.rain = 0,
    this.growth,
    this.page = '',
  });
  final String id;
  final String place;
  final String country;

  /// "January 2027".
  final String month;

  /// A StockArt key, for when there is no photo.
  final String cover;
  final String summary;
  final double lat;
  final double lng;

  /// Usual for the month: °C by day, and mm of rain a day.
  final int high;
  final double rain;

  /// Percent more people reading about it than four weeks before.
  final int? growth;

  final String page;

  /// The page about the place: "hanoi" of "hanoi-2027-01".
  String get placeId =>
      page.isNotEmpty ? page : id.replaceFirst(RegExp(r'-\d{4}-\d{2}$'), '');

  /// 1 is January.
  int get monthNumber => int.tryParse(id.split('-').last) ?? 0;

  String get sky => skyFor(rain);
  bool get rising => (growth ?? 0) >= 15;

  factory MonthGuideCard.fromJson(Map<String, dynamic> m) => MonthGuideCard(
    id: _s(m['id']),
    place: _s(m['place']),
    country: _s(m['country']),
    month: _s(m['month']),
    cover: _s(m['cover']),
    summary: _s(m['summary']),
    lat: _d(m['lat']),
    lng: _d(m['lng']),
    high: _d(m['high']).round(),
    rain: _d(m['rain']),
    growth: m['growth'] is num ? (m['growth'] as num).round() : null,
    page: _s(m['page']),
  );
}

/// Rain in words, from mm a day.
String skyFor(double rain) => switch (rain) {
  <= 1.5 => 'Dry',
  <= 4 => 'A little rain',
  <= 8 => 'Showers most days',
  _ => 'Very wet',
};

class MonthGuides {
  const MonthGuides({
    this.name = '',
    this.guides = const [],
    this.months = const [],
  });

  /// "January".
  final String name;
  final List<MonthGuideCard> guides;

  /// This one and those after it, as far as they are ready.
  final List<MonthGuides> months;

  factory MonthGuides.fromJson(Map<String, dynamic> m) => MonthGuides(
    name: _s(m['name']),
    guides: _list(m['guides'], MonthGuideCard.fromJson),
    months: _list(m['months'], MonthGuides.fromJson),
  );
}

class GuideSource {
  const GuideSource({this.label = '', this.url = ''});
  final String label;
  final String url;

  factory GuideSource.fromJson(Object? v) {
    final m = v is Map ? v : const {};
    return GuideSource(label: _s(m['label']), url: _s(m['url']));
  }
}

/// One checked line of a guide. [when] and [mode] only where they apply.
class GuideLine {
  const GuideLine({
    required this.title,
    required this.text,
    this.source = const GuideSource(),
    this.when = '',
    this.mode = '',
    this.veg = false,
    this.photo,
  });
  final String title;
  final String text;
  final GuideSource source;
  final String when;
  final String mode;

  /// A dish without meat or fish.
  final bool veg;

  /// Free to use, with who took it.
  final PlacePhoto? photo;

  factory GuideLine.fromJson(Map<String, dynamic> m) => GuideLine(
    title: _s(m['title'] ?? m['name']),
    text: _s(m['text']),
    source: GuideSource.fromJson(m['source']),
    when: _s(m['when']),
    mode: _s(m['mode']),
    veg: m['veg'] == true,
    photo: PlacePhoto.free(m['photo']),
  );
}

/// Something on the guide's map: `see`, `do` or `eat`.
class GuidePoint {
  const GuidePoint({
    required this.name,
    required this.kind,
    this.lat,
    this.lng,
    this.growth = 0,
    this.views = 0,
    this.url = '',
  });
  final String name;
  final String kind;
  final double? lat;
  final double? lng;

  /// Only for what people read about: percent more than four weeks before,
  /// how many read it, and the article.
  final int growth;
  final int views;
  final String url;

  bool get rising => growth >= 10;

  /// "40% more readers", or "9,400 readers" when that is not news.
  String get readers => rising
      ? '$growth% more readers'
      : '${'${views ~/ 100 * 100}'.replaceFirstMapped(RegExp(r'^(\d+)(\d{3})$'), (m) => '${m[1]},${m[2]}')} readers';

  /// What the planner calls it.
  String get itemKind => switch (kind) {
    'eat' => 'Food',
    'do' => 'Activity',
    _ => 'Sight',
  };

  factory GuidePoint.fromJson(Map<String, dynamic> m) => GuidePoint(
    name: _s(m['name']),
    kind: _s(m['kind']),
    lat: m['lat'] is num ? _d(m['lat']) : null,
    lng: m['lng'] is num ? _d(m['lng']) : null,
    growth: _d(m['growth']).round(),
    views: _d(m['views']).round(),
    url: _s(m['url']),
  );
}
