/// Best places of the coming month, as `GET /planner/month-guides` gives them.
library;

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
  const MonthGuides({this.name = '', this.guides = const []});

  /// "January".
  final String name;
  final List<MonthGuideCard> guides;

  factory MonthGuides.fromJson(Map<String, dynamic> m) => MonthGuides(
    name: _s(m['name']),
    guides: _list(m['guides'], MonthGuideCard.fromJson),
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
  });
  final String title;
  final String text;
  final GuideSource source;
  final String when;
  final String mode;

  factory GuideLine.fromJson(Map<String, dynamic> m) => GuideLine(
    title: _s(m['title']),
    text: _s(m['text']),
    source: GuideSource.fromJson(m['source']),
    when: _s(m['when']),
    mode: _s(m['mode']),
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

class MonthGuide {
  const MonthGuide({
    required this.card,
    this.monthIndex = 0,
    this.monthName = '',
    this.rain = const [],
    this.high = const [],
    this.low = const [],
    this.why = const [],
    this.know = const [],
    this.ease = '',
    this.easeText = '',
    this.easeSource = const GuideSource(),
    this.arriving = const [],
    this.around = const [],
    this.festivals = const [],
    this.food = const [],
    this.scams = const [],
    this.safety = const [],
    this.points = const [],
    this.trending = const [],
    this.sources = const [],
    this.writtenAt,
  });
  final MonthGuideCard card;

  /// 0 is January.
  final int monthIndex;
  final String monthName;

  /// Twelve months each, January first.
  final List<double> rain;
  final List<double> high;
  final List<double> low;
  final List<GuideLine> why;
  final List<GuideLine> know;

  /// "Easy", "Some planning" or "Hard" without your own vehicle.
  final String ease;
  final String easeText;
  final GuideSource easeSource;
  final List<GuideLine> arriving;
  final List<GuideLine> around;
  final List<GuideLine> festivals;
  final List<GuideLine> food;
  final List<GuideLine> scams;
  final List<GuideLine> safety;
  final List<GuidePoint> points;
  final List<GuidePoint> trending;
  final List<GuideSource> sources;
  final DateTime? writtenAt;

  factory MonthGuide.fromJson(Map<String, dynamic> m) {
    final climate = m['climate'] is Map ? m['climate'] as Map : const {};
    final ease = m['ease'] is Map ? m['ease'] as Map : const {};
    List<double> year(Object? v) => [
      if (v is List && v.length == 12)
        for (final n in v) _d(n),
    ];
    List<GuideLine> lines(String key) => _list(m[key], GuideLine.fromJson);
    return MonthGuide(
      card: MonthGuideCard.fromJson(m),
      monthIndex: _d(m['monthIndex']).round().clamp(0, 11),
      monthName: _s(m['name']),
      rain: year(climate['rain']),
      high: year(climate['high']),
      low: year(climate['low']),
      why: lines('why'),
      know: lines('know'),
      ease: _s(ease['level']),
      easeText: _s(ease['text']),
      easeSource: GuideSource.fromJson(ease['source']),
      arriving: lines('arriving'),
      around: lines('around'),
      festivals: lines('festivals'),
      food: lines('food'),
      scams: lines('scams'),
      safety: lines('safety'),
      points: _list(m['points'], GuidePoint.fromJson),
      trending: _list(m['trending'], GuidePoint.fromJson),
      sources: [
        if (m['sources'] is List)
          for (final row in m['sources'] as List) GuideSource.fromJson(row),
      ],
      writtenAt: DateTime.tryParse(_s(m['writtenAt'])),
    );
  }
}
