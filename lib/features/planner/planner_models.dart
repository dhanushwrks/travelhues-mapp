/// Shapes returned by the planner API (`travelhues-api/src/planner`).
/// Money arrives in rupees.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, mapEquals;

import 'trip_route.dart';

export 'trip_route.dart';

String _s(Object? v) => v is String ? v : (v?.toString() ?? '');
int _i(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
double _d(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
bool _b(Object? v) => v == true;
List<Map<String, dynamic>> _maps(Object? v) => v is List
    ? v.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList()
    : const [];
List<String> _strings(Object? v) =>
    v is List ? v.map((e) => '$e').toList() : const [];

class CreatorRef {
  const CreatorRef({
    required this.id,
    required this.username,
    required this.displayName,
    required this.avatarUrl,
  });
  final String id;
  final String username;
  final String displayName;
  final String avatarUrl;

  String get first => displayName.split(' ').first;

  static CreatorRef? fromJson(Object? json) {
    if (json is! Map) return null;
    final m = json.cast<String, dynamic>();
    return CreatorRef(
      id: _s(m['id']),
      username: _s(m['username']),
      displayName: _s(m['displayName']),
      avatarUrl: _s(m['avatarUrl']),
    );
  }
}

class TripCard {
  const TripCard({
    required this.id,
    required this.slug,
    required this.title,
    required this.country,
    required this.places,
    required this.cover,
    required this.mood,
    required this.days,
    required this.price,
    required this.creator,
    required this.rating,
    required this.buyers,
    required this.saves,
    required this.status,
    this.reviews = 0,
    String homeCountry = '',
  }) : _home = homeCountry;

  final String _home;

  /// The country without regions: India for a trip to Kerala.
  String get homeCountry => _home.isEmpty ? country : _home;

  final String id;
  final String slug;
  final String title;
  final String country;
  final List<String> places;
  final String cover;
  final String mood;
  final int days;
  final double price;
  final CreatorRef? creator;
  final double? rating;
  final int reviews;
  final int buyers;
  final int saves;
  final String status;

  bool get byCreator => creator != null;
  String get where => places.join(', ');

  factory TripCard.fromJson(Map<String, dynamic> m) => TripCard(
    id: _s(m['id']),
    slug: _s(m['slug']),
    title: _s(m['title']),
    country: _s(m['country']),
    places: _strings(m['places']),
    cover: _s(m['cover']),
    mood: _s(m['mood']),
    days: _i(m['days']),
    price: _d(m['price']),
    creator: CreatorRef.fromJson(m['creator']),
    rating: m['rating'] == null ? null : _d(m['rating']),
    buyers: _i(m['buyers']),
    saves: _i(m['saves']),
    status: _s(m['status']),
    reviews: _i(m['reviews']),
    homeCountry: _s(m['homeCountry']),
  );
}

/// What one traveler said of a creator's trip.
class TripReview {
  const TripReview({
    required this.by,
    required this.avatarUrl,
    required this.rating,
    required this.text,
    required this.createdAt,
  });
  final String by;
  final String avatarUrl;
  final int rating;
  final String text;
  final String createdAt;

  factory TripReview.fromJson(Map<String, dynamic> m) => TripReview(
    by: _s(m['by']),
    avatarUrl: _s(m['avatarUrl']),
    rating: _i(m['rating']),
    text: _s(m['text']),
    createdAt: _s(m['createdAt']),
  );
}

class TripReviewList {
  const TripReviewList({
    required this.rating,
    required this.reviews,
    required this.items,
    required this.mine,
    required this.canReview,
  });
  final double? rating;
  final int reviews;
  final List<TripReview> items;
  final TripReview? mine;

  /// Only someone who planned with the trip.
  final bool canReview;

  factory TripReviewList.fromJson(Map<String, dynamic> m) => TripReviewList(
    rating: m['rating'] == null ? null : _d(m['rating']),
    reviews: _i(m['reviews']),
    items: [
      if (m['items'] is List)
        for (final r in m['items'] as List)
          TripReview.fromJson((r as Map).cast<String, dynamic>()),
    ],
    mine: m['mine'] is Map
        ? TripReview.fromJson((m['mine'] as Map).cast<String, dynamic>())
        : null,
    canReview: m['canReview'] == true,
  );
}

class TemplateDayView {
  const TemplateDayView({
    required this.n,
    required this.title,
    required this.sub,
    required this.locked,
    required this.items,
  });
  final int n;
  final String title;
  final String sub;
  final bool locked;
  final List<Map<String, dynamic>> items;
}

/// A creator's own booking link. It opens through our server, which counts
/// the tap; the address itself never comes to the app.
class CreatorLink {
  const CreatorLink({required this.store, required this.by, required this.open});
  final String store;

  /// The creator's name. Empty: they have left.
  final String by;
  final String open;

  static CreatorLink? maybe(Object? v) => v is Map && _s(v['open']).isNotEmpty
      ? CreatorLink(
          store: _s(v['store']),
          by: _s(v['by']),
          open: _s(v['open']),
        )
      : null;
}

const noteKinds = [
  'Things to know',
  'Scam alert',
  'Getting around',
  'Money',
  'Story',
];

/// Something to read with a trip, written by its creator.
class TripNote {
  const TripNote({
    required this.id,
    required this.kind,
    required this.title,
    this.text = '',
    this.photos = const [],
  });
  final String id;
  final String kind;
  final String title;

  /// Empty in a list of notes; the note itself has it.
  final String text;
  final List<String> photos;

  static List<TripNote> list(Object? v) => [
    for (final n in _maps(v))
      TripNote(
        id: _s(n['id']),
        kind: _s(n['kind']),
        title: _s(n['title']),
        text: _s(n['text']),
        photos: _strings(n['photos']),
      ),
  ];
}

/// The creator's trip a plan was made from, while they still show it.
typedef TripFrom = ({String tripId, String by, List<TripNote> notes});

/// Where the creator stayed. Without photos and a link until it is unlocked.
typedef TemplateStay = ({
  String place,
  int nights,
  String name,
  List<String> photos,
  CreatorLink? link,
});

class TemplateDetail {
  const TemplateDetail({
    required this.card,
    required this.freeDays,
    required this.unlocked,
    required this.days,
    required this.perks,
    this.stays = const [],
    this.notes = const [],
  });
  final List<TemplateStay> stays;
  final List<TripNote> notes;
  final TripCard card;
  final int freeDays;
  final bool unlocked;
  final List<TemplateDayView> days;
  final List<String> perks;

  /// The detail response reuses `days` for the day list, so the card's
  /// day count comes from that list.
  factory TemplateDetail.fromJson(Map<String, dynamic> m) => TemplateDetail(
    card: TripCard.fromJson({
      ...m,
      'days': m['days'] is List ? (m['days'] as List).length : m['days'],
    }),
    freeDays: _i(m['freeDays']),
    unlocked: _b(m['unlocked']),
    perks: _strings(m['perks']),
    notes: TripNote.list(m['notes']),
    stays: [
      for (final s in _maps(m['stops']))
        if (_s(s['stayName']).isNotEmpty)
          (
            place: _s(s['place']),
            nights: _i(s['nights']),
            name: _s(s['stayName']),
            photos: _strings(s['photos']),
            link: CreatorLink.maybe(s['link']),
          ),
    ],
    days: _maps(m['days'])
        .map(
          (d) => TemplateDayView(
            n: _i(d['n']),
            title: _s(d['title']),
            sub: _s(d['sub']),
            locked: _b(d['locked']),
            items: _maps(d['items']),
          ),
        )
        .toList(),
  );
}

class DestStop {
  const DestStop({
    required this.place,
    required this.nights,
    required this.stay,
    required this.nightly,
  });
  final String place;
  final int nights;
  final String stay;
  final double nightly;
}

class DestinationPreset {
  const DestinationPreset({
    required this.name,
    required this.cover,
    required this.sub,
    required this.airports,
    required this.stops,
    this.budget,
    this.visaFree,
  });
  final String name;
  final String cover;
  final String sub;
  final List<String> airports;
  final List<DestStop> stops;

  /// Our rough guide to what a trip costs there.
  final TripBudget? budget;

  /// For Indian passports only. Null: they need a visa.
  final VisaFree? visaFree;

  factory DestinationPreset.fromJson(Map<String, dynamic> m) =>
      DestinationPreset(
        name: _s(m['name']),
        cover: _s(m['cover']),
        sub: _s(m['sub']),
        airports: _strings(m['airports']),
        stops: _maps(m['stops'])
            .map(
              (s) => DestStop(
                place: _s(s['place']),
                nights: _i(s['nights']),
                stay: _s(s['stay']),
                nightly: _d(s['nightly']),
              ),
            )
            .toList(),
        budget: m['budget'] is Map
            ? TripBudget.fromJson((m['budget'] as Map).cast<String, dynamic>())
            : null,
        visaFree: m['visaFree'] is Map
            ? VisaFree.fromJson((m['visaFree'] as Map).cast<String, dynamic>())
            : null,
      );
}

/// Rupees for one person.
typedef TripCost = ({String level, double perDay, double total});

class TripBudget {
  const TripBudget({required this.days, required this.levels});
  final int days;
  final List<TripCost> levels;

  TripCost? at(String level) =>
      levels.where((c) => c.level == level).firstOrNull;

  factory TripBudget.fromJson(Map<String, dynamic> m) => TripBudget(
    days: _i(m['days']),
    levels: [
      for (final c in _maps(m['levels']))
        (level: _s(c['level']), perDay: _d(c['perDay']), total: _d(c['total'])),
    ],
  );
}

/// A reason to go now: blossoms, a festival, the clear months.
class SeasonCard {
  const SeasonCard({
    required this.id,
    required this.country,
    required this.title,
    required this.when,
    required this.cover,
    required this.startOn,
    required this.endOn,
    required this.days,
    required this.from,
  });
  final String id;
  final String country;
  final String title;

  /// "Usually late March to early April".
  final String when;
  final String cover;
  final String startOn;
  final String endOn;
  final int days;

  /// Our rough guide for one person at the Budget level.
  final double from;

  /// The new-trip page with all of this filled in.
  String get start => Uri(
    path: '/trips/new',
    queryParameters: {
      'to': country,
      'from': startOn,
      'until': endOn,
      'budget': 'Budget',
    },
  ).toString();

  factory SeasonCard.fromJson(Map<String, dynamic> m) => SeasonCard(
    id: _s(m['id']),
    country: _s(m['country']),
    title: _s(m['title']),
    when: _s(m['when']),
    cover: _s(m['cover']),
    startOn: _s(m['start']),
    endOn: _s(m['end']),
    days: _i(m['days']),
    from: _d(m['from']),
  );
}

/// A creator's short video. It always belongs to a trip.
class TripReel {
  const TripReel({
    required this.id,
    required this.source,
    required this.url,
    required this.poster,
    required this.caption,
    required this.sample,
    required this.trip,
    this.instagram = '',
  });

  /// The same video on Instagram, when the creator added it.
  final String instagram;
  final String id;

  /// `upload`, `youtube` or `instagram`.
  final String source;
  final String url;
  final String poster;
  final String caption;
  final bool sample;
  final TripCard trip;

  String get videoId => Uri.tryParse(url)?.queryParameters['v'] ?? '';

  factory TripReel.fromJson(Map<String, dynamic> m) => TripReel(
    id: _s(m['id']),
    source: _s(m['source']),
    url: _s(m['url']),
    poster: _s(m['poster']),
    caption: _s(m['caption']),
    sample: m['sample'] == true,
    instagram: _s(m['instagram']),
    trip: TripCard.fromJson((m['trip'] as Map).cast<String, dynamic>()),
  );
}

class VisaFree {
  const VisaFree({
    required this.label,
    required this.stay,
    required this.steps,
    required this.sources,
    required this.checkedOn,
  });

  /// "No visa", "Free visa on arrival", "Permit, no visa".
  final String label;
  final String stay;
  final List<String> steps;
  final List<EntryLink> sources;
  final String checkedOn;

  factory VisaFree.fromJson(Map<String, dynamic> m) => VisaFree(
    label: _s(m['label']),
    stay: _s(m['stay']),
    steps: _strings(m['steps']),
    sources: EntryLink.list(m['sources']),
    checkedOn: _s(m['checkedOn']),
  );
}

const _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// 2027-03-06, as the API sends and reads dates.
String ymd(DateTime d) =>
    '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

/// "Sat 6 Mar".
String shortDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]} ${d.day} ${_monthNames[d.month - 1]}';

/// The next twelve months as "Mar 2027", starting with this one.
List<String> monthsFrom(DateTime now) => [
  for (var i = 0; i < 12; i++)
    () {
      final d = DateTime(now.year, now.month + i);
      return '${_monthNames[d.month - 1]} ${d.year}';
    }(),
];

/// A part of a country the traveler can pick.
class TripArea {
  const TripArea({
    required this.name,
    this.region = '',
    this.sub = '',
    this.nights = 2,
    this.country = '',
    this.stay,
    this.overnight = false,
  });
  final String country;

  /// The nights they want there; 0 is a day trip. Null: not said.
  final int? stay;

  /// They travel there through the night.
  final bool overnight;
  final String name;
  final String region;
  final String sub;

  /// Nights people usually need there.
  final int nights;

  factory TripArea.fromJson(Map<String, dynamic> m) => TripArea(
    name: _s(m['name']),
    region: _s(m['region']),
    sub: _s(m['sub']),
    nights: _i(m['nights']) == 0 ? 2 : _i(m['nights']),
    country: _s(m['country']),
  );

  TripArea copyWith({String? country, int? stay, bool? overnight}) => TripArea(
    name: name,
    region: region,
    sub: sub,
    nights: nights,
    country: country ?? this.country,
    stay: stay ?? this.stay,
    overnight: overnight ?? this.overnight,
  );
}

/// How they get there and back. Everything may be empty: not sure yet.
class Getting {
  const Getting({
    this.from = '',
    this.mode = '',
    this.arrive = '',
    this.leave = '',
    this.overnight = false,
  });

  /// They leave home on day 1 and get there on day 2.
  final bool overnight;

  /// The town they start from.
  final String from;

  /// Flight, Train, Bus, Drive or Taxi.
  final String mode;

  /// Morning, Afternoon, Evening or Night, on the first and the last day.
  final String arrive;
  final String leave;

  bool get empty =>
      from.isEmpty &&
      mode.isEmpty &&
      arrive.isEmpty &&
      leave.isEmpty &&
      !overnight;

  Getting copyWith({
    String? from,
    String? mode,
    String? arrive,
    String? leave,
    bool? overnight,
  }) => Getting(
    from: from ?? this.from,
    mode: mode ?? this.mode,
    arrive: arrive ?? this.arrive,
    leave: leave ?? this.leave,
    overnight: overnight ?? this.overnight,
  );

  Map<String, dynamic> toJson() => {
    'from': from,
    'mode': mode,
    'arrive': arrive,
    'leave': leave,
    if (overnight) 'overnight': true,
  };
}

/// One way to go, with its usual time.
class TravelWay {
  const TravelWay({
    required this.mode,
    this.about = '',
    this.title = '',
    this.sub = '',
  });
  final String mode;
  final String about;
  final String title;
  final String sub;

