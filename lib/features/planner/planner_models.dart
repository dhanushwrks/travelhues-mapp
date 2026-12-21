/// Shapes returned by the planner API (`travelhues-api/src/planner`).
/// Money arrives in rupees.
library;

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
  });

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

class TemplateDetail {
  const TemplateDetail({
    required this.card,
    required this.freeDays,
    required this.unlocked,
    required this.days,
    required this.perks,
  });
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
  });
  final String name;
  final String cover;
  final String sub;
  final List<String> airports;
  final List<DestStop> stops;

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
      );
}

class Answers {
  const Answers({
    this.destination = '',
    this.month = 'Mar 2027',
    this.lengthLabel = '5 to 7 days',
    this.who = 'Couple',
    this.travellers = 2,
    this.budget = 'Comfort',
    this.pace = 'Balanced',
    this.interests = const {'Food', 'Culture'},
  });

  final String destination;
  final String month;
  final String lengthLabel;
  final String who;
  final int travellers;
  final String budget;
  final String pace;
  final Set<String> interests;

  Answers copyWith({
    String? destination,
    String? month,
    String? lengthLabel,
    String? who,
    int? travellers,
    String? budget,
    String? pace,
    Set<String>? interests,
  }) => Answers(
    destination: destination ?? this.destination,
    month: month ?? this.month,
    lengthLabel: lengthLabel ?? this.lengthLabel,
    who: who ?? this.who,
    travellers: travellers ?? this.travellers,
    budget: budget ?? this.budget,
    pace: pace ?? this.pace,
    interests: interests ?? this.interests,
  );

  String get people =>
      '$travellers ${travellers > 1 ? 'travellers' : 'traveller'}';

  Map<String, dynamic> toJson() => {
    'destination': destination,
    'month': month,
    'lengthLabel': lengthLabel,
    'who': who,
    'travellers': travellers,
    'budget': budget,
    'pace': pace,
    'interests': interests.toList(),
  };
}

class DraftDay {
  const DraftDay({
    required this.n,
    required this.dow,
    required this.num,
    required this.label,
    required this.place,
    required this.what,
    required this.stay,
  });
  final int n;
  final String dow;
  final String num;
  final String label;
  final String place;
  final String what;
  final String stay;
}

class Draft {
  const Draft({
    required this.headline,
    required this.summary,
    required this.nights,
    required this.stops,
    required this.airports,
    required this.days,
  });
  final String headline;
  final String summary;
  final List<int> nights;
  final List<DestStop> stops;
  final List<String> airports;
  final List<DraftDay> days;

  factory Draft.fromJson(Map<String, dynamic> m) => Draft(
    headline: _s(m['headline']),
    summary: _s(m['summary']),
    nights: (m['nights'] as List? ?? const []).map(_i).toList(),
    airports: _strings(m['airports']),
    stops: _maps(m['stops'])
        .map(
          (s) => DestStop(
            place: _s(s['place']),
            nights: _i(s['nights']),
            stay: _s(s['stayName']),
            nightly: _d(s['nightly']),
          ),
        )
        .toList(),
    days: _maps(m['days'])
        .map(
          (d) => DraftDay(
            n: _i(d['n']),
            dow: _s(d['dow']),
            num: _s(d['num']),
            label: _s(d['label']),
            place: _s(d['place']),
            what: _s(d['what']),
            stay: _s(d['stay']),
          ),
        )
        .toList(),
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
  });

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

  String get countdown => daysToGo > 1
      ? '$daysToGo days to go'
      : daysToGo == 1
      ? 'Tomorrow'
      : daysToGo == 0
      ? 'Today'
      : 'Past trip';

  String get modeTag => switch (mode) {
    'self' => 'Planning',
    'ai' => 'AI draft',
    _ => 'From a creator plan',
  };

  factory PlanSummary.fromJson(Map<String, dynamic> m) => PlanSummary(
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
  );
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
  });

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
  );
}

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
  });
  final int n;
  final String date;
  final String dow;
  final String num;
  final String label;
  final String place;
  final String stay;
  final bool last;
  final List<PlanItem> items;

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
  );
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
  });
  final String id;
  final int position;
  final String place;
  final int nights;
  final String stayName;
  final double nightly;
  final String booking;
  final String? itemId;

  factory PlanStop.fromJson(Map<String, dynamic> m) => PlanStop(
    id: _s(m['id']),
    position: _i(m['position']),
    place: _s(m['place']),
    nights: _i(m['nights']),
    stayName: _s(m['stayName']),
    nightly: _d(m['nightly']),
    booking: _s(m['booking']),
    itemId: m['itemId'] as String?,
  );
}

class PlanCheck {
  const PlanCheck({
    required this.id,
    required this.title,
    required this.sub,
    required this.urgent,
    required this.done,
  });
  final String id;
  final String title;
  final String sub;
  final bool urgent;
  final bool done;
}

class PlanView {
  const PlanView({
    required this.summary,
    required this.stops,
    required this.days,
    required this.checks,
    required this.who,
  });
  final PlanSummary summary;
  final List<PlanStop> stops;
  final List<PlanDay> days;
  final List<PlanCheck> checks;
  final String who;

  List<PlanItem> get bookable => [
    for (final d in days) ...d.items.where((i) => i.bookable),
  ];

  factory PlanView.fromJson(Map<String, dynamic> m) => PlanView(
    summary: PlanSummary.fromJson(m),
    who: _s((m['answers'] as Map?)?['who']),
    stops: _maps(m['stops']).map(PlanStop.fromJson).toList(),
    days: _maps(m['days']).map(PlanDay.fromJson).toList(),
    checks: _maps(m['checks'])
        .map(
          (c) => PlanCheck(
            id: _s(c['id']),
            title: _s(c['title']),
            sub: _s(c['sub']),
            urgent: _b(c['urgent']),
            done: _b(c['done']),
          ),
        )
        .toList(),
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
  });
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

class Quote {
  const Quote({required this.partner, required this.note, required this.price});
  final String partner;
  final String note;
  final double price;
}