  static List<TravelWay> list(Object? json) => [
    for (final m in _maps(json))
      TravelWay(
        mode: _s(m['mode']),
        about: _s(m['about']),
        title: _s(m['title']),
        sub: _s(m['sub']),
      ),
  ];
}

/// The way there or home in a draft: the one picked, and the others.
class DraftLeg {
  const DraftLeg({required this.mode, required this.ways});
  final String mode;
  final List<TravelWay> ways;

  TravelWay? get way => ways.where((w) => w.mode == mode).firstOrNull;

  /// Keeps this one when [mode] is not among the ways.
  DraftLeg pick(String mode) =>
      ways.any((w) => w.mode == mode) ? DraftLeg(mode: mode, ways: ways) : this;

  static DraftLeg? maybe(Object? json) {
    if (json is! Map) return null;
    final leg = DraftLeg(
      mode: _s(json['mode']),
      ways: TravelWay.list(json['ways']),
    );
    return leg.way == null ? null : leg;
  }

  Map<String, dynamic> toJson() => {
    'mode': mode,
    'ways': [
      for (final w in ways) {'mode': w.mode, 'about': w.about},
    ],
  };
}

/// Spreads [target] nights over places, by what each usually needs, at least
/// one each. The API does the same when no route is sent.
List<int> fitNights(List<int> usual, int target) {
  final nights = [...usual];
  if (nights.isEmpty) return nights;
  var sum = nights.fold(0, (a, b) => a + b);
  for (var i = 0; sum < target; i++, sum++) {
    nights[i % nights.length]++;
  }
  while (sum > target) {
    var most = 0;
    for (var i = 1; i < nights.length; i++) {
      if (nights[i] > nights[most]) most = i;
    }
    if (nights[most] <= 1) break;
    nights[most]--;
    sum--;
  }
  return nights;
}

class Answers {
  const Answers({
    this.destination = '',
    this.more = const [],
    this.areas = const [],
    this.dateMode = '',
    this.start,
    this.end,
    this.days = 7,
    this.month = '',
    this.who = 'Couple',
    this.adults = 2,
    this.children = 0,
    this.infants = 0,
    this.budget = 'Comfort',
    this.pace = 'Balanced',
    this.interests = const {},
    this.brief = '',
    this.getting = const Getting(),
  });

  /// The API plans trips of up to this many days.
  static const maxDays = 31;

  /// How long ago a past trip can have been. The API says the same.
  static const yearsBack = 10;
  static const maxPeople = 12;

  /// The first country.
  final String destination;

  /// The other countries of the trip, in order.
  final List<String> more;

  List<String> get countries => [
    if (destination.isNotEmpty) destination,
    ...more,
  ];

  /// "Korea, Hong Kong and Macao".
  String get where => joinNames(countries);

  /// Places in visit order; one can come back later. Empty: not sure yet.
  final List<TripArea> areas;

  /// '' until answered, then `specific` (start and end) or `flexible`
  /// (days and month).
  final String dateMode;
  final DateTime? start;
  final DateTime? end;
  final int days;
  final String month;
  final String who;
  final int adults;
  final int children;
  final int infants;
  final String budget;
  final String pace;
  final Set<String> interests;

  /// The trip in the traveler's own words, for the AI planner.
  final String brief;

  /// Getting there and back.
  final Getting getting;

  Answers copyWith({
    String? destination,
    List<String>? more,
    List<TripArea>? areas,
    String? dateMode,
    DateTime? start,
    DateTime? end,
    int? days,
    String? month,
    String? who,
    int? adults,
    int? children,
    int? infants,
    String? budget,
    String? pace,
    Set<String>? interests,
    String? brief,
    Getting? getting,
  }) => Answers(
    destination: destination ?? this.destination,
    more: more ?? this.more,
    areas: areas ?? this.areas,
    dateMode: dateMode ?? this.dateMode,
    start: start ?? this.start,
    end: end ?? this.end,
    days: days ?? this.days,
    month: month ?? this.month,
    who: who ?? this.who,
    adults: adults ?? this.adults,
    children: children ?? this.children,
    infants: infants ?? this.infants,
    budget: budget ?? this.budget,
    pace: pace ?? this.pace,
    interests: interests ?? this.interests,
    brief: brief ?? this.brief,
    getting: getting ?? this.getting,
  );

  bool get specific => dateMode == 'specific';

  /// The last day is over: a trip to keep, not one to plan.
  bool get isPast {
    final now = DateTime.now();
    return specific &&
        start != null &&
        end != null &&
        end!.isBefore(DateTime(now.year, now.month, now.day));
  }

  /// Friends and family are counted; solo is one and a couple is two.
  bool get countsPeople => who == 'Friends' || who == 'Family';

  int get travellers => switch (who) {
    'Solo' => 1,
    'Couple' => 2,
    _ => adults + children + infants,
  };

  bool get datesReady =>
      specific ? start != null && end != null : month.isNotEmpty;

  /// Days including the first and the last.
  int get tripDays => specific && start != null && end != null
      ? DateTime.utc(end!.year, end!.month, end!.day)
                .difference(DateTime.utc(start!.year, start!.month, start!.day))
                .inDays +
            1
      : days;
  int get nights => tripDays - 1;

  /// What stops these dates from working, or ''.
  String get datesProblem => !datesReady
      ? ''
      : tripDays < 2
      ? 'Pick an end date after the start date.'
      : tripDays > maxDays
      ? 'We plan trips of up to $maxDays days.'
      : _least > nights
      ? '${areas.isEmpty ? 'This trip needs' : '${_rows.length} ${_rows.length == 1 ? 'place needs' : 'places need'}'} at least ${_least + 1} days. Add days, or take out a place or a night.'
      : '';

  /// The night spent getting there, unless the first place says it already.
  int get _wayThere =>
      getting.overnight && !(areas.firstOrNull?.overnight ?? false) ? 1 : 0;

  /// The nights that are asked for: one for each place left open.
  int get _least =>
      _wayThere +
      _rows.fold<int>(
        0,
        (sum, a) => sum + (a.stay ?? 1) + (a.overnight ? 1 : 0),
      );

  /// Countries of the trip without a place yet.
  List<String> get placeless => [
    for (final c in countries)
      if (!areas.any((a) => (a.country.isEmpty ? destination : a.country) == c))
        c,
  ];

  /// The places in order. A country without one stands there by its own name,
  /// so it keeps its nights and Niya can pick a place in it.
  List<TripArea> get _rows {
    final rows = [...areas];
    for (final c in placeless) {
      final k = countries.indexOf(c);
      final at = rows.indexWhere((a) => countries.indexOf(a.country) > k);
      rows.insert(at < 0 ? rows.length : at, TripArea(name: c, country: c));
    }
    return rows;
  }

  /// Nights nobody said where to spend. They go to the places left open.
  int get spareNights =>
      areas.isEmpty || _rows.any((a) => a.stay == null) ? 0 : nights - _least;

  String get when => !datesReady
      ? ''
      : specific
      ? '${start!.day} ${_monthNames[start!.month - 1]} to ${end!.day} ${_monthNames[end!.month - 1]}${isPast ? ' ${end!.year}' : ''}'
      : '$month, $days days';

  String get people {
    if (!countsPeople || (children == 0 && infants == 0)) {
      return '$travellers ${travellers > 1 ? 'travellers' : 'traveller'}';
    }
    String n(int count, String one, String many) =>
        '$count ${count == 1 ? one : many}';
    return [
      n(adults, 'adult', 'adults'),
      if (children > 0) n(children, 'child', 'children'),
      if (infants > 0) n(infants, 'infant', 'infants'),
    ].join(', ');
  }

  /// "Day 2" on a flexible trip, "Sun 7 Mar" on a fixed one.
  String dayLabel(int n) =>
      specific && start != null ? shortDate(dateOf(n)!) : 'Day $n';

  DateTime? dateOf(int n) => specific && start != null
      ? DateTime(start!.year, start!.month, start!.day + n - 1)
      : null;

  /// The places with their nights. What they said comes first; the rest is
  /// shared over the places left open. The API does the same.
  List<RouteStop> get route {
    final rows = _rows;
    int guess(TripArea a) => a.stay ?? a.nights;
    final travelling = _wayThere + rows.where((a) => a.overnight).length;
    final sleeping = [
      for (final a in rows)
        if (a.stay != 0) a,
    ];
    final open = [
      for (final a in sleeping)
        if (a.stay == null) a,
    ];
    final left =
        nights -
        travelling -
        sleeping.fold<int>(0, (sum, a) => sum + (a.stay ?? 0));
    final some = open.isNotEmpty && left >= open.length;
    final fitted =
        (!datesReady && areas.isNotEmpty
                ? sleeping.map(guess)
                : some
                ? fitNights([for (final a in open) a.nights], left)
                : fitNights([
                    for (final a in sleeping) guess(a),
                  ], nights - travelling))
            .iterator;
    final shared = !datesReady || !some;
    return [
      for (final (i, a) in rows.indexed)
        RouteStop(
          place: a.name,
          country: a.country,
          overnight: a.overnight || (i == 0 && getting.overnight),
          nights: a.stay == 0
              ? 0
              : shared || a.stay == null
              ? (fitted..moveNext()).current
              : a.stay!,
        ),
    ];
  }

  Map<String, dynamic> toJson() => {
    'destination': destination,
    'areas': [for (final a in areas) a.name],
    'countries': countries,
    'places': [
      for (final a in areas.isEmpty ? areas : _rows)
        {
          'place': a.name,
          if (a.country.isNotEmpty) 'country': a.country,
          'nights': a.stay,
          'overnight': a.overnight,
        },
    ],
    // A creator trip can be used before the dates are answered.
    'dateMode': specific && start != null ? 'specific' : 'flexible',
    if (specific && start != null) 'startDate': ymd(start!),
    if (specific && end != null) 'endDate': ymd(end!),
    if (!specific) 'days': days,
    if (!specific)
      'month': month.isEmpty ? monthsFrom(DateTime.now())[1] : month,
    'who': who,
    'adults': adults,
    'children': children,
    'infants': infants,
    'budget': budget,
    'pace': pace,
    'interests': interests.toList(),
    'brief': brief,
    // Nobody has to get to a trip that is over.
    if (!isPast) 'getting': getting.toJson(),
  };

  /// The answers behind a saved plan (`answers` in the plan view).
  factory Answers.fromPlan(Map<String, dynamic> plan) {
    final m = plan['answers'] is Map
        ? (plan['answers'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final specific = _s(m['dateMode']) != 'flexible';
    return Answers(
      destination: _s(plan['destination']),
      more: _strings(plan['countries']).skip(1).toList(),
      areas: [
        for (final s in _maps(plan['stops']))
          TripArea(
            name: _s(s['place']),
            country: _s(s['country']),
            stay: _i(s['nights']),
            overnight: _b(s['overnight']),
          ),
      ],
      dateMode: specific ? 'specific' : 'flexible',
      start: specific ? DateTime.tryParse(_s(plan['startDate'])) : null,
      end: specific ? DateTime.tryParse(_s(plan['endDate'])) : null,
      days: _i(m['days']) == 0 ? _i(plan['nights']) + 1 : _i(m['days']),
      month: _s(m['month']),
      who: _s(m['who']),
      adults: m['adults'] == null ? _i(plan['travellers']) : _i(m['adults']),
      children: _i(m['children']),
      infants: _i(m['infants']),
      budget: _s(m['budget']).isEmpty ? 'Comfort' : _s(m['budget']),
      pace: _s(m['pace']).isEmpty ? 'Balanced' : _s(m['pace']),
      interests: _strings(m['interests']).toSet(),
      brief: _s(m['brief']),
    );
  }
}

class DraftItem {
  const DraftItem({
    required this.time,
    required this.kind,
    required this.title,
    required this.sub,
    this.way = '',
    this.unsure = false,
  });
  final String time;
  final String kind;
  final String title;
  final String sub;

  /// From the place before it: "Walk, 0.8 km, about 11 min".
  final String way;

  /// Not found on the map, so worth a check.
  final bool unsure;

  DraftItem get withoutWay =>
      DraftItem(time: time, kind: kind, title: title, sub: sub, unsure: unsure);

  factory DraftItem.fromJson(Map<String, dynamic> m) => DraftItem(
    time: _s(m['time']),
    kind: _s(m['kind']),
    title: _s(m['title']),
    sub: _s(m['sub']),
    way: _s(m['way']),
    unsure: _b(m['unsure']),
  );

  Map<String, dynamic> toItem(int day) => {
    'day': day,
    'time': time,
    'kind': kind,
    'title': title,
    'sub': sub,
    'source': 'ai',
  };
}

/// A place visited on a day without a night there.
typedef DayTrip = ({String place, String country});

List<DayTrip> _trips(Object? v) => [
  for (final t in v is List ? v : const [])
    if (t is Map)
      (place: _s(t['place']), country: _s(t['country']))
    else
      (place: _s(t), country: ''),
];

class DraftDay {
  const DraftDay({
    required this.n,
    required this.dow,
    required this.num,
    required this.label,
    required this.place,
    this.last = false,
    this.items = const [],
    this.country = '',
    this.overnight = '',
    this.home = false,
    this.trips = const [],
  });
  final String country;

  /// Where they travel to that night. Empty: they sleep in [place].
  final String overnight;

  /// Day 1 of a trip that starts with a night journey: still at home.
  final bool home;
  final List<DayTrip> trips;

  DraftDay without(DraftItem item) => DraftDay(
    n: n,
    dow: dow,
    num: num,
    label: label,
    place: place,
    last: last,
    items: [
      for (final (i, row) in items.indexed)
        if (row != item)
          // Its way came from the place that is gone.
          i > 0 && items[i - 1] == item ? row.withoutWay : row,
    ],
    country: country,
    overnight: overnight,
    home: home,
    trips: trips,
  );
  final int n;
  final String dow;
  final String num;
  final String label;
  final String place;
  final bool last;
  final List<DraftItem> items;
}

/// One thing they asked for, and whether the plan has it.
class DraftWish {
  const DraftWish({required this.wish, required this.met, required this.note});
  final String wish;

  /// `yes`, `partly` or `no`.
  final String met;
  final String note;
}

/// A creator's trip Niya learned from.
class DraftCredit {
  const DraftCredit({
    required this.title,
    required this.username,
    required this.name,
    this.avatarUrl = '',
  });
  final String title;
  final String username;
  final String name;
  final String avatarUrl;
}

/// An itinerary that is not saved yet.
/// Why Niya was not asked: the day's requests are used up, or AI help is
/// switched off for a while. [signIn] when an account gives more.
class AiStop {
  const AiStop(this.message, {this.signIn = false, this.pro = false});
  final String message;
  final bool signIn;

  /// Pro gives more questions a day.
  final bool pro;

  static AiStop? maybe(Object? v) => v is Map && _s(v['message']).isNotEmpty
      ? AiStop(
          _s(v['message']),
          signIn: _b(v['signIn']),
          pro: _b(v['pro']),
        )
      : null;
}

class Draft {
  const Draft({
    required this.fromAi,
    this.stopped,
    required this.headline,
    required this.summary,
    required this.stops,
    required this.days,
    this.there,
    this.home,
    this.wishes = const [],
    this.question = '',
    this.options = const [],
    this.inspiredBy = const [],
  });

  /// Creators to thank. Only with Pro.
  final List<DraftCredit> inspiredBy;

  /// What Niya read in their words.
  final List<DraftWish> wishes;

  /// One thing Niya had to guess, with answers to tap. Usually empty.
  final String question;
  final List<String> options;

  /// How the trip starts and ends.
  final DraftLeg? there;
  final DraftLeg? home;

  Draft copyWith({List<DraftDay>? days, DraftLeg? there, DraftLeg? home}) =>
      Draft(
        fromAi: fromAi,
        stopped: stopped,
        headline: headline,
        summary: summary,
        stops: stops,
        days: days ?? this.days,
        there: there ?? this.there,
        home: home ?? this.home,
        wishes: wishes,
        question: question,
        options: options,
        inspiredBy: inspiredBy,
      );

  /// Both journeys, to save with the trip.
  Map<String, dynamic> get journey => {
    'there': ?there?.toJson(),
    'home': ?home?.toJson(),
  };

  /// False when the AI was not available and this is our standard draft.
  final bool fromAi;

  /// The reason, when it is one the traveler should know.
  final AiStop? stopped;
  final String headline;
  final String summary;
  final List<RouteStop> stops;
  final List<DraftDay> days;

  /// What to save: every drafted item on its day.
  List<Map<String, dynamic>> toItems() => [
    for (final d in days)
      for (final i in d.items) i.toItem(d.n),
  ];

  factory Draft.fromJson(Map<String, dynamic> m) => Draft(
    fromAi: _s(m['source']) == 'ai',
    stopped: AiStop.maybe(m['stopped']),
    there: DraftLeg.maybe(m['there']),
    home: DraftLeg.maybe(m['home']),
    wishes: [
      for (final w in _maps(m['wishes']))
        DraftWish(wish: _s(w['wish']), met: _s(w['met']), note: _s(w['note'])),
    ],
    inspiredBy: [
      for (final c in _maps(m['inspiredBy']))
        if (c['creator'] case final Map<dynamic, dynamic> by)
          DraftCredit(
            title: _s(c['title']),
            username: _s(by['username']),
            name: _s(by['displayName']),
            avatarUrl: _s(by['avatarUrl']),
          ),
    ],
    question: m['question'] is Map ? _s((m['question'] as Map)['ask']) : '',
    options: m['question'] is Map
        ? _strings((m['question'] as Map)['options'])
        : const [],
    headline: _s(m['headline']),
    summary: _s(m['summary']),
    stops: _maps(m['stops']).map(RouteStop.fromJson).toList(),
    days: _maps(m['days'])
        .map(
          (d) => DraftDay(
            n: _i(d['n']),
            dow: _s(d['dow']),
            num: _s(d['num']),
            label: _s(d['label']),
            place: _s(d['place']),
            last: _b(d['last']),
            items: _maps(d['items']).map(DraftItem.fromJson).toList(),
            country: _s(d['country']),
            overnight: _s(d['overnight']),
            home: _b(d['home']),
            trips: _trips(d['trips']),
          ),
        )
        .toList(),
  );
}

/// One leg read from a booking, or typed in.
class FlightLeg {
  FlightLeg({
    this.from = '',
    this.to = '',
    this.date = '',
    this.depart = '',
    this.arrive = '',
    this.carrier = '',
    this.number = '',
  });
  String from;
  String to;

  /// yyyy-mm-dd, or empty.
  String date;
  String depart;
  String arrive;
  String carrier;
  String number;

  static FlightLeg? fromJson(Object? json) {
    if (json is! Map) return null;
    final m = json.cast<String, dynamic>();
    return FlightLeg(
      from: _s(m['from']),
      to: _s(m['to']),
      date: _s(m['date']),
      depart: _s(m['depart']),
      arrive: _s(m['arrive']),
      carrier: _s(m['carrier']),
      number: _s(m['number']),
    );
  }
}

/// What the API found in a pasted email or a ticket file.
class ReadBooking {
  const ReadBooking({
    required this.byAi,
    required this.reference,
    this.out,
    this.home,
    this.stayName = '',
    this.address = '',
    this.checkIn = '',
    this.checkOut = '',
  });
  final bool byAi;
  final String reference;
  final FlightLeg? out;
  final FlightLeg? home;
  final String stayName;
  final String address;
  final String checkIn;
  final String checkOut;

  bool get empty =>
      reference.isEmpty && out == null && home == null && stayName.isEmpty;

  factory ReadBooking.fromJson(Map<String, dynamic> m) {
    final b = m['booking'] is Map
        ? (m['booking'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    return ReadBooking(
      byAi: _s(m['source']) == 'ai',
      reference: _s(b['reference']),
      out: FlightLeg.fromJson(b['out']),
      home: FlightLeg.fromJson(b['home']),
      stayName: _s(b['name']),
      address: _s(b['address']),
      checkIn: _s(b['checkIn']),
      checkOut: _s(b['checkOut']),
    );
  }
}

/// Where to look for the flights of a trip, with the route filled in.
class FlightSearch {
  const FlightSearch({
    required this.from,
    required this.to,
    required this.back,
    required this.links,
  });
  final String from;
  final String to;
  final String back;
  final List<BookingLink> links;

  factory FlightSearch.fromJson(Map<String, dynamic> m) => FlightSearch(
    from: _s(m['from']),
    to: _s(m['to']),
    back: _s(m['back']),
    links: BookingLink.list(m['links']),
  );
}

/// Something the trip still needs.
/// Lines for the journal, to read and change before they are kept.
class JournalDraft {
  const JournalDraft({
    required this.source,
    this.days = const [],
    this.empty = const [],
  });

  /// `ai`, `builtin` when Niya is away, or `none`.
  final String source;
  final List<({int n, String line})> days;

  /// Days with nothing on them to write about.
  final List<int> empty;

  factory JournalDraft.fromJson(Map<String, dynamic> m) => JournalDraft(
    source: _s(m['source']),
    days: [
      for (final d in _maps(m['days'])) (n: _i(d['n']), line: _s(d['line'])),
    ],
    empty: [for (final n in m['empty'] as List? ?? const []) _i(n)],
  );
}

class PlanTodo {
  const PlanTodo({
    required this.kind,
    required this.place,
    required this.from,
    required this.day,
    required this.nights,
    this.leg = '',
    this.mode = '',
    this.modes = const [],
    this.country = '',
    this.overnight = false,
    this.nightBefore = false,
    this.bookAt = const [],
  });
  final String country;

  /// A journey through the night.
  final bool overnight;

  /// They land long before check-in and want the room from the night before.
  final bool nightBefore;

  /// Flights from one country to the next.
  final List<BookingLink> bookAt;

  /// `there` or `home` for the journey from home and back, how they want to
  /// go when they know, and every way there is.
  final String leg;
  final String mode;
  final List<String> modes;

  /// More than a flight is possible: a trip inside India.
  bool get byLand => modes.length > 1;

  /// Which icon goes with it.
  String get mark => !byLand || mode == 'Flight'
      ? kind
      : mode == 'Train'
      ? 'Train'
      : 'Commute';

  /// Flight, Stay or Move.
  final String kind;
  final String place;
  final String from;
  final int day;
  final int nights;

  /// "3 nights from Day 2, plus the night before".
  String nightsFrom(Answers answers) => [
    '$nights ${nights == 1 ? 'night' : 'nights'} from ${answers.dayLabel(day)}',
    if (nightBefore) 'plus the night before',
  ].join(', ');

  factory PlanTodo.fromJson(Map<String, dynamic> m) => PlanTodo(
    kind: _s(m['kind']),
    place: _s(m['place']),
    from: _s(m['from']),
    day: _i(m['day']),
    nights: _i(m['nights']),
    leg: _s(m['leg']),
    mode: _s(m['mode']),
    modes: _strings(m['modes']),
    country: _s(m['country']),
    overnight: _b(m['overnight']),
    nightBefore: _b(m['nightBefore']),
    bookAt: BookingLink.list(m['bookAt']),
  );
}

class CommuteOption {
  const CommuteOption({
    required this.mode,
    required this.kind,
    required this.title,
    required this.sub,
    required this.url,
    this.cost = '',
    this.costFrom = '',
    this.tip = '',
  });
  final String mode;
  final String kind;
  final String title;
  final String sub;
  final String url;

  /// "₹65 to ₹80" for the whole car. Empty: nobody sets that fare.
  final String cost;

  /// "the official fares in Goa": what [cost] is worked out from.
  final String costFrom;

  /// What to do about the price without a [cost], or whose car it is.
  final String tip;

  static List<CommuteOption> list(dynamic value) => [
    for (final o in _maps(value))
      CommuteOption(
        mode: _s(o['mode']),
        kind: _s(o['kind']),
        title: _s(o['title']),
        sub: _s(o['sub']),
        url: _s(o['url']),
        cost: _s(o['cost']),
        costFrom: _s(o['costFrom']),
        tip: _s(o['tip']),
      ),
  ];
}

/// How to get from one item of a day to the next one on the map.
class Hop {
  const Hop({required this.from, required this.to, required this.options});

  /// Item ids.
  final String from;
  final String to;

  /// What most people would do comes first.
  final List<CommuteOption> options;
}

/// Where a day starts or ends: the stay, and how to get from it to the first
/// place, or back to it from the last one.
class DayEnd {
  const DayEnd({
    required this.title,
    required this.itemId,
    this.placeId = '',
    this.options = const [],
  });
  final String title;

  /// The stay on the plan.
  final String itemId;

  /// The item it leads to or comes from. Empty: they travel on.
  final String placeId;

  /// Empty when one of the two is not on the map.
  final List<CommuteOption> options;

  static DayEnd? maybe(dynamic m) => m is Map && _s(m['title']).isNotEmpty
      ? DayEnd(
          title: _s(m['title']),
          itemId: _s(m['itemId']),
          placeId: _s(m['placeId']),
          options: CommuteOption.list(m['options']),
        )
      : null;
}

/// The stay they leave for good on a day.
class CheckOut {
  const CheckOut({required this.itemId, required this.title, this.time = ''});
  final String itemId;
  final String title;

  /// HH:MM, or empty when they have not said.
  final String time;

  static CheckOut? maybe(dynamic m) => m is Map && _s(m['title']).isNotEmpty
      ? CheckOut(
          itemId: _s(m['itemId']),
          title: _s(m['title']),
          time: _s(m['time']),
        )
      : null;
}

/// Ways to get from one place to the next on a day.
class CommuteGroup {
  const CommuteGroup({
    required this.from,
    required this.to,
    required this.options,
  });
  final String from;
  final String to;
  final List<CommuteOption> options;

  factory CommuteGroup.fromJson(Map<String, dynamic> m) => CommuteGroup(
    from: _s(m['from']),
    to: _s(m['to']),
    options: CommuteOption.list(m['options']),
  );
}

class Bookings {
  const Bookings({
    required this.total,
    required this.done,
    required this.spent,
    required this.pct,
    required this.text,
  });
  final int total;
  final int done;
  final double spent;
  final int pct;
  final String text;

  factory Bookings.fromJson(Object? json) {
    final m = json is Map
        ? json.cast<String, dynamic>()
        : const <String, dynamic>{};
    return Bookings(
      total: _i(m['total']),
      done: _i(m['done']),
      spent: _d(m['spent']),
      pct: _i(m['pct']),
      text: _s(m['text']),
    );
  }
}

class PlanSummary {
  const PlanSummary({
    required this.id,
    required this.title,
    required this.destination,
    required this.cover,
    required this.mode,
    required this.startDate,
    required this.endDate,
    required this.nights,
    required this.travellers,
    required this.places,
    required this.dateRange,
    required this.daysToGo,
    required this.bookings,
    this.flexible = false,
    this.month = '',
    this.share = const TripShare(),
    this.countries = const [],
    this.homeCountries = const [],
    this.startedAt = '',
    this.endedAt = '',
    this.buildsTrip = '',
    this.raw = const {},
  });

  /// The creator's trip these days are for. Empty: a trip to take.
  final String buildsTrip;

  /// What the server sent.
  final Map<String, dynamic> raw;

  /// When somebody started it, and when the last day was closed.
  final String startedAt;
  final String endedAt;

  /// In the order they are visited.
  final List<String> countries;

  /// The same without regions: India for a trip to Kerala.
  final List<String> homeCountries;

  /// Whether it goes to [country], or to a part of it.
  bool goesTo(String country) {
    final wanted = country.trim().toLowerCase();
    return wanted.isNotEmpty &&
        [
          ...homeCountries,
          ...countries,
          destination,
        ].any((c) => c.trim().toLowerCase() == wanted);
  }

  /// "Korea, Hong Kong and Macao".
  String get where => countries.isEmpty ? destination : joinNames(countries);

  final TripShare share;

  /// Only the month is known; the days have numbers instead of dates.
  final bool flexible;
  final String month;
  final String id;
  final String title;
  final String destination;
  final String cover;
  final String mode;
  final String startDate;
  final String endDate;
  final int nights;
  final int travellers;
  final List<String> places;
  final String dateRange;
  final int daysToGo;
  final Bookings bookings;

  /// Its days, with the one they only get home on.
  int get dayCount {
    final first = DateTime.tryParse(startDate);
    final last = DateTime.tryParse(endDate);
    if (flexible || first == null || last == null) return nights + 1;
    return DateTime.utc(
          last.year,
          last.month,
          last.day,
        ).difference(DateTime.utc(first.year, first.month, first.day)).inDays +
        1;
  }

  /// How many days in [now] is, by the phone's clock: it follows the traveller
  /// to where they are. 0 is the day before, null without dates.
  int? dayAt(DateTime now) {
    final first = DateTime.tryParse(startDate);
    if (flexible || first == null) return null;
    return DateTime.utc(
          now.year,
          now.month,
          now.day,
        ).difference(DateTime.utc(first.year, first.month, first.day)).inDays +
        1;
  }

  bool get ended => endedAt.isNotEmpty;

  /// A completed trip: nothing to book or prepare, only to look back on.
  bool isOver([DateTime? now]) {
    if (buildsTrip.isNotEmpty) return false;
    final at = dayAt(now ?? DateTime.now());
    return ended || (at != null && at > dayCount && !isLive(now));
  }

  /// Its first day has come: there is something to put in the journal.
  bool hasBegun([DateTime? now]) => (dayAt(now ?? DateTime.now()) ?? 0) >= 1;

  /// Started and not finished. A forgotten last day can be closed for two days
  /// more, then the trip is simply over.
  bool isLive([DateTime? now]) {
    final at = dayAt(now ?? DateTime.now());
    return startedAt.isNotEmpty && !ended && at != null && at <= dayCount + 2;
  }

  /// From the day before it begins until its last day.
  bool canStart([DateTime? now]) {
    final at = dayAt(now ?? DateTime.now());
    return startedAt.isEmpty &&
        share.role != 'viewer' &&
        at != null &&
        at >= 0 &&
        at <= dayCount;
  }

  /// Still to come, or going on right now.
  bool isCurrent([DateTime? now]) {
    if (ended) return false;
    final at = dayAt(now ?? DateTime.now());
    return daysToGo >= 0 || isLive(now) || (at != null && at <= dayCount);
  }

  /// Belongs with the past trips in a list.
  bool isPast([DateTime? now]) => buildsTrip.isEmpty && !isCurrent(now);

  String get countdown => buildsTrip.isNotEmpty
      // A trip a creator writes never starts or ends.
      ? month
      : isOver()
      ? 'Finished'
      : daysToGo <= 0 && !flexible && isCurrent()
      ? switch (dayAt(DateTime.now()) ?? 1) {
          < 1 => 'Tomorrow',
          final n when n > dayCount => 'Last day to close',
          final n => 'Day $n of $dayCount',
        }
      : flexible && daysToGo >= 0
      ? month
      : daysToGo > 1
      ? '$daysToGo days to go'
      : daysToGo == 1
      ? 'Tomorrow'
      : daysToGo == 0
      ? 'Today'
      : 'Past trip';

  String get modeTag => switch (mode) {
    'self' => 'Planning',
    'ai' => 'Planned with Niya',
    _ => 'From a creator plan',
  };

  factory PlanSummary.fromJson(Map<String, dynamic> m) => PlanSummary(
    raw: m,
    id: _s(m['id']),
    title: _s(m['title']),
    destination: _s(m['destination']),
    cover: _s(m['cover']),
    mode: _s(m['mode']),
    startDate: _s(m['startDate']),
    endDate: _s(m['endDate']),
    nights: _i(m['nights']),
    travellers: _i(m['travellers']),
    places: _strings(m['places']),
    dateRange: _s(m['dateRange']),
    daysToGo: _i(m['daysToGo']),
    bookings: Bookings.fromJson(m['bookings']),
    flexible: _s(m['dateMode']) == 'flexible',
    month: _s(m['month']),
    share: TripShare.fromJson(m['share']),
    countries: _strings(m['countries']),
    homeCountries: _strings(m['homeCountries']),
    startedAt: _s((m['progress'] as Map?)?['startedAt']),
    endedAt: _s((m['progress'] as Map?)?['endedAt']),
    buildsTrip: _s(m['buildsTripId']),
  );
}

/// A partner that sells this: flights, stays, activities, an eSIM. The API
/// builds the address when it is tapped, so [go] is only sent back as it came.
class BookingLink {
  const BookingLink({
    required this.partner,
    required this.note,
    required this.go,
    this.affiliate = false,
    this.card = '',
  });
  final String partner;
  final String note;
  final Map<String, dynamic> go;

  /// Our page with the partner's own card for this: today's price and dates.
  /// Empty when there is none.
  final String card;

  /// Travelhues earns when someone books through it, so it has to say so.
  final bool affiliate;

  static List<BookingLink> list(dynamic raw) => [
    for (final m in _maps(raw))
      if (m['go'] is Map)
        BookingLink(
          partner: _s(m['partner']),
          note: _s(m['note']),
          go: (m['go'] as Map).cast<String, dynamic>(),
          affiliate: m['affiliate'] == true,
          card: _s(m['card']),
        ),
  ];
}

/// A tour with the partner's own price for it.
class Deal {
  const Deal({
    required this.title,
    required this.price,
    required this.link,
    this.photo = '',
    this.priceBefore = 0,
    this.currency = 'INR',
    this.rating,
    this.ratingCount = 0,
    this.duration = '',
  });
  final String title;
  final String photo;

  /// The lowest, for one person.
  final double price;

  /// Before a discount. 0 when there is none.
  final double priceBefore;
  final String currency;
  final double? rating;
  final int ratingCount;
  final String duration;
  final BookingLink link;

  int get percentOff =>
      priceBefore > price ? ((1 - price / priceBefore) * 100).floor() : 0;

  /// "4.6 (606) · 7 hours"
  String get facts => [
    if (rating != null) ratingWords(rating!, ratingCount),
    if (duration.isNotEmpty) duration,
  ].join(' · ');
}

/// Priced tours for what is on screen, all from one partner.
class Deals {
  const Deals({this.items = const [], this.partner = ''});
  final String partner;
  final List<Deal> items;

  factory Deals.fromJson(Map<String, dynamic> m) {
    final partner = _s(m['partner']);
    return Deals(
      partner: partner,
      items: [
        for (final row in _maps(m['items']))
          if (_s(row['title']).isNotEmpty &&
              _d(row['price']) > 0 &&
              row['go'] is Map)
            Deal(
              title: _s(row['title']),
              photo: _s(row['photo']),
              price: _d(row['price']),
              priceBefore: _d(row['priceBefore']),
              currency: _s(row['currency']),
              rating: row['rating'] is num ? _d(row['rating']) : null,
              ratingCount: _i(row['ratingCount']),
              duration: _s(row['duration']),
              link: BookingLink(
                partner: partner,
                note: 'Dates, details and booking',
                go: (row['go'] as Map).cast<String, dynamic>(),
                affiliate: m['affiliate'] == true,
              ),
            ),
      ],
    );
  }
}

/// "4.6 (1.2k)"
String ratingWords(double rating, int count) =>
    '${rating.toStringAsFixed(1)} (${count < 1000 ? count : '${(count / 1000).toStringAsFixed(count < 10000 ? 1 : 0)}k'})';

/// Something to do in a place, before there is a trip.
class ThingToDo {
  const ThingToDo({
    required this.place,
    required this.title,
    required this.bookAt,
  });
  final String place;
  final String title;
  final List<BookingLink> bookAt;

  factory ThingToDo.fromJson(Map<String, dynamic> m) => ThingToDo(
    place: _s(m['place']),
    title: _s(m['title']),
    bookAt: BookingLink.list(m['bookAt']),
  );
}

/// What to look for around what is on screen.
@immutable
class NearbyAsk {
  const NearbyAsk({
    required this.want,
    required this.destination,
    required this.place,
    this.name = '',
    this.placeId = '',
    this.lat,
    this.lng,
    this.start = '',
    this.end = '',
    this.adults = 0,
    this.children = 0,
    this.infants = 0,
  });

  /// `stay`, `do` or `eat`.
  final String want;
  final String destination;
  final String place;

  /// The one thing they are looking at, with its spot on the map if we know it.
  final String name;
  final String placeId;
  final double? lat;
  final double? lng;
  final String start;
  final String end;
  final int adults;
  final int children;
  final int infants;

  bool get stays => want == 'stay';
  bool get food => want == 'eat';
  bool get around => lat != null && lng != null;

  /// For a trip: its people and, for a stay, the nights.
  factory NearbyAsk.of(
    PlanView plan,
    String want,
    String place, {
    PlanItem? item,
    int? day,
    int nights = 0,
  }) {
    final from = day == null || nights < 1 ? null : plan.answers.dateOf(day);
    final to = from == null ? null : plan.answers.dateOf(day! + nights);
    return NearbyAsk(
      want: want,
      destination: plan.countryOf(place),
      place: place,
      name: item?.title ?? '',
      placeId: item?.place?.placeId ?? '',
      lat: item?.place?.lat,
      lng: item?.place?.lng,
      start: from == null ? '' : ymd(from),
      end: to == null ? '' : ymd(to),
      adults: want == 'stay' ? plan.answers.adults : 0,
      children: want == 'stay' ? plan.answers.children : 0,
      infants: want == 'stay' ? plan.answers.infants : 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'want': want,
    'destination': destination,
    'place': place,
    if (name.isNotEmpty) 'name': name,
    if (placeId.isNotEmpty) 'placeId': placeId,
    if (around) ...{'lat': lat, 'lng': lng},
    if (start.isNotEmpty) ...{'start': start, 'end': end},
    if (adults > 0) ...{
      'adults': adults,
      'children': children,
      'infants': infants,
    },
  };

  @override
  bool operator ==(Object other) =>
      other is NearbyAsk && mapEquals(other.toJson(), toJson());

  @override
  int get hashCode => Object.hash(want, destination, place, name, start, end);
}

/// A real place to book, from Google, with the partners that sell it.
class NearbyPlace {
  const NearbyPlace({
    required this.name,
    required this.bookAt,
    this.placeId = '',
    this.address = '',
    this.lat,
    this.lng,
    this.rating,
    this.ratingCount = 0,
    this.mapsUrl = '',
    this.photoName = '',
    this.photoBy = '',
    this.photoByUrl = '',
    this.distanceM,
  });
  final String placeId;
  final String name;
  final String address;
  final double? lat;
  final double? lng;
  final double? rating;
  final int ratingCount;
  final String mapsUrl;
  final String photoName;
  final String photoBy;
  final String photoByUrl;

  /// From what they are looking at. Null when we only know the town.
  final int? distanceM;
  final List<BookingLink> bookAt;

  String photo(int width) => photoName.isEmpty
      ? ''
      : '/places/photo?name=${Uri.encodeQueryComponent(photoName)}&w=$width';

  /// "4.6 (1.2k) · 800 m away"
  String get facts => [
    if (rating != null) ratingWords(rating!, ratingCount),
    if (distanceM != null) distanceWords,
  ].join(' · ');

  String get distanceWords => distanceM! < 1000
      ? '${(distanceM! / 50).ceil() * 50} m away'
      : '${(distanceM! / 1000).toStringAsFixed(1)} km away';

  factory NearbyPlace.fromJson(Map<String, dynamic> m) => NearbyPlace(
    placeId: _s(m['placeId']),
    name: _s(m['name']),
    address: _s(m['address']),
    lat: (m['lat'] as num?)?.toDouble(),
    lng: (m['lng'] as num?)?.toDouble(),
    rating: (m['rating'] as num?)?.toDouble(),
    ratingCount: _i(m['ratingCount']),
    mapsUrl: _s(m['mapsUrl']),
    photoName: _s(m['photoName']),
    photoBy: _s(m['photoBy']),
    photoByUrl: _s(m['photoByUrl']),
    distanceM: (m['distanceM'] as num?)?.toInt(),
    bookAt: BookingLink.list(m['bookAt']),
  );
}

class NearbyPlaces {
  const NearbyPlaces({
    this.items = const [],
    this.similar = false,
    this.fromGoogle = false,
  });
  final List<NearbyPlace> items;

  /// The same kind of stay as the one on screen.
  final bool similar;
  final bool fromGoogle;

  /// [sold]: only what a partner sells. Nobody sells a table at a food stall.
  factory NearbyPlaces.fromJson(Map<String, dynamic> m, {bool sold = true}) =>
      NearbyPlaces(
        similar: m['similar'] == true,
        fromGoogle: m['source'] == 'google',
        items: [
          for (final row in _maps(m['items']))
            if (_s(row['name']).isNotEmpty) NearbyPlace.fromJson(row),
        ].where((p) => !sold || p.bookAt.isNotEmpty).toList(),
      );
}

/// A line that is only a link, such as a creator's reel, in words.
String shownTitle(String title) {
  final link = title.startsWith('http') ? Uri.tryParse(title) : null;
  if (link == null || link.host.isEmpty) return title;
  final host = link.host.replaceFirst('www.', '');
  return host.endsWith('instagram.com')
      ? 'Reel on Instagram'
      : host.endsWith('youtube.com') || host == 'youtu.be'
      ? 'Video on YouTube'
      : 'Link to $host';
}

class PlanItem {
  const PlanItem({
    required this.id,
    required this.day,
    required this.time,
    required this.kind,
    required this.title,
    required this.sub,
    required this.price,
    required this.booking,
    required this.partner,
    required this.confirmation,
    required this.source,
    this.note = '',
    this.place,
    this.files = const [],
    this.savedLinks = const [],
    this.nights = 0,
    this.url = '',
    this.addedBy = '',
    this.bookAt = const [],
    this.guide,
    this.ride,
    this.leaves,
    this.lands,
    this.leg = '',
    this.mode = '',
    this.ways = const [],
    this.mapUrl = '',
    this.landsAfter = 0,
    this.visit = '',
    this.from = '',
    this.to = '',
    this.carrier = '',
    this.number = '',
    this.arrive = '',
    this.checkOut = '',
    this.back = false,
    this.photos = const [],
    this.bookUrl = '',
    this.by = '',
    this.creatorLink,
  });

  /// The creator's own pictures, on a trip they build or one made from it.
  final List<String> photos;

  /// Their own link, while they build. Travellers get [creatorLink].
  final String bookUrl;

  /// Whose [photos] they are. Empty while building.
  final String by;
  final CreatorLink? creatorLink;

  /// Stays: when they leave, HH:MM. [time] is the check-in.
  final String checkOut;

  /// What its mark shows: the way back to the stay is about the stay.
  String get mark => back
      ? 'Stay'
      : kind == 'Commute'
      ? (_ways.firstMatch(title)?.group(1) ?? kind)
      : kind;

  /// The ways of "Getting there" say how in their title.
  static final _ways = RegExp(r'^(Taxi|Tuk tuk|Walk|Metro|Train|Bus)\b.* to ');

  /// A ride back to the stay, at the end of a day or in the middle of it.
  final bool back;

  /// Journeys: airport or town, who runs it, its number and when it gets in.
  final String from;
  final String to;
  final String carrier;
  final String number;
  final String arrive;

  /// During the trip: `visited`, `skipped`, or empty.
  final String visit;

  /// Something people go to: ticked, skipped or moved when a day is closed.
  bool get isPlace => const {'Activity', 'Food', 'Sight'}.contains(kind);

  /// How many days after its own day a journey arrives.
  final int landsAfter;

  /// `there` or `home`: the journey from home or back, with the way picked,
  /// the others, and its route on Google Maps until it is booked.
  final String leg;
  final String mode;
  final List<TravelWay> ways;
  final String mapUrl;

  /// Flights: how to get to the airport. Null for people who only look.
  final AirportRide? ride;

  /// Flights: both airports, when we know them.
  final AirportStop? leaves;
  final AirportStop? lands;

  /// Partners to book it with. Empty once booked, and for things nobody books.
  final List<BookingLink> bookAt;

  /// What to expect there, saved with the trip. Null: not written yet.
  final PlaceGuide? guide;

  /// First name, or "You". Empty when nobody else is on the trip.
  final String addedBy;

  /// Stays: how many nights from its day.
  final int nights;

  /// Where to book it, when it was picked from a partner list.
  final String url;
  final String id;
  final int day;
  final String time;
  final String kind;
  final String title;
  final String sub;
  final double price;
  final String booking;
  final String partner;
  final String confirmation;
  final String source;

  /// The traveler's own booking notes (seat, room, pickup time).
  final String note;

  /// The Google place, when the item came from a place search.
  final PlacePin? place;

  /// Tickets, vouchers and confirmations attached to this item.
  final List<PlanFile> files;
  final List<SavedLink> savedLinks;

  bool get bookable => booking != 'none';
  bool get done => booking == 'booked' || booking == 'attached';

  factory PlanItem.fromJson(Map<String, dynamic> m) => PlanItem(
    id: _s(m['id']),
    day: _i(m['day']),
    time: _s(m['time']),
    kind: _s(m['kind']),
    title: _s(m['title']),
    sub: _s(m['sub']),
    price: _d(m['price']),
    booking: _s(m['booking']),
    partner: _s(m['partner']),
    confirmation: _s(m['confirmation']),
    source: _s(m['source']),
    note: _s(m['note']),
    place: m['place'] is Map
        ? PlacePin.fromJson((m['place'] as Map).cast<String, dynamic>())
        : null,
    files: PlanFile.list(m['files']),
    savedLinks: SavedLink.list(m['savedLinks']),
    nights: _i((m['details'] as Map?)?['nights']),
    url: _s((m['details'] as Map?)?['url']),
    addedBy: _s(m['addedBy']),
    bookAt: BookingLink.list(m['bookAt']),
    guide: PlaceGuide.maybe((m['details'] as Map?)?['guide']),
    ride: m['ride'] is Map<String, dynamic>
        ? AirportRide.fromJson(m['ride'] as Map<String, dynamic>)
        : null,
    leaves: AirportStop.maybe(m['leaves']),
    lands: AirportStop.maybe(m['lands']),
    leg: _s((m['details'] as Map?)?['leg']),
    from: _s((m['details'] as Map?)?['from']),
    to: _s((m['details'] as Map?)?['to']),
    carrier: _s((m['details'] as Map?)?['carrier']),
    number: _s((m['details'] as Map?)?['number']),
    arrive: _s((m['details'] as Map?)?['arrive']),
    checkOut: _s((m['details'] as Map?)?['checkOut']),
    back: _b((m['details'] as Map?)?['back']),
    photos: _strings((m['details'] as Map?)?['photos']),
    bookUrl: _s((m['details'] as Map?)?['bookUrl']),
    by: _s((m['details'] as Map?)?['by']),
    creatorLink: CreatorLink.maybe(m['creatorLink']),
    mode: _s((m['details'] as Map?)?['mode']),
    ways: TravelWay.list((m['details'] as Map?)?['ways']),
    mapUrl: _s(m['mapUrl']),
    landsAfter: _i(m['landsAfter']),
    visit: _s(m['visit']),
  );
}

/// Getting to the airport a flight leaves from.
class AirportRide {
  const AirportRide({
    required this.code,
    required this.name,
    this.sure = true,
    this.hoursBefore = 3,
    this.beThereBy = '',
    this.dayBefore = false,
    this.url = '',
    this.itemId = '',
    this.bookAt = const [],
    this.startKind = '',
    this.startTitle = '',
    this.options = const [],
  });
  final String code;
  final String name;

  /// Where they set out from: `home`, `stay`, `place`, or empty when they are
  /// on the way already. Home has no name: that stays private.
  final String startKind;
  final String startTitle;
  bool get fromHome => startKind == 'home';

  /// The ways from there. Empty: Google Maps has to say how long it takes.
  final List<CommuteOption> options;

  /// False: the airport is our guess, so the ticket has the last word.
  final bool sure;
  final int hoursBefore;

  /// HH:MM, or empty when the flight has no time.
  final String beThereBy;

  /// Early flights: [beThereBy] is on the evening before.
  final bool dayBefore;

  /// The way there in Google Maps.
  final String url;

  /// The ride on the plan. Empty: none yet.
  final String itemId;
  final List<BookingLink> bookAt;

  factory AirportRide.fromJson(Map<String, dynamic> m) {
    final airport = m['airport'] as Map? ?? const {};
    return AirportRide(
      code: _s(airport['code']),
      name: _s(airport['name']),
      sure: _b(m['sure']),
      hoursBefore: _i(m['hoursBefore']),
      beThereBy: _s(m['beThereBy']),
      dayBefore: _b(m['dayBefore']),
      url: _s(m['url']),
      itemId: _s(m['itemId']),
      bookAt: BookingLink.list(m['bookAt']),
      startKind: _s((m['start'] as Map?)?['kind']),
      startTitle: _s((m['start'] as Map?)?['title']),
      options: CommuteOption.list(m['options']),
    );
  }
}

/// An airport as a stop of the day.
class AirportStop {
  const AirportStop({
    required this.code,
    required this.name,
    this.time = '',
    this.through = false,
  });
  final String code;

  /// "Bengaluru airport".
  final String name;

  /// When they land, HH:MM. Empty: not known.
  final String time;

  /// They landed here a moment ago and fly on.
  final bool through;

  static AirportStop? maybe(Object? m) => m is Map && _s(m['name']).isNotEmpty
      ? AirportStop(
          code: _s(m['code']),
          name: _s(m['name']),
          time: _s(m['time']),
          through: _b(m['through']),
        )
      : null;
}

/// A Google place pinned to a plan item.
class PlacePin {
  const PlacePin({
    required this.placeId,
    required this.lat,
    required this.lng,
    required this.address,
    required this.mapsUrl,
    required this.photoName,
  });
  final String placeId;
  final double? lat;
  final double? lng;
  final String address;
  final String mapsUrl;
  final String photoName;

  bool get hasPoint => lat != null && lng != null;

  /// Opens the place in Google Maps: its own link, or a search by place id.
  String get openUrl => mapsUrl.isNotEmpty
      ? mapsUrl
      : 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(address)}&query_place_id=$placeId';

  factory PlacePin.fromJson(Map<String, dynamic> m) => PlacePin(
    placeId: _s(m['placeId']),
    lat: m['lat'] is num ? (m['lat'] as num).toDouble() : null,
    lng: m['lng'] is num ? (m['lng'] as num).toDouble() : null,
    address: _s(m['address']),
    mapsUrl: _s(m['mapsUrl']),
    photoName: _s(m['photoName']),
  );
}

/// A link kept instead of a file: a ticket, a policy, an e-visa page.
class SavedLink {
  const SavedLink({required this.id, required this.url, required this.label});
  final String id;
  final String url;
  final String label;

  String get site => (Uri.tryParse(url)?.host ?? '').replaceFirst('www.', '');

  static List<SavedLink> list(Object? v) => [
    for (final m in _maps(v))
      SavedLink(id: _s(m['id']), url: _s(m['url']), label: _s(m['label'])),
  ];
}

class PlanFile {
  const PlanFile({
    required this.id,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
  });
  final String id;
  final String fileName;
  final String mimeType;
  final int sizeBytes;

  bool get isPdf => mimeType == 'application/pdf';

  static List<PlanFile> list(Object? v) =>
      _maps(v).map(PlanFile.fromJson).toList();

  factory PlanFile.fromJson(Map<String, dynamic> m) => PlanFile(
    id: _s(m['id']),
    fileName: _s(m['fileName']),
    mimeType: _s(m['mimeType']),
    sizeBytes: _i(m['sizeBytes']),
  );
}

/// One result of a place search for a day of the plan.
class PlaceResult {
  const PlaceResult({
    required this.placeId,
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
    required this.rating,
    required this.ratingCount,
    required this.mapsUrl,
    required this.photoName,
    required this.kind,
  });
  final String placeId;
  final String name;
  final String address;
  final double? lat;
  final double? lng;
  final double? rating;
  final int? ratingCount;
  final String mapsUrl;
  final String photoName;
  final String kind;

  bool get fromGoogle => placeId.isNotEmpty && lat != null && lng != null;

  Map<String, dynamic> toPlace() => {
    'placeId': placeId,
    'lat': lat,
    'lng': lng,
    'address': address,
    'mapsUrl': mapsUrl,
    'photoName': photoName,
  };

  factory PlaceResult.fromJson(Map<String, dynamic> m) => PlaceResult(
    placeId: _s(m['placeId']),
    name: _s(m['name']),
    address: _s(m['address']),
    lat: m['lat'] is num ? (m['lat'] as num).toDouble() : null,
    lng: m['lng'] is num ? (m['lng'] as num).toDouble() : null,
    rating: m['rating'] is num ? (m['rating'] as num).toDouble() : null,
    ratingCount: m['ratingCount'] is num
        ? (m['ratingCount'] as num).toInt()
        : null,
    mapsUrl: _s(m['mapsUrl']),
    photoName: _s(m['photoName']),
    kind: _s(m['kind']).isEmpty ? 'Sight' : _s(m['kind']),
  );
}

class PlaceSearchResult {
  const PlaceSearchResult({
    required this.place,
    required this.fromGoogle,
    required this.results,
    this.bookAt = const [],
  });

  /// Things to do: the same words on the pages of our partners.
  final List<BookingLink> bookAt;
  final String place;
  final bool fromGoogle;
  final List<PlaceResult> results;

  factory PlaceSearchResult.fromJson(Map<String, dynamic> m) =>
      PlaceSearchResult(
        place: _s(m['place']),
        fromGoogle: _s(m['source']) == 'google',
        results: _maps(m['results']).map(PlaceResult.fromJson).toList(),
        bookAt: BookingLink.list(m['bookAt']),
      );
}

class EntryLink {
  const EntryLink(this.label, this.url);
  final String label;
  final String url;
  static List<EntryLink> list(Object? v) =>
      _maps(v).map((m) => EntryLink(_s(m['label']), _s(m['url']))).toList();
}

/// Visa and entry rules for a destination and passport.
class EntryInfo {
  const EntryInfo({
    required this.countryName,
    required this.passport,
    required this.passportAssumed,
    required this.headline,
    required this.summary,
    required this.specific,
    required this.checkedOn,
    required this.sources,
    this.rules = const [],
    this.code = '',
    this.visits = const [],
  });

  /// As on its lines of the list. One for the whole Schengen area.
  final String code;

  /// "5 May to 9 May", for every time they enter.
  final List<String> visits;
  final String countryName;
  final String passport;
  final bool passportAssumed;
  final String headline;
  final String summary;
  final bool specific;
  final String checkedOn;
  final List<EntryLink> sources;
  final List<PlanCheck> rules;

  factory EntryInfo.fromJson(Map<String, dynamic> m) => EntryInfo(
    countryName: _s(m['countryName']),
    passport: _s(m['passport']),
    passportAssumed: _b(m['passportAssumed']),
    headline: _s(m['headline']),
    summary: _s(m['summary']),
    specific: _b(m['specific']),
    checkedOn: _s(m['checkedOn']),
    sources: EntryLink.list(m['sources']),
    rules: _maps(m['rules']).map(PlanCheck.fromJson).toList(),
    code: _s(m['code']),
    visits: [for (final v in _maps(m['visits'])) _s(v['label'])],
  );
}

/// A flight, train or night bus they leave with after midnight. It is on the
/// next day by its date, but it takes the place of a hotel this night.
typedef NightLeave = ({String itemId, String kind, String title, String time});

class PlanDay {
  const PlanDay({
    required this.n,
    required this.date,
    required this.dow,
    required this.num,
    required this.label,
    required this.place,
    required this.stay,
    required this.last,
    required this.items,
    this.hops = const [],
    this.country = '',
    this.overnight = '',
    this.home = false,
    this.trips = const [],
    this.arrivals = const [],
    this.closedAt = '',
    this.line = '',
    this.start,
    this.end,
    this.checkOut,
    this.title = '',
    this.homeward = false,
    this.woke = '',
    this.sleeps = '',
    this.leaves,
  });

  /// The last day, with nothing but a way home before 05:00 on it.
  bool get onlyLeaves =>
      last &&
      items.any(
        (i) =>
            const {'Flight', 'Train', 'Ferry'}.contains(i.kind) &&
            i.time.isNotEmpty &&
            i.time.compareTo('05:00') < 0,
      ) &&
      !items.any(
        (i) => const {'Sight', 'Activity', 'Food', 'Stay'}.contains(i.kind),
      );

  /// What they leave with in the night after this day.
  final NightLeave? leaves;

  /// They only get home: the trip itself ended the evening before.
  final bool homeward;

  /// The names of the stay they wake up in and the one they sleep in.
  final String woke;
  final String sleeps;

  /// Where a ride back at [at] goes. On a day that changes stays that is the
  /// old one until they check in at the new one.
  String stayAt(int at) {
    if (woke.isEmpty || sleeps.isEmpty) return woke.isEmpty ? sleeps : woke;
    final checkIn = items.indexWhere((i) => i.kind == 'Stay');
    return checkIn >= at && woke != sleeps ? woke : sleeps;
  }

  /// Whether they can go back to their stay between two items.
  bool canGoBackAt(int at) {
    if (stayAt(at).isEmpty) return false;
    PlanItem? stop(Iterable<PlanItem> rows) =>
        rows.where((i) => i.kind != 'Note').firstOrNull;
    final before = stop(items.take(at).toList().reversed);
    final after = stop(items.skip(at));
    return before != null &&
        !before.back &&
        before.kind != 'Stay' &&
        before.kind != 'Flight' &&
        !(after?.back ?? false);
  }

  /// Whether the day ends with a journey away: a flight, or a ride to it.
  bool get endsAway =>
      items.any((i) => i.leg == 'home' || (last && i.kind == 'Flight'));

  /// What [hop] starts from, in words: a place, the stay, or an airport.
  String fromOf(Hop hop) {
    final i = items.where((i) => i.id == hop.from).firstOrNull;
    if (i == null) return '';
    if (i.back) return i.title.replaceFirst('Back to ', '');
    return i.kind == 'Flight' ? (i.lands?.name ?? i.title) : i.title;
  }

  /// The flight that landed this morning, when the day starts at its airport.
  bool get startsAtAirport =>
      start != null && arrivals.any((a) => a.itemId == start!.itemId);

  /// The name somebody gave the day. Empty: called after what is on it.
  final String title;

  /// The stay they wake up in, and the one they go back to. Null when there is
  /// none, or when the way back is on the plan already.
  final DayEnd? start;
  final DayEnd? end;

  /// The stay they leave for good today.
  final CheckOut? checkOut;

  /// Where the check-out goes among the items: after what has an earlier time,
  /// else after the last time they go back to it, else first.
  int get checkOutAt {
    final time = checkOut?.time ?? '';
    if (time.isEmpty) {
      final checkIn = items.indexWhere((i) => i.kind == 'Stay');
      final before = checkIn < 0 ? items : items.sublist(0, checkIn);
      return before.lastIndexWhere((i) => i.back) + 1;
    }
    return items.lastIndexWhere(
          (i) => i.time.isNotEmpty && i.time.compareTo(time) <= 0,
        ) +
        1;
  }

  /// When the day was closed, and what they wrote about it.
  final String closedAt;
  final String line;
  bool get closed => closedAt.isNotEmpty;
  final String country;

  /// Where they travel to that night. Empty: they sleep in [place].
  final String overnight;

  /// Day 1 of a trip that starts with a night journey: still at home.
  final bool home;

  /// Places visited from here without a night there.
  final List<DayTrip> trips;

  /// What arrives that morning, after a night on the way.
  /// [airport] is empty unless it is a flight whose airport we know.
  final List<
    ({String itemId, String kind, String title, String time, String airport})
  >
  arrivals;

  /// "Home", or "Kowloon, day trip to Taipa".
  String get where => home
      ? 'Home'
      : [
          place,
          if (trips.isNotEmpty)
            'day trip to ${joinNames([for (final t in trips) t.place])}',
        ].where((e) => e.isNotEmpty).join(', ');

  PlanDay withItems(List<PlanItem> items) => PlanDay(
    n: n,
    date: date,
    dow: dow,
    num: num,
    label: label,
    place: place,
    stay: stay,
    last: last,
    items: items,
    hops: hops,
    country: country,
    overnight: overnight,
    home: home,
    trips: trips,
    arrivals: arrivals,
    closedAt: closedAt,
    line: line,
    start: start,
    end: end,
    checkOut: checkOut,
    title: title,
    homeward: homeward,
    woke: woke,
    sleeps: sleeps,
    leaves: leaves,
  );
  final int n;
  final String date;
  final String dow;
  final String num;
  final String label;
  final String place;
  final String stay;
  final bool last;
  final List<PlanItem> items;

  /// The ways between its items, where the traveler has not added their own.
  final List<Hop> hops;

  /// "Wat Pho, Chinatown, Night market and 2 more". Empty: a free day.
  String get planned {
    final names = [
      for (final i in items)
        if (i.kind != 'Note') i.title,
    ];
    final more = names.length - 3;
    return '${names.take(3).join(', ')}${more > 0 ? ' and $more more' : ''}';
  }

  factory PlanDay.fromJson(Map<String, dynamic> m) => PlanDay(
    n: _i(m['n']),
    date: _s(m['date']),
    dow: _s(m['dow']),
    num: _s(m['num']),
    label: _s(m['label']),
    place: _s(m['place']),
    stay: _s(m['stay']),
    last: _b(m['last']),
    items: _maps(m['items']).map(PlanItem.fromJson).toList(),
    hops: [
      for (final h in _maps(m['hops']))
        if (CommuteOption.list(h['options']) case final ways
            when ways.isNotEmpty)
          Hop(from: _s(h['from']), to: _s(h['to']), options: ways),
    ],
    country: _s(m['country']),
    overnight: _s(m['overnight']),
    home: _b(m['home']),
    trips: _trips(m['trips']),
    closedAt: _s(m['closedAt']),
    line: _s(m['line']),
    start: DayEnd.maybe(m['start']),
    end: DayEnd.maybe(m['end']),
    checkOut: CheckOut.maybe(m['checkOut']),
    title: _s(m['title']),
    homeward: _b(m['homeward']),
    woke: _s(((m['stays'] as Map?)?['woke'] as Map?)?['title']),
    sleeps: _s(((m['stays'] as Map?)?['sleeps'] as Map?)?['title']),
    leaves: switch (m['leaves']) {
      final Map<dynamic, dynamic> l => (
        itemId: _s(l['itemId']),
        kind: _s(l['kind']),
        title: _s(l['title']),
        time: _s(l['time']),
      ),
      _ => null,
    },
    arrivals: [
      for (final a in _maps(m['arrivals']))
        (
          itemId: _s(a['itemId']),
          kind: _s(a['kind']),
          title: _s(a['title']),
          time: _s(a['time']),
          airport: _s(a['airport']),
        ),
    ],
  );
}

/// The page about a place of a trip: its own, that of its island, or that of
/// its country.
class StopPage {
  const StopPage({required this.id, required this.name, this.kind = 'place'});
  final String id;
  final String name;

  /// `place` or `country`, as in the path.
  final String kind;

  static StopPage? maybe(Object? v) => v is Map && _s(v['id']).isNotEmpty
      ? StopPage(
          id: _s(v['id']),
          name: _s(v['name']),
          kind: v['kind'] == 'country' ? 'country' : 'place',
        )
      : null;
}

class PlanStop {
  const PlanStop({
    required this.id,
    required this.position,
    required this.place,
    required this.nights,
    required this.stayName,
    required this.nightly,
    required this.booking,
    required this.itemId,
    this.lat,
    this.lng,
    this.country = '',
    this.overnight = false,
    this.early = '',
    this.dayTrip = false,
    this.day = 0,
    this.page,
  });
  final String country;

  /// Null: we have nothing written about it.
  final StopPage? page;

  /// They travel here through the night.
  final bool overnight;

  /// `before`, `bags` or empty. See [RouteStop.early].
  final String early;
  final bool dayTrip;

  /// The first day there.
  final int day;
  final String id;
  final int position;
  final String place;
  final int nights;
  final String stayName;
  final double nightly;
  final String booking;
  final String? itemId;

  /// Where the map opens for this place. Null when Google did not know it.
  final double? lat;
  final double? lng;

  factory PlanStop.fromJson(Map<String, dynamic> m) => PlanStop(
    id: _s(m['id']),
    position: _i(m['position']),
    place: _s(m['place']),
    nights: _i(m['nights']),
    stayName: _s(m['stayName']),
    nightly: _d(m['nightly']),
    booking: _s(m['booking']),
    itemId: m['itemId'] as String?,
    lat: m['lat'] is num ? (m['lat'] as num).toDouble() : null,
    lng: m['lng'] is num ? (m['lng'] as num).toDouble() : null,
    country: _s(m['country']),
    overnight: _b(m['overnight']),
    early: _s(m['early']),
    dayTrip: _b(m['dayTrip']),
    day: _i(m['day']),
    page: StopPage.maybe(m['page']),
  );
}

/// Something worth a tap: a night on the way means one hotel night less, and
/// landing at dawn means hours without a room.
class TripNudge {
  const TripNudge({
    required this.id,
    required this.stopId,
    required this.day,
    required this.title,
    required this.sub,
    required this.actions,
  });
  final String id;
  final String stopId;
  final int day;
  final String title;
  final String sub;

  /// What a button says, and what it changes about the stop.
  final List<({String label, Map<String, dynamic> body})> actions;

  factory TripNudge.fromJson(Map<String, dynamic> m) => TripNudge(
    id: _s(m['id']),
    stopId: _s(m['stopId']),
    day: _i(m['day']),
    title: _s(m['title']),
    sub: _s(m['sub']),
    actions: [
      for (final a in _maps(m['actions']))
        if (a['body'] is Map)
          (
            label: _s(a['label']),
            body: (a['body'] as Map).cast<String, dynamic>(),
          ),
    ],
  );
}

/// One way to settle a line, such as "Buy at the airport".
/// An app worth having in the country, with its page in each store. Empty: it
/// is not in that store.
typedef LocalApp = ({String name, String why, String android, String ios});
typedef CheckChoice = ({String key, String label, String sub});

/// One person's passport against the trip. The expiry date is empty for
/// people someone else added.
class PassportLine {
  const PassportLine({
    required this.id,
    required this.name,
    required this.mine,
    required this.state,
    this.expiry = '',
  });
  final String id;
  final String name;
  final bool mine;

  /// ok, renew or missing.
  final String state;
  final String expiry;
}

/// Everyone's passports for a trip.
class TripPassports {
  const TripPassports({
    required this.neededUntil,
    required this.people,
    required this.lines,
  });

  /// yyyy-mm-dd: six months after landing.
  final String neededUntil;

  /// How many people the trip is for.
  final int people;
  final List<PassportLine> lines;

  factory TripPassports.fromJson(Map<String, dynamic> m) => TripPassports(
    neededUntil: _s(m['neededUntil']),
    people: _i(m['people']),
    lines: [
      for (final p in _maps(m['lines']))
        PassportLine(
          id: _s(p['id']),
          name: _s(p['name']),
          mine: _b(p['mine']),
          state: _s(p['state']),
          expiry: _s(p['passportExpiry']),
        ),
    ],
  );
}

/// A visa someone holds. Never its number.
class HeldVisa {
  const HeldVisa({
    required this.country,
    required this.until,
    this.from = '',
    this.many = false,
  });

  /// Two letters, or EU for the Schengen area.
  final String country;

  /// The dates on it, yyyy-mm-dd. [from] can be empty.
  final String from;
  final String until;

  /// More than one entry.
  final bool many;

  bool activeOn(DateTime day) => until.compareTo(ymd(day)) >= 0;

  static List<HeldVisa> list(dynamic value) => [
    for (final v in _maps(value))
      HeldVisa(
        country: _s(v['country']),
        from: _s(v['validFrom']),
        until: _s(v['validUntil']),
        many: _s(v['entries']) == 'multiple',
      ),
  ];

  Map<String, dynamic> toJson() => {
    'country': country,
    'entries': many ? 'multiple' : 'single',
    'validFrom': from.isEmpty ? null : from,
    'validUntil': until,
  };
}

/// Everyone's visa for the country of a trip.
class TripVisas {
  const TripVisas({required this.country, required this.lines});
  final String country;

  /// Their state is ok, short (not every day of the trip) or none.
  final List<PassportLine> lines;

  factory TripVisas.fromJson(Map<String, dynamic> m) => TripVisas(
    country: _s(m['country']),
    lines: [
      for (final p in _maps(m['lines']))
        PassportLine(
          id: _s(p['id']),
          name: _s(p['name']),
          mine: _b(p['mine']),
          state: _s(p['state']),
          expiry: _s(p['validUntil']),
        ),
    ],
  );
}

/// Someone the traveler goes with, or the traveler. Never a passport number.
class TravelerProfile {
  const TravelerProfile({
    required this.id,
    required this.name,
    required this.passportCountry,
    this.passportExpiry = '',
    this.isMe = false,
    this.visas = const [],
  });
  final String id;
  final String name;
  final String passportCountry;

  /// yyyy-mm-dd, or empty.
  final String passportExpiry;
  final bool isMe;
  final List<HeldVisa> visas;

  TravelerProfile withVisas(List<HeldVisa> visas) => TravelerProfile(
    id: id,
    name: name,
    passportCountry: passportCountry,
    passportExpiry: passportExpiry,
    isMe: isMe,
    visas: visas,
  );

  factory TravelerProfile.fromJson(Map<String, dynamic> m) => TravelerProfile(
    id: _s(m['id']),
    name: _s(m['name']),
    passportCountry: _s(m['passportCountry']),
    passportExpiry: _s(m['passportExpiry']),
    isMe: _b(m['isMe']),
    visas: HeldVisa.list(m['visas']),
  );
}

class PlanCheck {
  const PlanCheck({
    required this.id,
    required this.title,
    required this.sub,
    required this.urgent,
    required this.done,
    this.steps = const [],
    this.links = const [],
    this.optional = false,
    this.opensOn = '',
    this.dueOn = '',
    this.partners = const [],
    this.partnersTitle = '',
    this.spending,
    this.auto = false,
    this.attach = '',
    this.choices = const [],
    this.choice = '',
    this.files = const [],
    this.savedLinks = const [],
    this.passports,
    this.visas,
    this.apps = const [],
    this._rule = '',
    this.name = '',
    this.country = '',
  });
  final String id;
  final String _rule;

  /// The kind of line, whatever its country: `visa` for `visa@HK` too.
  String get rule => _rule.isEmpty ? id : _rule;

  /// The title without its country, for under the name of that country.
  final String name;

  /// The [EntryInfo.code] it belongs to. Empty: the whole trip.
  final String country;

  /// What to download before going, on the apps line only.
  final List<LocalApp> apps;
  final String title;
  final String sub;
  final bool urgent;
  final bool done;
  final List<String> steps;
  final List<EntryLink> links;
  final bool optional;

  /// yyyy-mm-dd, or empty.
  final String opensOn;
  final String dueOn;

  /// Who sells what this line asks for.
  final List<BookingLink> partners;
  final String partnersTitle;

  /// Done because of what is on the trip: there is nothing to untick.
  final bool auto;

  /// What to keep with it, such as "Visa or e-visa". Empty: nothing.
  final String attach;
  final List<CheckChoice> choices;
  final String choice;
  final List<PlanFile> files;
  final List<SavedLink> savedLinks;

  /// On the passport line, for people who can change the trip.
  final TripPassports? passports;

  /// On the visa line, when one is needed.
  final TripVisas? visas;

  /// A starting point for how much money to take, on the money line only.
  final ({double perDay, int days, int people})? spending;

  factory PlanCheck.fromJson(Map<String, dynamic> c) => PlanCheck(
    id: _s(c['key']).isNotEmpty ? _s(c['key']) : _s(c['id']),
    rule: _s(c['rule']),
    name: _s(c['name']),
    country: _s(c['country']),
    title: _s(c['title']),
    sub: _s(c['sub']),
    urgent: _b(c['urgent']),
    done: _b(c['done']),
    steps: _strings(c['steps']),
    links: EntryLink.list(c['links']),
    optional: _b(c['optional']),
    opensOn: _s(c['opensOn']),
    dueOn: _s(c['dueOn']),
    partners: BookingLink.list(c['partners']),
    partnersTitle: _s(c['partnersTitle']),
    auto: _b(c['auto']),
    attach: _s(c['attach']),
    choices: [
      for (final m in _maps(c['choices']))
        (key: _s(m['key']), label: _s(m['label']), sub: _s(m['sub'])),
    ],
    choice: _s(c['choice']),
    apps: [
      for (final a in _maps(c['apps']))
        (
          name: _s(a['name']),
          why: _s(a['why']),
          android: _s(a['android']),
          ios: _s(a['ios']),
        ),
    ],
    files: PlanFile.list(c['files']),
    savedLinks: SavedLink.list(c['savedLinks']),
    passports: c['passports'] is Map<String, dynamic>
        ? TripPassports.fromJson(c['passports'] as Map<String, dynamic>)
        : null,
    visas: c['visas'] is Map<String, dynamic>
        ? TripVisas.fromJson(c['visas'] as Map<String, dynamic>)
        : null,
    spending: switch (c['spending']) {
      {'perDay': final num a, 'days': final num d, 'people': final num p} => (
        perDay: a.toDouble(),
        days: d.toInt(),
        people: p.toInt(),
      ),
      _ => null,
    },
  );
}

class HelpNumber {
  const HelpNumber(this.label, this.number, [this.note = '']);
  final String label;
  final String number;
  final String note;

  static List<HelpNumber> list(Object? v) => [
    for (final m in _maps(v))
      if (_s(m['number']).isNotEmpty)
        HelpNumber(_s(m['label']), _s(m['number']), _s(m['note'])),
  ];
}

/// An embassy or consulate.
class HelpMission {
  const HelpMission({
    required this.name,
    required this.phones,
    required this.address,
    required this.mapUrl,
    required this.lat,
    required this.lng,
  });
  final String name;
  final List<HelpNumber> phones;
  final String address;
  final String mapUrl;
  final double lat;
  final double lng;

  factory HelpMission.fromJson(Map<String, dynamic> m) => HelpMission(
    name: _s(m['name']),
    phones: HelpNumber.list(m['phones']),
    address: _s(m['address']),
    mapUrl: _s(m['mapUrl']),
    lat: (m['lat'] as num?)?.toDouble() ?? 0,
    lng: (m['lng'] as num?)?.toDouble() ?? 0,
  );
}

/// Who to call in one country of the trip.
class CountryHelp {
  const CountryHelp({
    required this.country,
    required this.countryName,
    required this.names,
    required this.numbers,
    required this.missions,
    required this.checkedOn,
    required this.sources,
  });
  final String country;
  final String countryName;

  /// What the days of the trip call it: "Bali" for Indonesia.
  final List<String> names;

  /// Empty: we have none that are checked.
  final List<HelpNumber> numbers;
  final List<HelpMission> missions;
  final String checkedOn;
  final List<EntryLink> sources;

  factory CountryHelp.fromJson(Map<String, dynamic> m) => CountryHelp(
    country: _s(m['country']),
    countryName: _s(m['countryName']),
    names: [for (final n in m['names'] as List? ?? const []) '$n'],
    numbers: HelpNumber.list(m['numbers']),
    missions: _maps(m['missions']).map(HelpMission.fromJson).toList(),
    checkedOn: _s(m['checkedOn']),
    sources: EntryLink.list(m['sources']),
  );
}

class PlanView {
  const PlanView({
    required this.summary,
    required this.stops,
    required this.days,
    required this.checks,
    required this.answers,
    this.homeAirport = '',
    this.todo = const [],
    this.missing = const [],
    this.created = const {},
    this.entry,
    this.entries = const [],
    this.nudges = const [],
    this.help = const [],
    this.raw = const {},
    this.from,
  });

  /// Null: not made from a creator's trip.
  final TripFrom? from;

  /// Who to call, for every country of the trip.
  final List<CountryHelp> help;

  /// What the server sent, for the copy on the phone. Empty: shown while it
  /// saves.
  final Map<String, dynamic> raw;

  /// The rules of every country, in the order they are visited.
  final List<EntryInfo> entries;
  final List<TripNudge> nudges;

  String countryOn(PlanDay d) =>
      d.country.isEmpty ? summary.destination : d.country;

  /// Which country a place is in, for what to show and search there.
  String countryOf(String place) =>
      stops
          .where((s) => s.place == place && s.country.isNotEmpty)
          .firstOrNull
          ?.country ??
      summary.destination;
  final PlanSummary summary;
  final List<PlanStop> stops;
  final List<PlanDay> days;
  final List<PlanCheck> checks;
  final Answers answers;
  final String homeAirport;
  final List<PlanTodo> todo;

  /// Of a trip that is over: flights, stays and moves nobody wrote down.
  /// Asked about, never sold.
  final List<PlanTodo> missing;

  /// What is not on the trip, before it or after.
  List<PlanTodo> get gaps => summary.isOver() ? missing : todo;

  /// The nights still without a bed around [day], or else the first ones, so a
  /// stay added from any day starts where it is needed.
  ({int day, int nights}) bedFor(int day) {
    final open = gaps.where((t) => t.kind == 'Stay' && t.nights > 0);
    final t =
        open.where((t) => day >= t.day && day < t.day + t.nights).firstOrNull ??
        open.firstOrNull;
    if (t != null) return (day: t.day, nights: t.nights);
    return (day: day.clamp(1, math.max(1, answers.nights)), nights: 1);
  }

  /// Right after creating: the item ids by the keys the app sent.
  final Map<String, String> created;
  final EntryInfo? entry;

  bool get canEdit => summary.share.role != 'viewer';

  /// The last day of the trip itself. A day after it is only for getting home.
  int get lastDay =>
      days.where((d) => d.last).firstOrNull?.n ?? days.length;

  /// A creator is making it for others: nothing to book, pack or date.
  bool get building => summary.buildsTrip.isNotEmpty;

  /// The same plan with other items on some days, shown while it saves.
  PlanView withItems(Map<int, List<PlanItem>> items) => PlanView(
    summary: summary,
    stops: stops,
    checks: checks,
    answers: answers,
    homeAirport: homeAirport,
    todo: todo,
    missing: missing,
    entry: entry,
    entries: entries,
    nudges: nudges,
    from: from,
    days: [
      for (final d in days) items[d.n] == null ? d : d.withItems(items[d.n]!),
    ],
  );

  /// What has a booking, or needs one. Of a trip that is over: how they got
  /// around and where they stayed, booked with us or not, and every ticket.
  List<PlanItem> get bookable {
    final over = summary.isOver();
    return [
      for (final d in days)
        ...d.items.where(
          (i) => over
              ? i.done ||
                    const {'Flight', 'Stay', 'Train', 'Ferry'}.contains(i.kind)
              : i.bookable,
        ),
    ];
  }

  factory PlanView.fromJson(Map<String, dynamic> m) => PlanView(
    raw: m,
    from: m['from'] is Map
        ? (
            tripId: _s((m['from'] as Map)['tripId']),
            by: _s((m['from'] as Map)['by']),
            notes: TripNote.list((m['from'] as Map)['notes']),
          )
        : null,
    summary: PlanSummary.fromJson(m),
    answers: Answers.fromPlan(m),
    homeAirport: _s(m['homeAirport']),
    todo: _maps(m['todo']).map(PlanTodo.fromJson).toList(),
    missing: _maps(m['missing']).map(PlanTodo.fromJson).toList(),
    created: {
      for (final e in (m['created'] as Map? ?? const {}).entries)
        '${e.key}': '${e.value}',
    },
    stops: _maps(m['stops']).map(PlanStop.fromJson).toList(),
    days: _maps(m['days']).map(PlanDay.fromJson).toList(),
    checks: _maps(m['checks']).map(PlanCheck.fromJson).toList(),
    entry: m['entry'] is Map
        ? EntryInfo.fromJson((m['entry'] as Map).cast<String, dynamic>())
        : null,
    entries: _maps(m['entries']).map(EntryInfo.fromJson).toList(),
    nudges: _maps(m['nudges']).map(TripNudge.fromJson).toList(),
    help: _maps(m['help']).map(CountryHelp.fromJson).toList(),
  );
}

class Offer {
  const Offer({
    required this.id,
    required this.tab,
    required this.kind,
    required this.title,
    required this.sub,
    required this.partner,
    required this.saving,
    required this.price,
    this.bookAt = const [],
  });
  final List<BookingLink> bookAt;
  final String id;
  final String tab;
  final String kind;
  final String title;
  final String sub;
  final String partner;
  final String saving;
  final double price;

  factory Offer.fromJson(Map<String, dynamic> m) => Offer(
    id: _s(m['id']),
    tab: _s(m['tab']),
    kind: _s(m['kind']),
    title: _s(m['title']),
    sub: _s(m['sub']),
    partner: _s(m['partner']),
    saving: _s(m['saving']),
    price: _d(m['price']),
    bookAt: BookingLink.list(m['bookAt']),
  );
}

class DayOffers {
  const DayOffers({
    required this.place,
    required this.stay,
    required this.picksTitle,
    required this.picks,
    required this.offers,
    required this.places,
  });
  final String place;
  final String stay;
  final String picksTitle;
  final List<Offer> picks;
  final List<Offer> offers;
  final List<({String name, String sub, String kind})> places;

  factory DayOffers.fromJson(Map<String, dynamic> m) => DayOffers(
    place: _s(m['place']),
    stay: _s(m['stay']),
    picksTitle: _s(m['picksTitle']),
    picks: _maps(m['picks']).map(Offer.fromJson).toList(),
    offers: _maps(m['offers']).map(Offer.fromJson).toList(),
    places: _maps(m['places'])
        .map(
          (p) => (name: _s(p['name']), sub: _s(p['sub']), kind: _s(p['kind'])),
        )
        .toList(),
  );
}

// ───────────────────────────── Planning together ─────────────────────────────

class TripPerson {
  const TripPerson({
    required this.id,
    required this.name,
    this.avatarUrl = '',
    this.role = 'editor',
    this.you = false,
  });
  final String id;
  final String name;
  final String avatarUrl;

  /// `owner`, `editor` or `viewer`.
  final String role;
  final bool you;
}

/// Who is on a trip, and the invite when you may hand it out.
class TripShare {
  const TripShare({
    this.role = 'owner',
    this.people = const [],
    this.code = '',
    this.codeRole = 'editor',
  });

  /// Yours: `owner`, `editor` or `viewer`.
  final String role;
  final List<TripPerson> people;
  final String code;
  final String codeRole;

  bool get shared => people.length > 1;
  List<({String name, String image})> get faces => [
    for (final p in people) (name: p.name, image: p.avatarUrl),
  ];

  factory TripShare.fromJson(Object? json) {
    if (json is! Map) return const TripShare();
    final invite = json['invite'] is Map ? json['invite'] as Map : const {};
    return TripShare(
      role: _s(json['role']).isEmpty ? 'owner' : _s(json['role']),
      code: _s(invite['code']),
      codeRole: _s(invite['role']).isEmpty ? 'editor' : _s(invite['role']),
      people: [
        for (final p in _maps(json['people']))
          TripPerson(
            id: _s(p['id']),
            name: _s(p['name']),
            avatarUrl: _s(p['avatarUrl']),
            role: _s(p['role']),
            you: _b(p['you']),
          ),
      ],
    );
  }
}

/// How emailing the invite to one address went.
class EmailInvite {
  const EmailInvite(this.email, this.state, this.message);
  final String email;

  /// `sent`, `member`, `recent`, `limit` or `failed`.
  final String state;
  final String message;

  /// Nothing left to do about it.
  bool get settled => state != 'failed' && state != 'limit';
}

/// What an invite code is for, before joining.
class TripInvite {
  const TripInvite({
    required this.title,
    required this.cover,
    required this.dateRange,
    required this.places,
    required this.owner,
    required this.role,
    this.planId = '',
  });
  final String title;
  final String cover;
  final String dateRange;
  final List<String> places;
  final String owner;
  final String role;

  /// Set when you are on this trip already.
  final String planId;

  factory TripInvite.fromJson(Map<String, dynamic> m) => TripInvite(
    title: _s(m['title']),
    cover: _s(m['cover']),
    dateRange: _s(m['dateRange']),
    places: _strings(m['places']),
    owner: _s(m['owner']),
    role: _s(m['role']),
    planId: _s(m['planId']),
  );
}

// ───────────────────────────── Niya ─────────────────────────────

/// One change Niya proposes: a line to show and what to send back.
class TripChange {
  const TripChange(this.label, this.type, this.body);
  final String label;

  /// `add`, `remove`, `move`, `nights`, `addPlace`, `removePlace` or
  /// `overnight`.
  final String type;
  final Map<String, dynamic> body;

  /// "Taxi, 3.2 km, about 10 min from Wat Pho", for a new place.
  String get way => _s(body['way']);

  /// Not found on the map, so worth a check.
  bool get unsure => _b(body['unsure']);

  factory TripChange.fromJson(Map<String, dynamic> m) =>
      TripChange(_s(m['label']), _s(m['type']), {...m}..remove('label'));
}

/// The trip questions, filled in from one sentence. Empty or 0: not said.
class TripWish {
  const TripWish(this._m);
  final Map<String, dynamic> _m;

  String get destination => _s(_m['destination']);
  List<String> get countries => destination.isEmpty
      ? const []
      : {destination, ..._strings(_m['countries'])}.toList();
  List<String> get areas => _strings(_m['areas']);

  /// The places that were named, with what was said about each.
  List<TripArea> get _places => [
    for (final p in _maps(_m['places']))
      TripArea(
        name: _s(p['place']),
        country: _s(p['country']),
        stay: p['nights'] is num ? _i(p['nights']) : null,
        overnight: _b(p['overnight']),
      ),
  ];
  DateTime? get start => DateTime.tryParse(_s(_m['startDate']));
  DateTime? get end => DateTime.tryParse(_s(_m['endDate']));

  /// They have been already.
  bool get past => _b(_m['past']);

  bool get empty =>
      destination.isEmpty &&
      start == null &&
      _i(_m['days']) == 0 &&
      _s(_m['month']).isEmpty &&
      _s(_m['who']).isEmpty;

  /// [a] with everything that was said. [known] gives the areas their nights.
  Answers fill(Answers a, List<TripArea> known) {
    var days = _i(_m['days']);
    final month = _s(_m['month']);
    final who = _s(_m['who']);
    var next = a.copyWith(
      destination: destination.isEmpty ? null : destination,
      areas: destination.isEmpty
          ? null
          : [
              for (final p
                  in _places.isEmpty
                      ? [for (final name in areas) TripArea(name: name)]
                      : _places)
                (known
                            .where(
                              (k) =>
                                  k.name.toLowerCase() ==
                                      p.name.toLowerCase() &&
                                  (p.country.isEmpty || k.country == p.country),
                            )
                            .firstOrNull ??
                        p)
                    .copyWith(
                      country: p.country.isEmpty ? destination : p.country,
                      stay: p.stay,
                      overnight: p.overnight,
                    ),
            ],
      more: destination.isEmpty ? null : countries.skip(1).toList(),
      getting: _b(_m['overnight']) ? a.getting.copyWith(overnight: true) : null,
      budget: _s(_m['budget']).isEmpty ? null : _s(_m['budget']),
      pace: _s(_m['pace']).isEmpty ? null : _s(_m['pace']),
      interests: {...a.interests, ..._strings(_m['interests'])},
    );
    // No number of days, but nights: those make the days.
    if (days == 0 && next.areas.any((p) => p.stay != null)) {
      final nights = next._rows.fold<int>(
        next._wayThere,
        (sum, p) => sum + (p.stay ?? p.nights) + (p.overnight ? 1 : 0),
      );
      days = (nights + 1).clamp(2, Answers.maxDays);
    }
    if (start != null) {
      next = next.copyWith(
        dateMode: 'specific',
        start: start,
        end:
            end ??
            DateTime(
              start!.year,
              start!.month,
              start!.day + (days > 1 ? days : a.days) - 1,
            ),
      );
    } else if (past) {
      // They were there on certain days, so those are asked for.
      next = next.copyWith(
        dateMode: '',
        month: '',
        days: days > 1 ? days : null,
      );
    } else if (days > 0 || month.isNotEmpty) {
      next = next.copyWith(
        dateMode: 'flexible',
        days: days > 1 ? days : null,
        month: monthsFrom(DateTime.now()).contains(month) ? month : null,
      );
    }
    if (who.isNotEmpty) {
      final adults = _i(_m['adults']) > 0 ? _i(_m['adults']) : 2;
      next = next.copyWith(
        who: who,
        adults: adults,
        children: _i(_m['children']),
        infants: _i(_m['infants']) > adults ? adults : _i(_m['infants']),
      );
    }
    return next;
  }
}

// ───────────────────────────── Bookings ─────────────────────────────

/// One booking read from a confirmation, or typed in.
class FoundBooking {
  FoundBooking({
    this.kind = 'Flight',
    this.title = '',
    this.sub = '',
    this.reference = '',
    this.date = '',
    this.dateLabel = '',
    this.time = '',
    this.endTime = '',
    this.nights = 0,
    this.from = '',
    this.to = '',
    this.carrier = '',
    this.number = '',
    this.day = 0,
    this.duplicate = false,
    this.existing,
    this.arriveDay = 0,
    this.after = '',
  });

  /// On the day after the trip: they leave in the `night`, or the trip gets a
  /// `day` longer. Empty for any other day.
  final String after;

  /// How many days later it arrives, from the ticket.
  final int arriveDay;

  /// Said by the ticket, or an arrival earlier than it leaves.
  bool get nextDay =>
      arriveDay > 0 ||
      (time.isNotEmpty && endTime.isNotEmpty && endTime.compareTo(time) < 0);
  String kind;
  String title;
  String sub;
  String reference;

  /// yyyy-mm-dd, or empty.
  String date;
  String dateLabel;
  String time;
  String endTime;
  int nights;
  String from;
  String to;
  String carrier;
  String number;

  /// 0 while the day is not known.
  int day;

  /// Already on a trip, just like this.
  final bool duplicate;

  /// What a changed or cancelled booking is about.
  final OnTrip? existing;

  factory FoundBooking.fromJson(Map<String, dynamic> m) => FoundBooking(
    kind: _s(m['kind']),
    title: _s(m['title']),
    sub: _s(m['sub']),
    reference: _s(m['reference']),
    date: _s(m['date']),
    dateLabel: _s(m['dateLabel']),
    time: _s(m['time']),
    endTime: _s(m['endTime']),
    nights: _i(m['nights']),
    from: _s(m['from']),
    to: _s(m['to']),
    carrier: _s(m['carrier']),
    number: _s(m['number']),
    day: _i(m['day']),
    duplicate: m['duplicate'] == true,
    existing: OnTrip.maybe(m['existing']),
    arriveDay: _i(m['arriveDay']),
    after: _s(m['after']),
  );

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'title': title.trim().isEmpty ? kind : title.trim(),
    'sub': sub,
    'time': time,
    'confirmation': reference.trim(),
    if (date.isNotEmpty) 'date': date,
    if (day > 0) 'day': day,
    'details': {
      if (kind == 'Stay') 'nights': nights < 1 ? 1 : nights,
      'from': from,
      'to': to,
      'carrier': carrier,
      'number': number,
      'arrive': endTime,
      if (arriveDay > 0) 'arriveDay': arriveDay,
    },
  };
}

/// A booking that is on a trip already.
class OnTrip {
  const OnTrip({
    required this.planId,
    required this.itemId,
    required this.title,
    required this.day,
  });
  final String planId;
  final String itemId;
  final String title;
  final int day;

  static OnTrip? maybe(Object? v) => v is Map
      ? OnTrip(
          planId: _s(v['planId']),
          itemId: _s(v['itemId']),
          title: _s(v['title']),
          day: _i(v['day']),
        )
      : null;
}

/// A trip a forwarded booking could go on.
typedef TripOption = ({String id, String title, bool fits});

/// One forwarded email, waiting for the traveler to check what is in it.
class FoundMail {
  const FoundMail({
    required this.id,
    this.receivedAt,
    this.unreadable = false,
    this.change = '',
    this.planId = '',
    this.trips = const [],
    this.newTrip,
    this.startDate = '',
    this.startLabel = '',
    this.bookings = const [],
    this.fileName = '',
  });
  final String id;
  final DateTime? receivedAt;
  final bool unreadable;

  /// `changed`, `cancelled` or empty.
  final String change;
  bool get cancelled => change == 'cancelled';

  /// The trip it belongs on, or empty when the traveler has to say.
  final String planId;
  final List<TripOption> trips;

  /// To start a trip from, when none fits.
  final ({List<String> countries, String startDate, String endDate})? newTrip;
  final String startDate;
  final String startLabel;
  final List<FoundBooking> bookings;

  /// The ticket in the email, saved with the booking.
  final String fileName;

  String get tripTitle =>
      trips.where((t) => t.id == planId).firstOrNull?.title ?? '';

  /// It is on [plan], or may be.
  bool isFor(String plan) => planId.isEmpty
      ? trips.any((t) => t.id == plan && t.fits)
      : planId == plan;

  factory FoundMail.fromJson(Map<String, dynamic> m) {
    final trip = m['newTrip'];
    return FoundMail(
      id: _s(m['id']),
      receivedAt: DateTime.tryParse(_s(m['receivedAt']))?.toLocal(),
      unreadable: _s(m['status']) == 'unreadable',
      change: _s(m['change']),
      planId: _s(m['planId']),
      trips: [
        for (final t in _maps(m['planOptions']))
          (id: _s(t['id']), title: _s(t['title']), fits: t['fits'] == true),
      ],
      newTrip: trip is Map
          ? (
              countries: {
                _s(trip['destination']),
                ..._strings(trip['countries']),
              }.toList(),
              startDate: _s(trip['startDate']),
              endDate: _s(trip['endDate']),
            )
          : null,
      startDate: _s(m['startDate']),
      startLabel: _s(m['startLabel']),
      bookings: _maps(m['bookings']).map(FoundBooking.fromJson).toList(),
      fileName: _s(m['fileName']),
    );
  }
}

/// Everything about bookings by email. [address] is empty while it is off.
class FoundInbox {
  const FoundInbox({
    this.address = '',
    this.sendFrom = '',
    this.proven = false,
    this.code = '',
    this.alsoFrom = const [],
    this.reading = 0,
    this.items = const [],
  });
  final String address;

  /// The account's own email.
  final String sendFrom;

  /// False: the first email needs the [code], so nobody can pose as them.
  final bool proven;
  final String code;

  /// Other addresses they showed to be theirs.
  final List<String> alsoFrom;

  /// Emails that are still being read.
  final int reading;
  final List<FoundMail> items;

  bool get on => address.isNotEmpty;

  factory FoundInbox.fromJson(Map<String, dynamic> m) => FoundInbox(
    address: _s(m['address']),
    sendFrom: _s(m['sendFrom']),
    proven: m['proven'] == true,
    code: _s(m['code']),
    alsoFrom: [
      for (final a in m['alsoFrom'] is List ? m['alsoFrom'] as List : const [])
        _s(a),
    ],
    reading: _i(m['reading']),
    items: _maps(m['items']).map(FoundMail.fromJson).toList(),
  );
}

class ReadBookings {
  const ReadBookings({
    required this.byAi,
    required this.bookings,
    this.startDate = '',
    this.startLabel = '',
  });
  final bool byAi;
  final List<FoundBooking> bookings;

  /// A better first day for the trip, from what was booked. Usually empty.
  final String startDate;
  final String startLabel;

  factory ReadBookings.fromJson(Map<String, dynamic> m) => ReadBookings(
    byAi: _s(m['source']) == 'ai',
    bookings: _maps(m['bookings']).map(FoundBooking.fromJson).toList(),
    startDate: _s(m['startDate']),
    startLabel: _s(m['startLabel']),
  );
}

/// A place to read about, on a trip or not.
class PlaceAsk {
  const PlaceAsk({
    required this.name,
    required this.destination,
    this.placeId = '',
    this.place = '',
    this.kind = 'Sight',
    this.own = '',
    this.by = '',
  });

  /// The creator's own picture of it, which goes before Google's, and their
  /// name.
  final String own;
  final String by;
  final String placeId;
  final String name;

  /// The town.
  final String place;
  final String destination;
  final String kind;

  /// We write about places to go, not about hotels.
  bool get hasGuide => const {'Sight', 'Activity', 'Food'}.contains(kind);

  Map<String, dynamic> toJson() => {
    'placeId': placeId,
    'name': name,
    'place': place,
    'destination': destination,
    'kind': kind,
  };

  @override
  bool operator ==(Object other) =>
      other is PlaceAsk &&
      other.placeId == placeId &&
      other.name == name &&
      other.place == place &&
      other.destination == destination &&
      other.kind == kind &&
      other.own == own &&
      other.by == by;

  @override
  int get hashCode =>
      Object.hash(placeId, name, place, destination, kind, own, by);
}

/// Our own words on a place, saved with the trip.
class PlaceGuide {
  const PlaceGuide({
    this.about = '',
    this.expect = const [],
    this.crowd = '',
    this.crowdNote = '',
    this.best = '',
    this.takes = '',
    this.tips = const [],
  });
  final String about;
  final List<String> expect;

  /// quiet, moderate, busy or very busy. Empty when we do not know.
  final String crowd;
  final String crowdNote;
  final String best;
  final String takes;
  final List<String> tips;

  /// Written, but we do not know the place.
  bool get isEmpty => about.isEmpty;

  int get crowdLevel =>
      const ['quiet', 'moderate', 'busy', 'very busy'].indexOf(crowd) + 1;

  String get crowdWords => switch (crowd) {
    'quiet' => 'Usually quiet',
    'moderate' => 'Some crowds',
    'busy' => 'Busy',
    'very busy' => 'Very busy',
    _ => '',
  };

  /// What matters most, for one line under a plan item.
  String get brief => [
    crowdWords,
    if (best.isNotEmpty) 'best ${_lower(best)}',
    takes,
  ].where((e) => e.isNotEmpty).join(' · ');

  static String _lower(String s) => s[0].toLowerCase() + s.substring(1);

  static List<String> _lines(dynamic v) => [
    if (v is List)
      for (final e in v)
        if (_s(e).isNotEmpty) _s(e),
  ];

  static PlaceGuide? maybe(dynamic v) {
    if (v is! Map) return null;
    return PlaceGuide(
      about: _s(v['about']),
      expect: _lines(v['expect']),
      crowd: _s(v['crowd']),
      crowdNote: _s(v['crowdNote']),
      best: _s(v['best']),
      takes: _s(v['takes']),
      tips: _lines(v['tips']),
    );
  }
}

class PlacePhoto {
  const PlacePhoto({
    required this.name,
    this.by = '',
    this.byUrl = '',
    this.link = '',
    this.from = 'Google Maps',
  });
  final String name;
  final String by;
  final String byUrl;

  /// Its own address, for a photo that is not from Google.
  final String link;

  /// "Google Maps", or the licence of a photo from Wikimedia Commons.
  final String from;

  String get credit => [by, from].where((s) => s.isNotEmpty).join(', ');

  String url(int width) => link.isNotEmpty
      ? link
      : '/places/photo?name=${Uri.encodeQueryComponent(name)}&w=$width';

  /// A photo that comes with a guide, free to use when we name who took it.
  static PlacePhoto? free(Object? v) {
    if (v is! Map || _s(v['url']).isEmpty) return null;
    return PlacePhoto(
      name: _s(v['url']),
      link: _s(v['url']),
      by: _s(v['by']),
      byUrl: _s(v['page']),
      from: _s(v['licence']),
    );
  }
}

class PlaceReview {
  const PlaceReview({
    required this.by,
    this.byUrl = '',
    this.byPhoto = '',
    this.rating = 0,
    this.when = '',
    this.text = '',
    this.url = '',
  });
  final String by;
  final String byUrl;
  final String byPhoto;
  final int rating;
  final String when;
  final String text;
  final String url;
}

/// What Google Maps says right now. Shown, never saved.
class GooglePlace {
  const GooglePlace({
    this.rating,
    this.ratingCount = 0,
    this.price = 0,
    this.hours = const [],
    this.phone = '',
    this.website = '',
    this.mapsUrl = '',
    this.reviewsUrl = '',
    this.photos = const [],
    this.reviews = const [],
  });
  final double? rating;
  final int ratingCount;

  /// 1 to 4, or 0.
  final int price;

  /// Monday first.
  final List<String> hours;
  final String phone;
  final String website;
  final String mapsUrl;
  final String reviewsUrl;
  final List<PlacePhoto> photos;
  final List<PlaceReview> reviews;

  static GooglePlace? maybe(dynamic v) {
    if (v is! Map) return null;
    return GooglePlace(
      rating: (v['rating'] as num?)?.toDouble(),
      ratingCount: _i(v['ratingCount']),
      price: _i(v['price']),
      hours: PlaceGuide._lines(v['hours']),
      phone: _s(v['phone']),
      website: _s(v['website']),
      mapsUrl: _s(v['mapsUrl']),
      reviewsUrl: _s(v['reviewsUrl']),
      photos: [
        for (final p in _maps(v['photos']))
          PlacePhoto(
            name: _s(p['name']),
            by: _s(p['by']),
            byUrl: _s(p['byUrl']),
          ),
      ],
      reviews: [
        for (final r in _maps(v['reviews']))
          PlaceReview(
            by: _s(r['by']),
            byUrl: _s(r['byUrl']),
            byPhoto: _s(r['byPhoto']),
            rating: _i(r['rating']),
            when: _s(r['when']),
            text: _s(r['text']),
            url: _s(r['url']),
          ),
      ],
    );
  }
}

/// How many AI requests someone has today.
class AiAllowance {
  const AiAllowance({required this.limit, required this.left});
  final int limit;
  final int left;

  factory AiAllowance.fromJson(Map<String, dynamic> m) =>
      AiAllowance(limit: _i(m['limit']), left: _i(m['left']));
}

/// A creator someone told us about.
class Referral {
  const Referral({required this.name, required this.stage});
  final String name;

  /// sent, contacted, applied, joined or closed.
  final String stage;

  String get stageWords => switch (stage) {
    'contacted' => 'We wrote to them',
    'applied' => 'They applied',
    'joined' => 'They joined',
    'closed' => 'Not joining for now',
    _ => 'On our list',
  };
}

class Referrals {
  const Referrals({this.shareUrl = '', this.items = const []});
  final String shareUrl;
  final List<Referral> items;

  factory Referrals.fromJson(Map<String, dynamic> m) => Referrals(
    shareUrl: _s(m['shareUrl']),
    items: [
      for (final r in _maps(m['items']))
        Referral(name: _s(r['name']), stage: _s(r['stage'])),
    ],
  );
}

typedef PackingIdea = ({String title, String group});

class PackingItem {
  const PackingItem({
    required this.id,
    required this.title,
    required this.group,
    required this.packed,
  });
  final String id;
  final String title;
  final String group;
  final bool packed;

  factory PackingItem.fromJson(Map<String, dynamic> m) => PackingItem(
    id: _s(m['id']),
    title: _s(m['title']),
    group: _s(m['group']),
    packed: m['packed'] == true,
  );
}

/// What one person packs for one trip.
/// A creator to ask about a country they planned a trip to.
class Expert {
  const Expert({
    required this.name,
    required this.username,
    this.avatar = '',
    this.places = const [],
    this.rating = 0,
    this.reviews = 0,
    this.services = const [],
  });
  final String name;
  final String username;
  final String avatar;
  final List<String> places;
  final double rating;
  final int reviews;

  /// What they do, with the price in rupees.
  final List<({String kind, int price})> services;

  factory Expert.fromJson(Map<String, dynamic> m) {
    final who = m['creator'] is Map
        ? (m['creator'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    return Expert(
      name: _s(who['displayName']),
      username: _s(who['username']),
      avatar: _s(who['avatarUrl']),
      places: _strings(m['places']),
      rating: m['rating'] is num ? (m['rating'] as num).toDouble() : 0,
      reviews: _i(m['reviews']),
      services: [
        for (final s in _maps(m['services']))
          (kind: _s(s['kind']), price: _i(s['priceInr'])),
      ],
    );
  }
}

class PackingList {
  const PackingList({
    required this.groups,
    required this.items,
    this.ideas = const [],
    this.others = const [],
  });
  final List<String> groups;
  final List<PackingItem> items;

  /// Worked out from the trip, without what is on the list already.
  final List<PackingIdea> ideas;

  /// Lists of earlier trips, offered while this one is empty.
  final List<({String planId, String title, int count})> others;

  int get packed => items.where((i) => i.packed).length;

  PackingList ticked(String id, bool packed) => PackingList(
    groups: groups,
    ideas: ideas,
    others: others,
    items: [
      for (final i in items)
        i.id == id
            ? PackingItem(
                id: i.id,
                title: i.title,
                group: i.group,
                packed: packed,
              )
            : i,
    ],
  );

  factory PackingList.fromJson(Map<String, dynamic> m) => PackingList(
    groups: _strings(m['groups']),
    items: _maps(m['items']).map(PackingItem.fromJson).toList(),
    ideas: [
      for (final i in _maps(m['ideas']))
        (title: _s(i['title']), group: _s(i['group'])),
    ],
    others: [
      for (final o in _maps(m['others']))
        (planId: _s(o['planId']), title: _s(o['title']), count: _i(o['count'])),
    ],
  );
}
