import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/trips/share_intent.dart';
import 'package:travelhues_mapp/features/trips/shared_booking.dart';
import 'package:travelhues_mapp/features/creator_studio/studio_api.dart';
import 'package:travelhues_mapp/features/creator_studio/studio_home.dart';
import 'package:travelhues_mapp/features/creator_studio/studio_shop.dart';
import 'package:travelhues_mapp/shared/hue/hue_kit.dart' show HueLoading;
import 'package:travelhues_mapp/features/places/place_for_trip.dart';
import 'package:travelhues_mapp/features/places/place_page_models.dart';
import 'package:travelhues_mapp/features/planner/plan_extras.dart';
import 'package:travelhues_mapp/features/planner/day_drag.dart';
import 'package:travelhues_mapp/features/planner/deal_cards.dart';
import 'package:travelhues_mapp/features/planner/day_strip.dart';
import 'package:travelhues_mapp/features/planner/itinerary_view.dart';
import 'package:travelhues_mapp/shared/voice.dart';
import 'package:travelhues_mapp/features/planner/nearby_rail.dart';
import 'package:travelhues_mapp/features/planner/plan_map.dart';
import 'package:travelhues_mapp/features/planner/plan_screen.dart';
import 'package:travelhues_mapp/features/planner/plan_sheets.dart';
import 'package:travelhues_mapp/features/planner/plan_steps.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/trip_weather.dart';
import 'package:travelhues_mapp/shared/widgets/pill_nav.dart';
import 'package:travelhues_mapp/features/planner/refer_sheet.dart';
import 'package:travelhues_mapp/features/planner/share_trip_sheet.dart';
import 'package:travelhues_mapp/features/planner/template_screen.dart';
import 'package:travelhues_mapp/shared/hue/hue_pickers.dart';
import 'package:travelhues_mapp/shared/widgets/route_map.dart';

// Shapes copied from travelhues-api/src/planner responses.
Map<String, dynamic> _planJson({String flightBooking = 'to_book'}) => {
  'id': 'p1',
  'title': 'Vietnam',
  'destination': 'Vietnam',
  'cover': 'halong',
  'mode': 'ai',
  'startDate': '2027-03-06',
  'endDate': '2027-03-12',
  'nights': 6,
  'travellers': 2,
  'who': 'Couple',
  'places': ['Hanoi', 'Ha Long Bay', 'Hoi An'],
  'dateRange': '6 to 12 Mar 2027',
  'daysToGo': 75,
  'bookings': {
    'total': 6,
    'done': 0,
    'spent': 0,
    'pct': 0,
    'text': '0 of 6 booked',
  },
  'answers': {'who': 'Couple'},
  'templateId': null,
  'stops': [
    {
      'id': 's1',
      'position': 0,
      'place': 'Hanoi',
      'nights': 2,
      'stayName': 'Old quarter boutique hotel',
      'nightly': 4200,
      'booking': 'to_book',
      'itemId': 'i2',
    },
    {
      'id': 's2',
      'position': 1,
      'place': 'Ha Long Bay',
      'nights': 1,
      'stayName': 'Bay cruise, cabin for two',
      'nightly': 9800,
      'booking': 'to_book',
      'itemId': null,
    },
  ],
  'days': [
    {
      'n': 1,
      'date': '2027-03-06',
      'dow': 'Sat',
      'num': '6',
      'label': 'Sat 6 Mar',
      'place': 'Hanoi',
      'stay': 'Old quarter boutique hotel',
      'last': false,
      'items': [
        {
          'id': 'i1',
          'day': 1,
          'time': '06:40',
          'kind': 'Flight',
          'title': 'BLR to HAN',
          'sub': 'Return for 2',
          'price': 36800,
          'booking': flightBooking,
          'partner': '',
          'confirmation': '',
          'source': 'plan',
        },
        {
          'id': 'i2',
          'day': 1,
          'time': '14:00',
          'kind': 'Stay',
          'title': 'Old quarter boutique hotel',
          'sub': '2 nights',
          'price': 8400,
          'booking': 'to_book',
          'partner': '',
          'confirmation': '',
          'source': 'plan',
        },
        {
          'id': 'i3',
          'day': 1,
          'time': '',
          'kind': 'Note',
          'title': 'Carry cash for the night market',
          'sub': '',
          'price': 0,
          'booking': 'none',
          'partner': '',
          'confirmation': '',
          'source': 'note',
        },
      ],
    },
    {
      'n': 2,
      'date': '2027-03-07',
      'dow': 'Sun',
      'num': '7',
      'label': 'Sun 7 Mar',
      'place': 'Hanoi',
      'stay': 'Old quarter boutique hotel',
      'last': false,
      'items': [],
    },
  ],
  'checks': [
    {
      'id': 'c1',
      'title': 'Vietnam e-Visa',
      'sub': 'Apply 3 weeks before',
      'urgent': true,
      'done': false,
    },
  ],
};

/// The Hanoi fixture with entry rules, a Google place and an attached ticket.
Map<String, dynamic> _thaiPlanJson() {
  final m = _planJson();
  final items = ((m['days'] as List).first as Map)['items'] as List;
  final stay = items[1] as Map<String, dynamic>;
  stay['booking'] = 'attached';
  stay['confirmation'] = 'HB-2041';
  stay['place'] = {
    'placeId': 'ChIJstay',
    'lat': 13.74,
    'lng': 100.49,
    'address': 'Charoen Krung Rd, Bangkok',
    'mapsUrl': '',
    'photoName': '',
  };
  stay['files'] = [
    {
      'id': 'f1',
      'fileName': 'hotel-voucher.pdf',
      'mimeType': 'application/pdf',
      'sizeBytes': 20480,
    },
  ];
  m['entry'] = {
    'countryName': 'Thailand',
    'passport': 'IN',
    'passportAssumed': false,
    'headline': 'No visa for up to 30 days',
    'summary': 'Indian passport holders can visit for up to 30 days.',
    'specific': true,
    'checkedOn': '2026-12-21',
    'sources': [
      {
        'label': 'Thailand Digital Arrival Card (official, free)',
        'url': 'https://tdac.immigration.go.th',
      },
    ],
  };
  m['checks'] = [
    {
      'id': 'tdac',
      'key': 'tdac',
      'title': 'Thailand Digital Arrival Card',
      'sub': 'Free, one per traveller',
      'steps': [
        'Open tdac.immigration.go.th up to 3 days before your arrival date.',
        'Fill one card for every traveller.',
      ],
      'links': [],
      'urgent': true,
      'optional': false,
      'opensOn': '2027-03-03',
      'dueOn': '2027-03-06',
      'done': false,
    },
  ];
  return m;
}

/// Two hotels: day 2 leaves the first and sleeps in the second.
Map<String, dynamic> _stayPlanJson() {
  final m = <String, dynamic>{..._planJson()};
  Map<String, dynamic> way(String title, String sub) => {
    'mode': 'Walk',
    'kind': 'Commute',
    'title': title,
    'sub': sub,
    'url': 'https://www.google.com/maps/dir/',
  };
  Map<String, dynamic> item(String id, String kind, String title, String time) =>
      {'id': id, 'day': 2, 'kind': kind, 'title': title, 'time': time, 'booking': 'none', 'source': 'plan'};
  final days = [...(m['days'] as List)];
  m['days'] = days;
  days[1] = <String, dynamic>{
    ...(days[1] as Map),
    'stay': 'Lake House',
    'items': [
      item('b1', 'Sight', 'Temple of Literature', ''),
      item('b2', 'Stay', 'Lake House', '14:00'),
      item('b3', 'Food', 'Bun cha lunch', ''),
    ],
    'start': {
      'title': 'Riverside',
      'itemId': 'i2',
      'booked': true,
      'placeId': 'b1',
      'options': [way('Walk to Temple of Literature', '900 m, about 12 min')],
    },
    'end': {
      'title': 'Lake House',
      'itemId': 'b2',
      'booked': false,
      'placeId': 'b3',
      'options': [way('Walk to Lake House', '600 m, about 8 min')],
    },
    'checkOut': {
      'itemId': 'i2',
      'title': 'Riverside',
      'time': '11:00',
      'booked': true,
    },
  };
  return m;
}

/// Four days: a flight in, back to the hotel in the middle of a day, the last
/// day before a night flight home, and the day they get home.
Map<String, dynamic> _wholeDaysJson() {
  Map<String, dynamic> way(String mode, String to, String sub) => {
    'mode': mode,
    'kind': 'Commute',
    'title': '$mode to $to',
    'sub': sub,
    'url': 'https://www.google.com/maps/dir/',
  };
  Map<String, dynamic> item(
    int day,
    String id,
    String kind,
    String title, [
    Map<String, dynamic> more = const {},
  ]) => {
    'id': id,
    'day': day,
    'kind': kind,
    'title': title,
    'time': '',
    'booking': 'none',
    'source': 'plan',
    ...more,
  };
  Map<String, dynamic> day(
    int n,
    List<Map<String, dynamic>> items, [
    Map<String, dynamic> more = const {},
  ]) => {
    'n': n,
    'date': '2027-03-0${n + 5}',
    'dow': ['Sat', 'Sun', 'Mon', 'Tue'][n - 1],
    'num': '${n + 5}',
    'label': '${['Sat', 'Sun', 'Mon', 'Tue'][n - 1]} ${n + 5} Mar',
    'place': 'Hanoi',
    'stay': n < 3 ? 'Riverside' : '',
    'last': false,
    'items': items,
    ...more,
  };
  const stay = {'itemId': 's', 'title': 'Riverside'};
  final m = <String, dynamic>{..._planJson()};
  m['stops'] = [
    {'id': 's1', 'position': 0, 'place': 'Hanoi', 'nights': 2, 'day': 1},
  ];
  m['days'] = [
    day(1, [
      item(1, 'f', 'Flight', 'BLR to HAN', {
        'time': '09:00',
        'booking': 'attached',
        'leaves': {'code': 'BLR', 'name': 'Bengaluru airport'},
        'lands': {'code': 'HAN', 'name': 'Hanoi airport', 'time': '14:20'},
        'ride': {
          'airport': {'code': 'BLR', 'name': 'Bengaluru'},
          'sure': true,
          'hoursBefore': 3,
          'beThereBy': '06:00',
          'start': {'kind': 'home', 'title': ''},
          'options': <dynamic>[],
          'url': 'https://www.google.com/maps/dir/?api=1',
          'bookAt': <dynamic>[],
        },
      }),
      item(1, 's', 'Stay', 'Riverside', {
        'details': {'nights': 2},
      }),
    ], {
      'hops': [
        {
          'from': 'f',
          'to': 's',
          'options': [way('Taxi', 'Riverside', '27 km, about 45 min')],
        },
      ],
      'stays': {'woke': null, 'sleeps': stay},
    }),
    day(2, [
      item(2, 'a', 'Sight', 'Temple of Literature'),
      item(2, 'b', 'Commute', 'Back to Riverside', {
        'details': {'back': true},
        'sub': 'Walk, 900 m, about 12 min',
      }),
      item(2, 'c', 'Food', 'Bun cha dinner'),
    ], {
      'hops': [
        {
          'from': 'b',
          'to': 'c',
          'options': [way('Walk', 'Bun cha dinner', '1.1 km, about 15 min')],
        },
      ],
      'stays': {'woke': stay, 'sleeps': stay},
      'end': {...stay, 'placeId': 'c', 'options': [way('Walk', 'Riverside', '1.1 km, about 15 min')]},
    }),
    day(3, [
      item(3, 'd', 'Food', 'Egg coffee'),
      item(3, 'e', 'Sight', 'Long Bien bridge'),
    ], {
      'last': true,
      'stays': {'woke': stay, 'sleeps': null},
      'checkOut': {...stay, 'time': '', 'booked': true},
    }),
  ];
  return m;
}

/// The same, with the night home on it.
class _NightPlanner extends _FixedPlanner {
  _NightPlanner(super.json);
  final said = <String>[];

  @override
  Future<PlanView> setHomeNight(String id, bool on) async {
    said.add('night $on');
    final days = [...this.json['days'] as List];
    if (on) {
      days.add({
        ...days.last as Map<String, dynamic>,
        'n': 4,
        'date': '2027-03-09',
        'dow': 'Tue',
        'num': '9',
        'label': 'Tue 9 Mar',
        'place': 'Home',
        'last': false,
        'homeward': true,
        'items': <dynamic>[],
        'checkOut': null,
        'stays': null,
      });
    }
    return PlanView.fromJson({...this.json, 'days': days});
  }

  @override
  Future<PlanView> setStop(
    String id,
    String stopId,
    Map<String, dynamic> body,
  ) async {
    said.add('$stopId ${body['nights']}');
    return plan(id);
  }

  @override
  Future<PlanView> rename(String id, String title) async {
    said.add('name $title');
    return PlanView.fromJson({...this.json, 'title': title});
  }

  @override
  Future<PlanView> nameDay(String id, int day, String title) async {
    said.add('$day $title');
    return plan(id);
  }

  @override
  Future<PlaceSearchResult> searchPlaces(
    String id,
    int day,
    String q, {
    String want = '',
  }) async {
    said.add('$want $q');
    return PlaceSearchResult.fromJson({
      'place': 'Hanoi',
      'source': 'google',
      'results': [
        {
          'placeId': 'g1',
          'name': want == 'eat' ? 'Pho Thin' : 'Hanoi Cooking Centre',
          'address': 'Lo Duc, Hanoi',
          'rating': 4.4,
          'kind': want == 'eat' ? 'Food' : 'Activity',
        },
      ],
      'bookAt': [
        if (want == 'do')
          for (final p in ['GetYourGuide', 'Klook', 'Viator'])
            {
              'partner': p,
              'note': 'Tours and tickets',
              'affiliate': true,
              'go': {'partner': p.toLowerCase(), 'vertical': 'activity'},
            },
      ],
    });
  }
}

class _FixedPlanner extends _FakePlanner {
  _FixedPlanner(this.json);
  final Map<String, dynamic> json;
  @override
  Future<PlanView> plan(String id) async => PlanView.fromJson(json);
}

/// Offers take a moment, as they do on a phone.
class _SlowOffers extends _FixedPlanner {
  _SlowOffers(super.json);
  @override
  Future<DayOffers> dayOffers(String id, int day) async {
    await Future<void>.delayed(const Duration(milliseconds: 700));
    return super.dayOffers(id, day);
  }
}

/// The flight that was just saved is on day 1, with the way to its airport.
class _FlyingPlanner extends _FakePlanner {
  bool landed = false;

  @override
  Future<PlanView> plan(String id) async {
    final json = _planJson();
    if (landed || saved.isNotEmpty) {
      ((json['days'] as List).first['items'] as List).insert(1, {
        'id': 'new1',
        'day': 1,
        'kind': 'Flight',
        'title': 'BLR to HAN, 6E 1631',
        'time': '01:15',
        'booking': 'attached',
        'ride': {
          'airport': {'code': 'BLR', 'name': 'Bengaluru'},
          'sure': true,
          'hoursBefore': 3,
          'beThereBy': '22:15',
          'dayBefore': true,
          'url': 'https://www.google.com/maps/dir/?api=1',
          'itemId': null,
          'bookAt': [
            {
              'partner': 'Savaari',
              'note': 'Airport cabs across India',
              'affiliate': false,
              'go': {'partner': 'savaari', 'vertical': 'transfer'},
            },
          ],
        },
      });
    }
    return PlanView.fromJson(json);
  }
}

class _FakeThaiPlanner extends _FakePlanner {
  final ticked = <String, bool>{};
  final removedFiles = <String>[];

  @override
  Future<PlanView> removeFile(String id, String itemId, String fileId) async {
    removedFiles.add(fileId);
    return plan(id);
  }

  @override
  Future<PlanView> plan(String id) async => PlanView.fromJson(_thaiPlanJson());

  @override
  Future<PlanView> setCheck(String id, String checkId, bool done) async {
    ticked[checkId] = done;
    return plan(id);
  }
}

class _FakeEar extends Ear {
  ValueChanged<String>? onText;
  ValueChanged<String>? onOver;

  @override
  Future<void> listen({
    required ValueChanged<String> onText,
    required ValueChanged<String> onOver,
    ValueChanged<double>? onLevel,
  }) async {
    this.onText = onText;
    this.onOver = onOver;
  }

  @override
  Future<void> stop() async => onOver?.call('');
}

/// Keeps the way they pick as the first item of Day 1.
class _JourneyPlanner extends _FixedPlanner {
  _JourneyPlanner(super.json, this.leg);
  final Map<String, dynamic> Function(String mode) leg;
  final journeys = <(String, String, bool)>[];

  @override
  Future<PlanView> setJourney(
    String id,
    String leg,
    String mode, {
    bool booked = false,
  }) async {
    journeys.add((leg, mode, booked));
    final json = _planJson()..['todo'] = booked ? [] : [this.leg(mode)];
    final day = (json['days'] as List).first as Map;
    day['items'] = [
      {
        'id': 'leg',
        'kind': mode == 'Train' || mode == 'Flight' ? mode : 'Commute',
        'title': 'Bengaluru to Kochi',
        'booking': booked ? 'attached' : 'none',
        'details': {
          'leg': leg,
          'mode': mode,
          'ways': [
            for (final m in ['Flight', 'Train', 'Bus', 'Drive', 'Taxi'])
              {'mode': m, 'about': 'About 9 h'},
          ],
        },
      },
      ...day['items'] as List,
    ];
    return PlanView.fromJson(json);
  }
}

class _FakePlanner extends PlannerRepository {
  _FakePlanner() : super(Dio());
  Map<String, dynamic> skies = const {};

  @override
  Future<TripWeather> weather(String id) async => TripWeather.fromJson(skies);

  String flight = 'to_book';
  final added = <Map<String, dynamic>>[];
  final applied = <Map<String, dynamic>>[];
  final undone = <String>[];
  final saved = <FoundBooking>[];
  (List<String>, String)? order;
  int orderDay = 0;
  bool orderFails = false;
  Map<String, dynamic>? patched;

  @override
  Future<({PlanView plan, String undo})> applyChanges(
    String id,
    List<TripChange> changes,
  ) async {
    applied.addAll([for (final c in changes) c.body]);
    return (plan: await plan(id), undo: 'u1');
  }

  @override
  Future<PlanView> undo(String id, String token) async {
    undone.add(token);
    return plan(id);
  }

  @override
  Future<PlanView> setOrder(
    String id,
    int day,
    List<String> ids,
    String moved,
  ) async {
    if (orderFails) {
      throw DioException(
        requestOptions: RequestOptions(),
        response: Response(
          requestOptions: RequestOptions(),
          statusCode: 409,
          data: {'message': 'This day changed on another phone'},
        ),
      );
    }
    order = (ids, moved);
    orderDay = day;
    return plan(id);
  }

  @override
  Future<({String answer, List<TripChange> changes})> ask(
    String id,
    String message, {
    List<({bool me, String text})> history = const [],
    int day = 0,
    DateTime? now,
  }) async {
    if (usedUp) {
      throw DioException(
        requestOptions: RequestOptions(),
        response: Response(
          requestOptions: RequestOptions(),
          statusCode: 429,
          data: {'message': "You have used today's 40 AI requests."},
        ),
      );
    }
    return (
      answer: 'Two easy ones.',
      changes: [
        for (final t in ['Hoan Kiem Lake', 'Train Street'])
          TripChange('Add $t to day 2', 'add', {
            'type': 'add',
            'day': 2,
            'title': t,
          }),
      ],
    );
  }

  @override
  Future<ReadBookings> readBookings(
    String id, {
    String text = '',
    String? dataUrl,
  }) async => ReadBookings(
    byAi: true,
    bookings: [
      FoundBooking(
        title: 'BLR to HAN',
        reference: 'AB12CD',
        date: '2027-03-06',
        dateLabel: 'Sat 6 Mar',
        time: '06:40',
        day: 1,
      ),
      FoundBooking(kind: 'Stay', title: 'Lake hotel', nights: 2),
    ],
  );

  @override
  Future<({PlanView plan, String undo})> saveFound(
    String id,
    List<FoundBooking> bookings, {
    String startDate = '',
    ({String name, String dataUrl})? file,
  }) async {
    saved.addAll(bookings);
    return (plan: await plan(id), undo: 'u2');
  }

  /// A creator's trip to publish.
  bool building = false;

  @override
  Future<PlanView> plan(String id) async => PlanView.fromJson({
    ..._planJson(flightBooking: flight),
    if (building) ...{
      'buildsTripId': 't1',
      'dateRange': '7 days',
      'dateMode': 'flexible',
      'month': 'Mar 2027',
      'daysToGo': null,
    },
  });

  @override
  Future<PlanView> patchItem(
    String id,
    String itemId,
    Map<String, dynamic> body,
  ) async {
    patched = body;
    flight = body['booking'] as String? ?? flight;
    return plan(id);
  }

  @override
  Future<PlanView> addItem(String id, Map<String, dynamic> body) async {
    added.add(body);
    return plan(id);
  }

  /// Items whose guide was asked for.
  final guided = <String>[];
  int questionsLeft = 40;
  bool usedUp = false;

  @override
  Future<AiAllowance> aiAllowance() async =>
      AiAllowance(limit: 40, left: questionsLeft);

  /// Names that have a photo, and what was asked for.
  Set<String> pictures = {};
  final pictured = <String>[];

  @override
  Future<PlacePhoto?> placePhoto(PlaceAsk ask) async {
    pictured.add(ask.name);
    return pictures.contains(ask.name)
        ? const PlacePhoto(name: 'places/a/photos/b', by: 'Somchai')
        : null;
  }

  @override
  Future<GooglePlace?> placeDetails(PlaceAsk ask) async => GooglePlace.maybe({
    'rating': 4.7,
    'ratingCount': 39025,
    'hours': [
      for (final d in const [
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
        'Saturday',
      ])
        '$d: 8:00 AM – 7:30 PM',
      'Sunday: Closed',
    ],
    'mapsUrl': 'https://maps.google.com/?cid=1',
    'reviewsUrl': 'https://maps.google.com/?cid=1',
    'reviews': [
      {
        'by': 'A Visitor',
        'rating': 2,
        'when': 'a week ago',
        'text': 'Too crowded at noon.',
      },
    ],
  });

  static const guideJson = {
    'about': 'A lake in the old town.',
    'expect': ['Joggers at dawn'],
    'crowd': 'very busy',
    'crowdNote': 'Quiet before 7.',
    'best': 'Early morning',
    'takes': '1 hour',
    'tips': ['Carry water'],
  };

  @override
  Future<PlaceGuide?> placeGuide(PlaceAsk ask) async =>
      PlaceGuide.maybe(guideJson);

  @override
  Future<PlanView> itemGuide(String id, String itemId) async {
    guided.add(itemId);
    return plan(id);
  }

  Referrals referred = const Referrals(shareUrl: 'https://th.test/join');

  @override
  Future<Referrals> referrals() async => referred;

  @override
  Future<void> refer(Map<String, dynamic> body) async {
    referred = Referrals(
      shareUrl: referred.shareUrl,
      items: [Referral(name: '${body['name']}', stage: 'sent')],
    );
    added.add(body);
  }

  final opened = <(String, String, String)>[];

  final asked = <NearbyAsk>[];

  @override
  Future<NearbyPlaces> nearby(NearbyAsk ask) async {
    asked.add(ask);
    return NearbyPlaces.fromJson({
      'source': 'google',
      'similar': ask.stays && ask.name.isNotEmpty,
      'items': [
        for (final name
            in ask.stays
                ? ['Lakeside Boutique', 'Silk Street Hotel']
                : ['Temple of Literature', 'Water Puppet Theatre'])
          {
            'placeId': 'g-$name',
            'name': name,
            'address': '${ask.place} centre',
            'lat': 21.03,
            'lng': 105.85,
            'rating': 4.6,
            'ratingCount': 1240,
            'distanceM': ask.around ? 820 : null,
            'mapsUrl': 'https://maps.google.com/?cid=1',
            'photoName': '',
            'bookAt': [
              {
                'partner': ask.stays ? 'Booking.com' : 'GetYourGuide',
                'note': 'Search for $name',
                'affiliate': !ask.stays,
                'go': {'partner': ask.stays ? 'booking' : 'getyourguide'},
              },
            ],
          },
      ],
    });
  }

  /// Off unless a test turns it on, like the server without a price partner.
  bool priced = false;

  @override
  Future<Deals> deals(NearbyAsk ask) async => Deals.fromJson({
    'partner': 'Viator',
    'affiliate': true,
    'items': [
      if (priced) ...[
        {
          'title': 'Ha Long Bay in a day',
          'price': 2100,
          'priceBefore': 2800,
          'currency': 'INR',
          'rating': 4.62,
          'ratingCount': 606,
          'duration': '7 hours',
          'go': {'partner': 'viator', 'product': 'A1'},
        },
        {
          'title': 'Street food walk',
          'price': 1450,
          'currency': 'INR',
          'go': {'partner': 'viator', 'product': 'A2'},
        },
        // No price: left out, never guessed.
        {
          'title': 'Mystery tour',
          'go': {'partner': 'viator', 'product': 'A3'},
        },
      ],
    ],
  });

  @override
  Future<String> partnerUrl(
    BookingLink link, {
    required String surface,
    String tripId = '',
    String itemId = '',
  }) async {
    opened.add((link.partner, surface, tripId));
    return 'https://partner.test/${link.go['partner']}';
  }

  @override
  Future<FlightSearch> flightSearch(Answers answers, String from) async =>
      FlightSearch.fromJson({
        'from': from,
        'to': 'HAN',
        'back': 'HAN',
        'links': [
          {
            'partner': 'Aviasales',
            'note': '$from to HAN',
            'go': {'partner': 'aviasales', 'from': from, 'to': 'HAN'},
          },
        ],
      });

  @override
  Future<DayOffers> dayOffers(String id, int day) async {
    Map<String, dynamic> offer(
      String id,
      String tab,
      String kind,
      String title,
      double price,
    ) => {
      'id': 'hanoi-$id',
      'tab': tab,
      'kind': kind,
      'title': title,
      'sub': 'Partner · 3 hours',
      'partner': 'Activity partner A',
      'saving': 'Member price',
      'price': price,
    };
    return DayOffers.fromJson({
      'place': 'Hanoi',
      'stay': 'Old quarter boutique hotel',
      'picksTitle': 'Near Old quarter boutique hotel',
      'picks': [
        offer(
          'act-a',
          'Activities',
          'Activity',
          'Hanoi street food by scooter',
          4900,
        ),
      ],
      'offers': [
        offer(
          'act-a',
          'Activities',
          'Activity',
          'Hanoi street food by scooter',
          4900,
        ),
        offer('stay-a', 'Stays', 'Stay', 'Boutique hotel in Hanoi', 3400),
      ],
      'places': [
        {
          'name': 'Hoan Kiem Lake',
          'sub': 'Free · morning walk',
          'kind': 'Sight',
        },
      ],
      'sample': true,
    });
  }

  @override
  Future<TemplateDetail> template(String id) async => TemplateDetail.fromJson({
    'id': 't1',
    'slug': 'slow-vietnam',
    'title': 'Slow Vietnam',
    'country': 'Vietnam',
    'places': ['Hanoi', 'Hoi An'],
    'cover': 'halong',
    'mood': 'Food',

    'price': 499,
    'source': 'creator',
    'creator': {
      'id': 'u1',
      'username': 'aarav',
      'displayName': 'Aarav Mehta',
      'avatarUrl': 'p1',
    },
    'rating': 4.8,
    'buyers': 12,
    'saves': 30,
    'status': 'live',
    'freeDays': 2,
    'unlocked': false,
    'stops': [],
    'days': [
      {
        'n': 1,
        'title': 'Old quarter',
        'sub': 'Stay: Hotel',
        'locked': false,
        'items': [
          {'name': 'Egg coffee', 'sub': 'Cafe Giang', 'kind': 'Food', 'time': '09:30'},
          {'name': 'https://www.instagram.com/reel/a', 'sub': '', 'kind': 'Reel'},
        ],
      },
      {'n': 2, 'title': 'Bay', 'sub': '', 'locked': false, 'items': []},
      {
        'n': 3,
        'title': 'Unlocks with the plan',
        'sub': 'Stays, timings and tips',
        'locked': true,
        'items': [],
      },
    ],
    'perks': ['Day-by-day plan you can change with Niya, our AI'],
  });
}

class _FakeStudio extends StudioApi {
  _FakeStudio() : super(Dio());

  @override
  Future<Json> summary() async => {
    'stats': {'views': 1200, 'unlocks': 3, 'trips': 2},
    'earnings': {'total': 1197.6, 'rows': [], 'note': ''},
    'todos': [
      {
        'mark': 'DEAL',
        'title': '2 brand offers',
        'sub': 'Brand partner A · sunscreen',
        'go': 'shop:Marketplace',
      },
      {
        'mark': 'DRAFT',
        'title': 'Slow Vietnam is a draft',
        'sub': 'Price it and publish',
        'go': 'trip',
        'ref': 't1',
      },
    ],
  };

  @override
  Future<Json> setup() async => {
    'status': 'onboarding',
    'seen': '',
    'steps': [
      {'key': 'page', 'done': true},
      {'key': 'services', 'done': false},
    ],
    'done': 1,
    'total': 2,
    'paymentsOpen': false,
  };

  @override
  Future<List<Json>> trips() async => [];

  @override
  Future<Json> layout() async => {
    'sections': ['feat', 'group', 'trips', 'gear', 'help', 'reels'],
    'hidden': ['reels'],
    'featuredTemplateId': null,
    'reelLinks': {},
  };

  @override
  Future<List<Json>> products() async => [
    {
      'id': 'pr1',
      'title': 'Reef-safe sunscreen',
      'category': 'Toiletries',
      'partner': 'brand.example',
      'commissionPct': 10,
      'listed': true,
      'boosted': false,
      'boostedUntil': null,
      'clicks': 4,
      'sales': 1,
    },
  ];

  @override
  Future<List<Json>> offers() async => [
    {
      'id': 'o1',
      'brand': 'Brand partner A · sunscreen',
      'title': '₹8,000 for one reel',
      'terms': 'Post by 15 Jan',
      'status': 'pending',
      'sample': true,
    },
  ];
}

class _SignedIn extends SessionController {
  @override
  Future<Session?> build() async => const Session(
    token: 't',
    refreshToken: 'r',
    role: SessionRole.tcc,
    username: 'aarav',
    displayName: 'Aarav Mehta',
  );
}

class _NoneSkipped extends SkippedSteps {
  _NoneSkipped(super.planId);
  @override
  Future<Set<String>> build() async => {};
}

/// Hanoi has a page, and what is added stays.
class _GuidedPlanner extends _FixedPlanner {
  _GuidedPlanner(super.json);

  @override
  Future<GuidePage> guidePage(
    String id, {
    GuideKind kind = GuideKind.place,
  }) async => GuidePage.fromJson(
    ((jsonDecode(File('test/fixtures/place_pages.json').readAsStringSync())
                as Map)['place']
            as Map)
        .cast<String, dynamic>(),
    kind: kind,
  );

  @override
  Future<PlaceSearchResult> searchAround(
    String destination,
    String place,
    String q, {
    String kind = '',
  }) async => throw Exception('no');

  @override
  Future<PlanView> addItem(String id, Map<String, dynamic> body) {
    (((this.json['days'] as List)[(body['day'] as int) - 1] as Map)['items'] as List)
        .add({...body, 'id': 'new${added.length}', 'booking': 'none'});
    return super.addItem(id, body);
  }
}

/// A booking email shared from another app.
class _Shared extends SharedBooking {
  _Shared(this.text);
  final String text;
  @override
  SharedIn? build() => SharedIn(text: text);
}

Widget _app(
  Widget child, {
  PlannerRepository? planner,
  StudioApi? studio,
  Ear? ear,
  String shared = '',
}) => ProviderScope(
  overrides: [
    if (shared.isNotEmpty)
      sharedBookingProvider.overrideWith(() => _Shared(shared)),
    if (ear != null) earProvider.overrideWithValue(ear),
    sessionProvider.overrideWith(_SignedIn.new),
    if (planner != null) plannerRepositoryProvider.overrideWithValue(planner),
    if (studio != null) studioApiProvider.overrideWithValue(studio),
    skippedStepsProvider.overrideWith2(_NoneSkipped.new),
  ],
  child: MaterialApp(home: child),
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Holds [item] and carries it to [y] in small steps.
Future<void> _dragTo(WidgetTester tester, Finder item, double y) async {
  final from = tester.getCenter(item);
  final hold = await tester.startGesture(from);
  await tester.pump(const Duration(milliseconds: 700));
  for (var i = 0; i < 8; i++) {
    await hold.moveBy(Offset(0, (y - from.dy) / 8));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await hold.up();
  await _settle(tester);
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('PlanView.fromJson', () {
    test('reads days, items and bookable items', () {
      final plan = PlanView.fromJson(_planJson());
      expect(plan.days, hasLength(2));
      expect(plan.days.first.items.first.kind, 'Flight');
      expect(plan.bookable.map((i) => i.id), ['i1', 'i2']);
      expect(plan.summary.countdown, '75 days to go');
    });
  });

  testWidgets('all days in one scroll; books through a partner', (
    tester,
  ) async {
    _phone(tester);
    final planner = _FakePlanner();
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 1), planner: planner),
    );
    await _settle(tester);

    expect(find.text('Vietnam'), findsOneWidget);
    expect(find.text('BLR to HAN'), findsOneWidget);
    expect(find.byTooltip('Add to day 1'), findsOneWidget);
    expect(find.byTooltip('Add to day 2'), findsOneWidget);
    expect(find.text('Get ideas'), findsOneWidget);

    await tester.ensureVisible(find.text('Book').first);
    await tester.tap(find.text('Book').first);
    await _settle(tester);
    expect(find.textContaining('partner A'), findsNothing);
    final booked = find.text('I booked it: add my ticket');
    await tester.ensureVisible(booked);
    await tester.tap(booked);
    await _settle(tester);
    expect(planner.flight, 'attached');
    // It goes on to the booking itself, to add the ticket.
    expect(find.text('TICKETS AND VOUCHERS'), findsOneWidget);
    Navigator.of(tester.element(find.text('TICKETS AND VOUCHERS'))).pop();
    await _settle(tester);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

    await tester.tap(find.text('Checklist'));
    await _settle(tester);
    expect(find.text('Vietnam e-Visa'), findsOneWidget);
  });

  testWidgets('the weather sits under each day and its date', (tester) async {
    _phone(tester);
    final json = _planJson();
    for (final (i, d) in (json['days'] as List).indexed) {
      (d as Map)['date'] = '2027-01-1${i + 2}';
    }
    final planner = _FixedPlanner(json)
      ..skies = {
        'days': [
          {'n': 1, 'place': 'Hanoi', 'kind': 'forecast', 'sky': 'rain', 'high': 23, 'low': 16, 'words': 'Light rain', 'rainChance': 60},
          {'n': 2, 'place': 'Hanoi', 'kind': 'usual', 'sky': 'sun', 'high': 21, 'low': 14, 'words': 'Mostly dry', 'month': 'January'},
        ],
        'sources': [
          {'label': 'Source: Includes weather data from Google.', 'url': ''},
        ],
      };
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 1), planner: planner),
    );
    await _settle(tester);
    expect(find.text('23°'), findsOneWidget);
    expect(find.text('21°'), findsOneWidget);
    final line = find.textContaining('16° to 23°, light rain');
    expect(line, findsOneWidget);
    expect(find.textContaining('60% chance of rain'), findsOneWidget);
    expect(find.textContaining('Usual for January'), findsOneWidget);
    await tester.tap(line);
    await _settle(tester);
    expect(find.text('Weather'), findsOneWidget);
    expect(find.textContaining('average of 25 years'), findsOneWidget);
    expect(find.textContaining('data from Google'), findsNWidgets(2));
  });

  testWidgets('the bar inside a trip shows what is open, and only tabs to viewers', (
    tester,
  ) async {
    _phone(tester);
    final planner = _FakePlanner();
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 2), planner: planner),
    );
    await _settle(tester);
    expect(find.byType(PillNav), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Bookings, \d+ open')), findsOneWidget);
    // "Plan" once more goes back to the overview.
    await tester.tap(find.text('Plan'));
    await _settle(tester);
    expect(find.text('Day by day'), findsOneWidget);
    await tester.tap(find.text('Add').last);
    await _settle(tester);
    expect(find.text('Add to your trip'), findsOneWidget);
  });

  testWidgets('a plan without pinned places opens on a real map of the area', (
    tester,
  ) async {
    _phone(tester);
    final json = _planJson();
    (json['stops'] as List)[0].addAll({'lat': 21.0285, 'lng': 105.8542});
    (json['stops'] as List)[1].addAll({'lat': 20.9101, 'lng': 107.1839});
    (json['days'] as List)[1]['place'] = 'Ha Long Bay';
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 1), planner: _FixedPlanner(json)),
    );
    await _settle(tester);

    RouteMap map() => tester.widget<RouteMap>(find.byType(RouteMap).last);
    // The map stays in place, on the day that is open, and can be put away.
    await tester.tap(find.byTooltip('Hide the map'));
    await _settle(tester);
    expect(find.byType(RouteMap), findsNothing);
    await tester.tap(find.text('Show the map'));
    await _settle(tester);
    expect(map().points.map((p) => (p.label, p.number, p.area)), [
      ('Hanoi', null, true),
    ]);

    // The full map has every day, and stays up to date.
    await tester.tap(find.byTooltip('Open the full map'));
    await _settle(tester);
    await tester.tap(find.text('Day 2').last);
    await _settle(tester);
    expect(map().points.single.label, 'Ha Long Bay');
    // The whole trip is its places, joined in the order you get there.
    await tester.tap(find.text('Whole trip'));
    await _settle(tester);
    expect(map().points.map((p) => (p.label, p.number, p.named)), [
      ('Hanoi', 1, true),
      ('Ha Long Bay', 2, true),
    ]);
    expect(map().connected, isTrue);
  });

  testWidgets('a trip opens on its overview, before Day 1', (tester) async {
    _phone(tester);
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1'), planner: _FakePlanner()),
    );
    await _settle(tester);
    expect(find.text('Hanoi → Ha Long Bay → Hoi An'), findsOneWidget);
    expect(find.text('0 of 6 booked'), findsOneWidget);
    expect(find.text('0 of 1 ready'), findsOneWidget);
    expect(find.text('Next: Vietnam e-Visa'), findsOneWidget);
    expect(find.text('2 nights'), findsOneWidget);
    expect(find.text('BLR to HAN, Old quarter boutique hotel'), findsOneWidget);
    expect(find.byTooltip('Add to day 1'), findsNothing);

    // Each line opens its day; the first chip brings the overview back.
    final empty = find.text('Free so far. Tap to add something.');
    await tester.ensureVisible(empty);
    await tester.tap(empty);
    await _settle(tester);
    expect(find.byTooltip('Add to day 2'), findsOneWidget);
    expect(find.text('Your route'), findsNothing);
    await tester.tap(find.text('Overview'));
    await _settle(tester);
    expect(find.text('Your route'), findsOneWidget);
    expect(find.text('View itinerary'), findsOneWidget);
  });

  testWidgets('the Back button of the phone stays in the app', (tester) async {
    _phone(tester);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('HOME')),
        GoRoute(path: '/trips', builder: (_, _) => const Text('TRIPS')),
        GoRoute(
          path: '/trips/plan/:id',
          builder: (_, s) => PlanScreen(id: s.pathParameters['id']!),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          plannerRepositoryProvider.overrideWithValue(_FakePlanner()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    // Just made: nothing is behind it.
    router.go('/trips/plan/p1');
    await _settle(tester);
    expect(await tester.binding.handlePopRoute(), isTrue);
    await _settle(tester);
    expect(find.text('TRIPS'), findsOneWidget);
    // Opened from a page: back to that page.
    router.go('/');
    await _settle(tester);
    router.push('/trips/plan/p1');
    await _settle(tester);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('the name of a stop leads to all about the place', (
    tester,
  ) async {
    _phone(tester);
    final json = _planJson();
    final stops = json['stops'] as List;
    (stops[0] as Map)['page'] = {
      'id': 'bali',
      'name': 'Bali',
      'kind': 'place',
    };
    (stops[1] as Map)['page'] = {
      'id': 'ha-long-bay',
      'name': 'Ha Long Bay',
      'kind': 'place',
    };
    final went = <Uri>[];
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const PlanScreen(id: 'p1', day: 1)),
        GoRoute(
          path: '/place/:id',
          builder: (_, s) {
            went.add(s.uri);
            return const SizedBox();
          },
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_SignedIn.new),
          plannerRepositoryProvider.overrideWithValue(_FixedPlanner(json)),
          skippedStepsProvider.overrideWith2(_NoneSkipped.new),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await _settle(tester);
    // Its own name is not said twice, that of the island is.
    final card = find.bySemanticsLabel('Explore Bali');
    expect(card, findsOneWidget);
    expect(find.textContaining('Explore Ha Long Bay'), findsNothing);
    expect(find.text('Day 1 of 2, Sat 6 Mar'), findsOneWidget);
    await tester.ensureVisible(card);
    await _settle(tester);
    await tester.tap(card);
    await _settle(tester);
    expect(went.last.path, '/place/bali');
    expect(went.last.queryParameters, {
      'trip': 'p1',
      'day': '1',
      'town': 'Hanoi',
      'month': '3',
    });
  });

  testWidgets('Edit on a day of the itinerary opens that day of the plan', (
    tester,
  ) async {
    _phone(tester);
    final json = _planJson();
    final days = json['days'] as List;
    for (final d in days) {
      (d as Map)['items'] = [
        for (var i = 0; i < 9; i++)
          {
            'id': 'd${d['n']}-$i',
            'day': d['n'],
            'time': '',
            'kind': 'Place',
            'title': 'Stop ${d['n']}-$i',
            'sub': '',
            'price': 0,
            'booking': 'none',
          },
      ];
    }
    final router = GoRouter(
      initialLocation: '/trips/plan/p1',
      routes: [
        GoRoute(
          path: '/trips/plan/:id',
          builder: (_, s) => PlanScreen(id: s.pathParameters['id']!),
          routes: [
            GoRoute(
              path: 'view',
              builder: (_, s) => ItineraryView(planId: s.pathParameters['id']!),
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_SignedIn.new),
          plannerRepositoryProvider.overrideWithValue(_FixedPlanner(json)),
          skippedStepsProvider.overrideWith2(_NoneSkipped.new),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await _settle(tester);
    await tester.tap(find.text('View itinerary'));
    await _settle(tester);
    await tester.tap(find.text('Day 2').last);
    await _settle(tester);
    await tester.tap(find.text('Edit day 2'));
    await _settle(tester);
    expect(find.byType(ItineraryView), findsNothing);
    expect(tester.widget<DayStrip>(find.byType(DayStrip)).selected, 2);
    // Right under the map, not somewhere down the page.
    final map = tester.getBottomLeft(find.byType(PlanMapCard)).dy;
    expect(tester.getTopLeft(find.text('Stop 2-0')).dy - map, lessThan(140));
  });

  testWidgets('things to do arrive in the open Add sheet, also when slow', (
    tester,
  ) async {
    _phone(tester);
    await tester.pumpWidget(
      _app(
        const PlanScreen(id: 'p1', day: 1),
        planner: _SlowOffers(_planJson()),
      ),
    );
    await _settle(tester);
    await tester.tap(find.text('Add').last);
    await _settle(tester);
    // Long enough for the page behind the sheet to have been redrawn.
    await tester.pump(const Duration(seconds: 1));
    await _settle(tester);
    await tester.tap(find.text('Things to do'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.text('Hanoi street food by scooter'), findsOneWidget);
    expect(find.byType(HueLoading), findsNothing);
  });

  testWidgets('going back to day 1 shows its place, not only the day', (
    tester,
  ) async {
    _phone(tester);
    final json = _planJson();
    for (final d in json['days'] as List) {
      (d as Map)['items'] = [
        for (var i = 0; i < 9; i++)
          {
            'id': 'd${d['n']}-$i',
            'day': d['n'],
            'time': '',
            'kind': 'Place',
            'title': 'Stop ${d['n']}-$i',
            'sub': '',
            'price': 0,
            'booking': 'none',
          },
      ];
    }
    await tester.pumpWidget(
      _app(
        const PlanScreen(id: 'p1', day: 1),
        planner: _FixedPlanner(json),
      ),
    );
    await _settle(tester);
    Finder chip(int n) => find.descendant(
      of: find.byType(DayStrip),
      matching: find.textContaining('Day $n'),
    );
    await tester.tap(chip(2).first);
    await _settle(tester);
    await tester.tap(chip(1).first);
    await _settle(tester);
    final map = tester.getBottomLeft(find.byType(PlanMapCard)).dy;
    final head = tester.getTopLeft(find.byType(StopHead).first).dy;
    expect(head, greaterThanOrEqualTo(map));
  });

  testWidgets('an activity shows Klook and GetYourGuide until it is booked', (
    tester,
  ) async {
    _phone(tester);
    final json = _planJson();
    final item = <String, dynamic>{
      'id': 'a1',
      'day': 2,
      'time': '',
      'kind': 'Activity',
      'title': 'Floating market morning trip',
      'sub': 'Half or full day',
      'price': 4900,
      'booking': 'to_book',
      'bookAt': [
        {
          'partner': 'Klook',
          'note': 'Results for “Bangkok floating market”',
          'go': {'partner': 'klook', 'words': 'x'},
          'affiliate': false,
        },
        {
          'partner': 'GetYourGuide',
          'note': 'Tours and tickets in Bangkok',
          'go': {'partner': 'getyourguide', 'place': 'Bangkok'},
          'affiliate': true,
        },
      ],
    };
    ((json['days'] as List)[1]['items'] as List).add(item);
    final opened = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (call) async {
        if (call.method == 'launch') {
          opened.add((call.arguments as Map)['url'] as String);
        }
        return true;
      },
    );
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 2), planner: _FixedPlanner(json)),
    );
    await _settle(tester);
    // The day is named after it; the item is under that.
    final row = find.text('Floating market morning trip').last;
    await tester.ensureVisible(row);
    await _settle(tester);
    await tester.tap(row);
    await _settle(tester);
    expect(find.text('Klook'), findsOneWidget);
    expect(find.text('GetYourGuide'), findsOneWidget);
    expect(find.textContaining('may earn a commission'), findsOneWidget);
    // The one we work with comes first, with one clear button.
    expect(
      tester.getTopLeft(find.text('GetYourGuide')).dy,
      lessThan(tester.getTopLeft(find.text('Klook')).dy),
    );
    await tester.ensureVisible(find.text('Klook'));
    await _settle(tester);
    await tester.tap(find.text('Klook'));
    await _settle(tester);
    expect(opened.single, 'https://partner.test/klook');
    expect(find.textContaining('Booked on Klook?'), findsOneWidget);

    // The Book button leads to the same two, not to stand-in partners.
    Navigator.of(tester.element(find.text('Klook'))).pop();
    await _settle(tester);
    await tester.tap(find.text('Book').last);
    await _settle(tester);
    expect(find.text('Klook'), findsOneWidget);
    expect(find.textContaining('partner A'), findsNothing);
  });

  testWidgets('flights are searched on a partner, from any home airport', (
    tester,
  ) async {
    _phone(tester);
    final planner = _FakePlanner();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (call) async => true,
    );
    late BuildContext context;
    final plan = await planner.plan('p1');
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
        planner: planner,
      ),
    );
    await _settle(tester);
    final booked = showFlightSheet(context, plan);
    await _settle(tester);
    await tester.tap(find.text('Delhi'));
    await _settle(tester);
    expect(find.text('DEL to HAN and back'), findsOneWidget);
    expect(find.textContaining('₹'), findsNothing);
    await tester.tap(find.text('Aviasales'));
    await _settle(tester);
    expect(planner.opened.single, ('Aviasales', 'find-flights', 'p1'));
    expect(find.textContaining('Booked on Aviasales?'), findsOneWidget);
    final done = find.text('I booked them: add my tickets');
    await tester.ensureVisible(done);
    await tester.tap(done);
    await _settle(tester);
    expect(await booked, isTrue);
  });

  testWidgets('the money line works out what to take, and who sells it', (
    tester,
  ) async {
    _phone(tester);
    final json = _planJson()
      ..['checks'] = [
        {
          'key': 'money-sim',
          'title': 'Money for the trip',
          'sub': 'Cash and card',
          'spending': {'perDay': 4000, 'days': 7, 'people': 2},
          'partnersTitle': 'Buy forex',
          'partners': [
            {
              'partner': 'BookMyForex',
              'note': 'Forex card or cash',
              'affiliate': true,
              'go': {'partner': 'bookmyforex'},
            },
          ],
        },
      ];
    await tester.pumpWidget(
      _app(
        const PlanScreen(id: 'p1', tab: 'Before you go'),
        planner: _FixedPlanner(json),
      ),
    );
    await _settle(tester);
    await tester.tap(find.text('Money for the trip'));
    await _settle(tester);
    expect(find.text('BUY FOREX'), findsOneWidget);
    expect(find.text('About ₹56,000 to spend'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Spend more a day'));
    await tester.tap(find.byTooltip('Spend more a day'));
    await _settle(tester);
    expect(find.text('About ₹63,000 to spend'), findsOneWidget);
    expect(find.text('BookMyForex'), findsOneWidget);
    expect(find.textContaining('may earn a commission'), findsOneWidget);
  });

  testWidgets('one next step at a time, and it can be skipped', (tester) async {
    _phone(tester);
    final json = _planJson()
      ..['todo'] = [
        {'kind': 'Flight', 'place': 'Hanoi', 'day': 1},
        {'kind': 'Stay', 'place': 'Hanoi', 'day': 1, 'nights': 2},
      ];
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1'), planner: _FixedPlanner(json)),
    );
    await _settle(tester);
    expect(find.text('Are your flights booked?'), findsOneWidget);
    expect(find.text('Is your stay in Hanoi booked?'), findsNothing);
    await tester.tap(find.text('Skip for now'));
    await _settle(tester);
    expect(find.text('Are your flights booked?'), findsNothing);
    expect(find.text('Is your stay in Hanoi booked?'), findsOneWidget);
    await tester.tap(find.text('Skip for now'));
    await _settle(tester);
    expect(find.text('Plan it with the others'), findsOneWidget);
  });

  testWidgets('inside India the journey is a way to pick, not a flight', (
    tester,
  ) async {
    _phone(tester);
    const modes = ['Flight', 'Train', 'Bus', 'Drive', 'Taxi'];
    Map<String, dynamic> leg(String mode) => {
      'kind': 'Flight',
      'place': 'Kochi',
      'day': 1,
      'leg': 'there',
      'mode': mode,
      'modes': modes,
    };
    final json = _planJson()..['todo'] = [leg('')];
    final planner = _JourneyPlanner(json, (mode) => leg(mode));
    await tester.pumpWidget(_app(const PlanScreen(id: 'p1'), planner: planner));
    await _settle(tester);
    expect(find.text('Are your flights booked?'), findsNothing);
    expect(find.text('How are you getting to Kochi?'), findsOneWidget);
    await tester.tap(find.text('Pick a way'));
    await _settle(tester);
    expect(find.text('Drive yourself'), findsOneWidget);
    await tester.tap(find.text('Bus'));
    await _settle(tester);
    expect(planner.journeys, [('there', 'Bus', false)]);
    await tester.ensureVisible(find.text('It is booked'));
    await tester.tap(find.text('It is booked'));
    await _settle(tester);
    expect(planner.journeys.last, ('there', 'Bus', true));
  });

  testWidgets('priced tours show the real price and open on a second tap', (
    tester,
  ) async {
    _phone(tester);
    final planner = _FakePlanner()..priced = true;
    await tester.pumpWidget(
      _app(
        const Scaffold(
          body: SingleChildScrollView(
            child: NearbyRail(
              ask: NearbyAsk(
                want: 'do',
                destination: 'Vietnam',
                place: 'Hanoi',
              ),
              surface: 'test',
            ),
          ),
        ),
        planner: planner,
      ),
    );
    await _settle(tester);
    expect(find.text('Tours and prices in Hanoi'), findsOneWidget);
    expect(find.text('25% off'), findsOneWidget);
    expect(find.textContaining('From ₹2,100'), findsOneWidget);
    expect(find.textContaining('₹2,800'), findsOneWidget);
    expect(find.text('4.6 (606) · 7 hours'), findsOneWidget);
    expect(find.text('Mystery tour', skipOffstage: false), findsNothing);
    expect(find.textContaining('may earn a commission'), findsOneWidget);
    await tester.tap(find.text('Ha Long Bay in a day'));
    await _settle(tester);
    expect(planner.opened, isEmpty);
    await tester.tap(find.text('Viator'));
    await _settle(tester);
    expect(planner.opened, [('Viator', 'test-deal', '')]);
  });

  test('a tap on the price card keeps their page and adds our click', () {
    final page = Uri.parse(
      'https://www.getyourguide.com/krabi-l2174/x-t843710/?partner_id=P&cmp=th-price-card&date_from=2026-12-24',
    );
    final counted = Uri.parse(
      'https://www.getyourguide.com/krabi-l2174/?partner_id=P&cmp=th123',
    );
    expect(withClick(page, counted).queryParameters, {
      'partner_id': 'P',
      'cmp': 'th123',
      'date_from': '2026-12-24',
    });
    expect(isPartnerPage(page), isTrue);
    expect(
      isPartnerPage(Uri.parse('https://getyourguide.com.evil.test/')),
      isFalse,
    );
    expect(isPartnerPage(Uri.parse('http://www.getyourguide.com/')), isFalse);
  });

  testWidgets('a stay to book shows similar stays; a booked one does not', (
    tester,
  ) async {
    _phone(tester);
    final open = _FakePlanner();
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 1), planner: open),
    );
    await _settle(tester);
    open.asked.clear();
    showItemSheet(
      tester.element(find.byType(PlanScreen)),
      tester.state<ConsumerState>(find.byType(PlanScreen)).ref,
      'p1',
      'i2',
    );
    await _settle(tester);
    final stay = open.asked.firstWhere((a) => a.stays);
    expect(stay.name, 'Old quarter boutique hotel');
    expect(stay.adults, greaterThan(0));
    expect((stay.start, stay.end), ('2027-03-06', '2027-03-07'));
    expect(find.text('Lakeside Boutique', skipOffstage: false), findsOneWidget);
    await tester.ensureVisible(
      find.text('Lakeside Boutique', skipOffstage: false),
    );
    await _settle(tester);
    expect(find.text('Photos and ratings: Google Maps'), findsWidgets);
    expect(find.text('4.6 (1.2k)'), findsWidgets);
    await tester.tap(find.text('Lakeside Boutique'));
    await _settle(tester);
    // Its own page first: nothing opens a partner without a tap there.
    expect(open.opened, isEmpty);
    expect(find.text('CHECK ROOMS AND PRICES ON'), findsOneWidget);
    await tester.tap(find.text('Booking.com'));
    await _settle(tester);
    expect(open.opened, [('Booking.com', 'item-nearby-stay', 'p1')]);

    // It can take the place of the one nobody booked.
    await tester.tap(find.text('Add as my stay'));
    await _settle(tester);
    expect(find.text('Which nights?'), findsOneWidget);
    expect(
      find.text('Instead of Old quarter boutique hotel, not booked yet'),
      findsOneWidget,
    );
    await tester.tap(find.text('Add as my stay'));
    await _settle(tester);
    expect(open.added.single, containsPair('kind', 'Stay'));
    expect(open.added.single, containsPair('replaces', 'i2'));
    expect(open.added.single, containsPair('booking', 'to_book'));
    expect(open.added.single['details'], {'nights': 1});

    await tester.pumpWidget(const SizedBox());
    final booked = _FakeThaiPlanner();
    await tester.pumpWidget(_app(const PlanScreen(id: 'p1'), planner: booked));
    await _settle(tester);
    booked.asked.clear();
    showItemSheet(
      tester.element(find.byType(PlanScreen)),
      tester.state<ConsumerState>(find.byType(PlanScreen)).ref,
      'p1',
      'i2',
    );
    await _settle(tester);
    expect(booked.asked.single.stays, isFalse);
    expect(booked.asked.single.lat, 13.74);
    expect(
      find.text('Things to do near your stay', skipOffstage: false),
      findsOneWidget,
    );
    expect(find.text('820 m away', skipOffstage: false), findsNothing);
    expect(
      find.text('4.6 (1.2k) · 850 m away', skipOffstage: false),
      findsWidgets,
    );
  });

  testWidgets('getting there: what a ride costs about, and whose fares', (
    tester,
  ) async {
    _phone(tester);
    final json = _planJson();
    final first = (json['days'] as List).first as Map<String, dynamic>;
    Map<String, dynamic> way(String mode, [Map<String, String> more = const {}]) => {
      'mode': mode,
      'kind': 'Commute',
      'title': '$mode to Kadri Temple',
      'sub': '2.4 km, about 7 min without traffic',
      'url': 'https://www.google.com/maps/dir/',
      ...more,
    };
    first['hops'] = [
      {
        'from': 'i1',
        'to': 'i2',
        'options': [
          way('Taxi', {
            'cost': '₹100 to ₹145',
            'costFrom': 'the official fares in Karnataka',
          }),
          way('Tuk tuk', {
            'cost': '₹60 to ₹75',
            'costFrom': 'the official fares in Dakshina Kannada',
          }),
          way('Drive', {'tip': 'Your own car or a hired one'}),
          way('Train'),
          way('Walk'),
        ],
      },
    ];
    final repo = _FixedPlanner(json);
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 1), planner: repo),
    );
    await _settle(tester);
    final line = find.text('Taxi, 2.4 km, about 7 min');
    await tester.ensureVisible(line);
    await _settle(tester);
    await tester.tap(line);
    await _settle(tester);
    expect(find.text('About ₹60 to ₹75'), findsOneWidget);
    expect(find.text('Your own car or a hired one'), findsOneWidget);
    expect(find.byIcon(Icons.electric_rickshaw_rounded), findsOneWidget);
    expect(find.byIcon(Icons.train_rounded), findsOneWidget);
    expect(
      find.textContaining(
        'from the official fares in Karnataka and the official fares in Dakshina Kannada.',
      ),
      findsOneWidget,
    );
    // SNAP
    // The day keeps the cost with the ride.
    await tester.tap(find.byTooltip('Add Tuk tuk to Kadri Temple'));
    await _settle(tester);
    expect(
      repo.added.single['sub'],
      '2.4 km, about 7 min without traffic, about ₹60 to ₹75',
    );
  });

  test('a ride on a day shows how they go', () {
    String mark(String title, [String kind = 'Commute']) =>
        PlanItem.fromJson({'id': 'x', 'kind': kind, 'title': title}).mark;
    expect(mark('Tuk tuk to Kadri Temple'), 'Tuk tuk');
    expect(mark('Metro or train to Wat Pho'), 'Metro');
    expect(mark('Taxi or tuk-tuk to Wat Pho'), 'Taxi');
    expect(mark('Drive to Udupi'), 'Commute');
    expect(mark('Train to Busan', 'Sight'), 'Sight');
    expect(mark('Walk to the pier', 'Note'), 'Note');
  });

  testWidgets('between two stops: how to get there, and a note', (
    tester,
  ) async {
    _phone(tester);
    final json = _planJson();
    final first = (json['days'] as List).first as Map<String, dynamic>;
    first['hops'] = [
      {
        'from': 'i1',
        'to': 'i2',
        'options': [
          for (final mode in ['Taxi', 'Public transport'])
            {
              'mode': mode,
              'kind': 'Commute',
              'title': '$mode to the hotel',
              'sub': '27 km, about 45 min',
              'url': 'https://www.google.com/maps/dir/',
            },
        ],
      },
    ];
    final repo = _FixedPlanner(json);
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 1), planner: repo),
    );
    await _settle(tester);
    final way = find.text('Taxi, 27 km, about 45 min');
    await tester.ensureVisible(way);
    await _settle(tester);
    await tester.tap(way);
    await _settle(tester);
    expect(
      find.text('BLR to HAN to Old quarter boutique hotel'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Add Public transport to the hotel'));
    await _settle(tester);
    expect(repo.added.single, containsPair('kind', 'Commute'));
    expect(repo.added.single, containsPair('at', 1));

    // The + asks what goes there first.
    await tester.tap(find.bySemanticsLabel('Add after BLR to HAN'));
    await _settle(tester);
    for (final t in ['A place', 'A way to get there', 'A note', 'Something else']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    await tester.tap(find.text('A note'));
    await _settle(tester);
    expect(find.text('After BLR to HAN'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Buy a SIM card');
    await tester.pump();
    await tester.tap(find.text('Add the note to day 1'));
    await _settle(tester);
    expect(repo.added.last, {
      'day': 1,
      'kind': 'Note',
      'title': 'Buy a SIM card',
      'time': '',
      'source': 'note',
      'at': 1,
    });

    // On another day the place between those two means nothing.
    await tester.ensureVisible(find.text('More'));
    await tester.tap(find.text('More'));
    await _settle(tester);
    await tester.tap(find.text('Note'));
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^Day 2,')).last);
    await _settle(tester);
    await tester.enterText(find.byType(TextField).last, 'Sleep in');
    await tester.pump();
    await tester.tap(find.text('Add the note to day 2'));
    await _settle(tester);
    expect(repo.added.last, containsPair('day', 2));
    expect(repo.added.last.containsKey('at'), isFalse);
  });

  testWidgets('a flight day runs from home to the airport and on', (
    tester,
  ) async {
    _phone(tester);
    final repo = _NightPlanner(_wholeDaysJson());
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 1), planner: repo),
    );
    await _settle(tester);
    // In this order down the page.
    final rows = [
      'Leave home',
      'Directions, or book a ride',
      'Bengaluru airport',
      'BLR to HAN',
      'Hanoi airport',
      'Taxi, 27 km, about 45 min',
    ].map((t) => tester.getCenter(find.text(t)).dy).toList();
    expect(rows, [...rows]..sort());
    expect(find.text('Be there by 06:00'), findsOneWidget);
    expect(find.text('You land at 14:20'), findsOneWidget);
    await tester.ensureVisible(find.text('Hanoi airport'));
    await _settle(tester);
    await tester.tap(find.text('Taxi, 27 km, about 45 min'));
    await _settle(tester);
    expect(find.text('Hanoi airport to Riverside'), findsOneWidget);
  });

  testWidgets('out again from the stay, and back to it from the +', (
    tester,
  ) async {
    _phone(tester);
    final repo = _NightPlanner(_wholeDaysJson());
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 2), planner: repo),
    );
    await _settle(tester);
    // Dinner is reached from the stay, not from the temple.
    final way = find.text('Walk, 1.1 km, about 15 min').first;
    await tester.ensureVisible(way);
    await _settle(tester);
    await tester.tap(way);
    await _settle(tester);
    expect(find.text('Riverside to Bun cha dinner'), findsOneWidget);
    Navigator.of(tester.element(find.text('Riverside to Bun cha dinner'))).pop();
    await _settle(tester);

    // Next to the way back there is no second one.
    final early = find.bySemanticsLabel('Add after Temple of Literature');
    await Scrollable.ensureVisible(tester.element(early), alignment: .5);
    await _settle(tester);
    await tester.tap(early);
    await _settle(tester);
    expect(find.text('A place'), findsOneWidget);
    expect(find.text('Freshen up, then go out again'), findsNothing);
    Navigator.of(tester.element(find.text('A place'))).pop();
    await _settle(tester);

    // Day 3 leaves for good: back for the bags first, and out again.
    await Scrollable.ensureVisible(
      tester.element(find.bySemanticsLabel('Add after Egg coffee')),
      alignment: .5,
    );
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Add after Egg coffee'));
    await _settle(tester);
    await tester.tap(find.text('Freshen up, then go out again'));
    await _settle(tester);
    expect(repo.added.single, {
      'day': 3,
      'kind': 'Commute',
      'title': 'Back to Riverside',
      'source': 'search',
      'details': {'back': true},
      'at': 1,
    });
    final bags = find.text('Pick up your bags before you leave');
    await tester.ensureVisible(bags);
    await _settle(tester);
    await tester.tap(bags);
    await _settle(tester);
    expect(repo.added.last.containsKey('at'), isFalse);
  });

  test('the line on the map goes back to the stay and on from there', () {
    final json = _wholeDaysJson();
    Map<String, dynamic> at(Object? row, double lat) => {
      ...row as Map<String, dynamic>,
      'place': {'placeId': 'g$lat', 'lat': lat, 'lng': 105.8},
    };
    final days = json['days'] as List;
    final first = days[0] as Map<String, dynamic>;
    first['items'] = [
      for (final i in first['items'] as List)
        (i as Map)['kind'] == 'Stay' ? at(i, 21.03) : i,
    ];
    final second = days[1] as Map<String, dynamic>;
    final [a, b, c, ...] = second['items'] as List;
    second['items'] = [at(a, 21.02), b, at(c, 21.05), {...b as Map, 'id': 'd'}];
    final points = planPoints(PlanView.fromJson(json), 2);
    expect([for (final p in points) p.lat], [21.02, 21.03, 21.05, 21.03]);
    expect([for (final p in points) p.number], [1, null, 2, null]);
    // One dot for the hotel, whatever often they are back.
    expect([for (final p in points) p.again], [false, false, false, true]);
    expect(points[1].byRoad, isFalse);
    expect(joined(points), isTrue);
  });

  test('checking out waits until they were back for the last time', () {
    final json = _wholeDaysJson();
    final last = Map<String, dynamic>.from((json['days'] as List)[2] as Map);
    final items = [...last['items'] as List];
    PlanDay day(List<dynamic> items) =>
        PlanDay.fromJson({...last, 'items': items});
    expect(day(items).checkOutAt, 0);
    final back = {
      ...items.first as Map<String, dynamic>,
      'id': 'x',
      'kind': 'Commute',
      'details': {'back': true},
    };
    expect(day([items.first, back, items.last]).checkOutAt, 2);
    expect(day([items.first, back, items.last]).canGoBackAt(2), isFalse);
    expect(day([items.first, back, items.last]).canGoBackAt(3), isTrue);
  });

  testWidgets('one more day at the end, there or on the way home', (
    tester,
  ) async {
    _phone(tester);
    final repo = _NightPlanner(_wholeDaysJson());
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 3), planner: repo),
    );
    await _settle(tester);
    Future<void> open() async {
      await tester.ensureVisible(find.text('Add a day'));
      await _settle(tester);
      await tester.tap(find.text('Add a day'));
      await _settle(tester);
    }

    await open();
    await tester.tap(find.text('One more day in Hanoi'));
    await _settle(tester);
    expect(repo.said, ['s1 3']);
    await tester.pump(const Duration(seconds: 5));
    await open();
    await tester.tap(find.text('Travel home overnight'));
    await _settle(tester);
    expect(repo.said.last, 'night true');
    expect(find.text('Back home'), findsOneWidget);
    expect(find.text('You travel overnight and get home today.'), findsOneWidget);
    expect(find.text('Add a day'), findsNothing);
  });

  testWidgets('a trip and its days take names', (tester) async {
    _phone(tester);
    final repo = _NightPlanner(_wholeDaysJson());
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 1), planner: repo),
    );
    await _settle(tester);
    await tester.tap(find.text('Vietnam').first);
    await _settle(tester);
    expect(find.text('Name your trip'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('day-name')), 'Mum’s 60th');
    await tester.tap(find.text('Save'));
    await _settle(tester);
    expect(repo.said, ['name Mum’s 60th']);
    expect(find.text('Mum’s 60th'), findsOneWidget);
    await tester.tap(find.byTooltip('Name day 1'));
    await _settle(tester);
    await tester.enterText(find.byKey(const ValueKey('day-name')), 'We land');
    await tester.tap(find.text('Save'));
    await _settle(tester);
    expect(repo.said.last, '1 We land');
  });

  testWidgets('things to do and food have a search of their own', (
    tester,
  ) async {
    _phone(tester);
    final repo = _NightPlanner(_wholeDaysJson());
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 2), planner: repo),
    );
    await _settle(tester);
    await tester.tap(find.text('Add').last);
    await _settle(tester);
    await tester.tap(find.text('Things to do'));
    await _settle(tester);
    // Ideas first, and no search until they type.
    expect(find.text('Hanoi street food by scooter'), findsOneWidget);
    expect(repo.said, isEmpty);
    await tester.enterText(find.byType(TextField).last, 'cooking class');
    await tester.pump(const Duration(milliseconds: 400));
    await _settle(tester);
    expect(repo.said, ['do cooking class']);
    for (final p in ['GetYourGuide', 'Klook', 'Viator', 'Hanoi Cooking Centre']) {
      expect(find.text(p), findsOneWidget, reason: p);
    }
    expect(find.textContaining('may earn a commission'), findsOneWidget);
    expect(find.text('Hanoi street food by scooter'), findsNothing);
    await tester.ensureVisible(find.text('Put “cooking class” on day 2'));
    await _settle(tester);
    await tester.tap(find.text('Put “cooking class” on day 2'));
    await _settle(tester);
    expect(repo.added.single, {
      'day': 2,
      'kind': 'Activity',
      'title': 'cooking class',
      'booking': 'to_book',
      'source': 'search',
    });

    await tester.pump(const Duration(seconds: 5));
    await tester.tap(find.text('Add').last);
    await _settle(tester);
    await tester.tap(find.text('Food'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).last, 'pho');
    await tester.pump(const Duration(milliseconds: 400));
    await _settle(tester);
    expect(repo.said.last, 'eat pho');
    expect(find.text('Klook'), findsNothing);
    await tester.tap(find.byTooltip('Add Pho Thin'));
    await _settle(tester);
    expect(repo.added.last, containsPair('kind', 'Food'));
  });

  testWidgets('a day leaves from the stay, checks out of it and returns to it', (
    tester,
  ) async {
    _phone(tester);
    final repo = _FixedPlanner(_stayPlanJson());
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 2), planner: repo),
    );
    await _settle(tester);
    // Tonight is another hotel, so the morning starts with checking out.
    expect(find.text('Check out of Riverside'), findsOneWidget);
    expect(find.text('By 11:00'), findsOneWidget);
    expect(find.text('Start from Riverside'), findsNothing);
    expect(find.text('Walk, 900 m, about 12 min'), findsOneWidget);
    expect(find.textContaining('Check-in 14:00'), findsWidgets);

    final back = find.text('Return to Lake House');
    await tester.ensureVisible(back);
    await _settle(tester);
    await tester.tap(back);
    await _settle(tester);
    expect(repo.added.single, {
      'day': 2,
      'kind': 'Commute',
      'title': 'Back to Lake House',
      'source': 'search',
      'details': {'back': true},
    });
  });

  testWidgets('everything that goes on a day in one sheet, the stay too', (
    tester,
  ) async {
    _phone(tester);
    final repo = _FixedPlanner(_stayPlanJson());
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 2), planner: repo),
    );
    await _settle(tester);
    await tester.tap(find.text('Add').last);
    await _settle(tester);
    expect(find.text('Search a place in Hanoi'), findsOneWidget);
    for (final t in ['Things to do', 'Food', 'Saved', 'Niya’s ideas', 'Get around']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    expect(find.text('Check in at Lake House'), findsOneWidget);
    expect(find.text('Return to Lake House'), findsWidgets);

    // A new check-out time is saved with the stay.
    await tester.tap(find.text('Check out of Riverside').last);
    await _settle(tester);
    expect(find.text('Check-out time'), findsOneWidget);
    await tester.tap(find.text('Remove the time'));
    await _settle(tester);
    expect(repo.patched, {
      'details': {'checkOut': ''},
    });

    // Into one part and back to all of them.
    await tester.tap(find.text('Note'));
    await _settle(tester);
    expect(find.text('Your note'), findsOneWidget);
    await tester.tap(find.byTooltip('More to add'));
    await _settle(tester);
    expect(find.text('Things to do'), findsOneWidget);
  });

  testWidgets('the best of the place is where things are added to a day', (
    tester,
  ) async {
    _phone(tester);
    // Through text, so that the lists take new items.
    final json =
        jsonDecode(jsonEncode(_planJson())) as Map<String, dynamic>;
    ((json['stops'] as List)[0] as Map)['page'] = {
      'id': 'hanoi',
      'name': 'Hanoi',
      'kind': 'place',
    };
    final planner = _GuidedPlanner(json);
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 1), planner: planner),
    );
    await _settle(tester);
    await tester.tap(find.text('Add').last);
    await _settle(tester);
    await tester.tap(find.text('Things to do'));
    await _settle(tester);
    expect(find.text('THE BEST OF HANOI'), findsOneWidget);
    final lake = find.descendant(
      of: find.byType(BestHere),
      matching: find.text('Hoan Kiem Lake'),
    );
    await tester.tap(lake);
    await _settle(tester);
    // The day was picked already, so it is not asked again.
    await tester.tap(find.text('Add to day 1'));
    await _settle(tester);
    expect(planner.added.single['title'], 'Hoan Kiem Lake');
    expect(planner.added.single['day'], 1);
    // Back where they were, and the card says it.
    expect(find.text('THE BEST OF HANOI'), findsOneWidget);
    expect(find.text('On day 1'), findsOneWidget);
    await tester.tap(lake);
    await _settle(tester);
    expect(find.text('Already on day 1 of your trip'), findsOneWidget);
    expect(find.text('Add to day 1'), findsNothing);
    expect(find.text('Add it once more'), findsOneWidget);
  });

  testWidgets('the itinerary to read: every day, then one day at a time', (
    tester,
  ) async {
    _phone(tester);
    final repo = _FakePlanner();
    await tester.pumpWidget(
      _app(const ItineraryView(planId: 'p1'), planner: repo),
    );
    await _settle(tester);
    expect(find.text('Your 2 days'), findsOneWidget);
    expect(
      find.text('2 nights in Hanoi, 1 night in Ha Long Bay'),
      findsOneWidget,
    );
    expect(find.byTooltip('Add to day 1'), findsNothing);
    // What can be set for the whole trip is right there.
    expect(find.text('Dates'), findsOneWidget);
    expect(find.text('2 places'), findsOneWidget);
    expect(find.text('Edit itinerary'), findsOneWidget);
    await tester.tap(find.text('Day 1'));
    await _settle(tester);
    expect(find.text('Day 1 of 2, Sat 6 Mar, Hanoi'), findsOneWidget);
    expect(find.text('Edit day 1'), findsOneWidget);
    expect(find.text('Flight, 06:40'), findsOneWidget);
    expect(find.text('Carry cash for the night market'), findsOneWidget);
    expect(find.text('Tonight'), findsOneWidget);
    final next = find.text('Next, day 2');
    await tester.ensureVisible(next);
    await tester.tap(next);
    await _settle(tester);
    expect(find.text('Free day in Hanoi'), findsOneWidget);
    // A swipe turns the page too, and the button follows.
    await tester.fling(
      find.text('Nothing planned yet.'),
      const Offset(300, 0),
      1200,
    );
    await _settle(tester);
    expect(find.text('Edit day 1'), findsOneWidget);
  });

  testWidgets('a stop in the list and its pin on the map go together', (
    tester,
  ) async {
    _phone(tester);
    final json = _planJson();
    final items = (json['days'] as List).first['items'] as List;
    Map<String, dynamic> at(double lat, double lng) => {
      'placeId': 'g$lat',
      'lat': lat,
      'lng': lng,
      'address': '',
      'mapsUrl': '',
      'photoName': '',
    };
    items
      ..[0]['place'] = at(21.21, 105.8)
      ..[1]['place'] = at(21.03, 105.85);
    (json['days'] as List).first['hops'] = [
      {
        'from': 'i1',
        'to': 'i2',
        'options': [
          {
            'mode': 'Taxi',
            'kind': 'Commute',
            'title': 'Taxi to the hotel',
            'sub': '900 m, about 12 min',
            'url': 'https://www.google.com/maps/dir/',
          },
        ],
      },
    ];
    await tester.pumpWidget(
      _app(
        const ItineraryView(planId: 'p1', day: 1),
        planner: _FixedPlanner(json),
      ),
    );
    await _settle(tester);
    RouteMap map() => tester.widget<RouteMap>(find.byType(RouteMap));
    expect(map().points.map((p) => (p.id, p.number, p.byRoad)), [
      // You land there, then a car takes you on.
      ('i1', 1, false),
      ('i2', 2, true),
    ]);
    expect(map().active, '');
    await tester.tap(find.text('BLR to HAN'));
    await _settle(tester);
    expect(map().active, 'i1');
    map().onSelect('i2');
    await _settle(tester);
    expect(map().active, 'i2');
    // Another day has no pins, and coming back starts with nothing picked.
    await tester.tap(find.text('Day 2'));
    await _settle(tester);
    expect(find.byType(RouteMap), findsNothing);
    await tester.tap(find.text('Day 1'));
    await _settle(tester);
    expect(map().active, '');
  });

  testWidgets('the overview offers things to do at each stop', (tester) async {
    _phone(tester);
    final repo = _FakePlanner();
    await tester.pumpWidget(_app(const PlanScreen(id: 'p1'), planner: repo));
    await _settle(tester);
    final card = find.text('Temple of Literature');
    await tester.scrollUntilVisible(
      card,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(card);
    await _settle(tester);
    await tester.tap(card);
    await _settle(tester);
    expect(find.textContaining('may earn a commission'), findsOneWidget);
    await tester.tap(find.text('Add to a day'));
    await _settle(tester);
    // Nothing is added before they say which day.
    expect(repo.added, isEmpty);
    expect(find.text('Which day?'), findsOneWidget);
    await tester.tap(find.text('Day 2, Hanoi'));
    await _settle(tester);
    expect(find.text('Added to day 2'), findsOneWidget);
    expect(repo.added.single, {
      'day': 2,
      'kind': 'Activity',
      'title': 'Temple of Literature',
      'source': 'partner',
      'place': {
        'placeId': 'g-Temple of Literature',
        'lat': 21.03,
        'lng': 105.85,
        'address': 'Hanoi centre',
        'mapsUrl': 'https://maps.google.com/?cid=1',
        'photoName': '',
      },
    });
  });

  testWidgets('a place opens on what it is like, then the booking', (
    tester,
  ) async {
    _phone(tester);
    final json = _planJson();
    Map<String, dynamic> sight(String id, String title, Object? guide) => {
      'id': id,
      'day': 2,
      'time': '09:30',
      'kind': 'Sight',
      'title': title,
      'sub': '',
      'price': 0,
      'booking': 'none',
      'details': {'guide': ?guide},
    };
    ((json['days'] as List)[1]['items'] as List).addAll([
      sight('s1', 'Hoan Kiem Lake', _FakePlanner.guideJson),
      sight('s2', 'Corner shrine', null),
    ]);
    final planner = _FixedPlanner(json);
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 2), planner: planner),
    );
    await _settle(tester);
    // What matters is on the plan itself.
    final row = find.text('Very busy · best early morning · 1 hour');
    await tester.ensureVisible(row);
    await _settle(tester);
    await tester.tap(row);
    await _settle(tester);
    expect(find.text('A lake in the old town.'), findsOneWidget);
    expect(find.text('Quiet before 7.'), findsOneWidget);
    // Day 2 is Sunday 7 March 2027.
    expect(find.text('Closed on the Sunday you go'), findsOneWidget);
    expect(find.text('Too crowded at noon.'), findsOneWidget);
    expect(find.textContaining('written with AI'), findsOneWidget);
    expect(planner.guided, isEmpty);
    expect(find.text('Remove from my plan'), findsNothing);
    await tester.tap(find.text('Day and notes'));
    await _settle(tester);
    expect(find.text('Remove from my plan'), findsOneWidget);
    Navigator.of(tester.element(find.text('Day and notes'))).pop();
    await _settle(tester);

    // Added before guides existed: asked for once, when it is opened.
    final old = find.text('Corner shrine');
    await tester.ensureVisible(old);
    await _settle(tester);
    await tester.tap(old);
    await _settle(tester);
    expect(planner.guided, ['s2']);
  });

  testWidgets('Niya says when today is used up', (tester) async {
    _phone(tester);
    final planner = _FakePlanner()
      ..questionsLeft = 3
      ..usedUp = true;
    await tester.pumpWidget(_app(const PlanScreen(id: 'p1'), planner: planner));
    await _settle(tester);
    await tester.tap(find.text('Ask Niya'));
    await _settle(tester);
    expect(find.text('3 questions left today'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'add two sights');
    await _settle(tester);
    await tester.tap(find.byTooltip('Send'));
    await _settle(tester);
    expect(find.textContaining("today's 40 AI requests"), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('referring a creator says thanks and lists them', (tester) async {
    _phone(tester);
    final planner = _FakePlanner();
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showReferSheet(context),
              child: const Text('open'),
            ),
          ),
        ),
        planner: planner,
      ),
    );
    await tester.tap(find.text('open'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).at(0), 'Mina');
    await tester.tap(find.text('YouTube'));
    await tester.enterText(find.byType(TextField).at(1), '@mina');
    await _settle(tester);
    await tester.ensureVisible(find.text('Refer them'));
    await tester.tap(find.text('Refer them'));
    await _settle(tester);
    expect(planner.added.single['platform'], 'youtube');
    expect(find.text('Thank you. We have Mina on our list.'), findsOneWidget);
    expect(find.text('On our list'), findsOneWidget);
  });

  testWidgets('swipe removes with undo; long press drags', (tester) async {
    _phone(tester);
    final planner = _FakePlanner();
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 1), planner: planner),
    );
    await _settle(tester);
    final note = find.text('Carry cash for the night market');
    await tester.ensureVisible(note);
    await _settle(tester);

    await _dragTo(
      tester,
      note,
      tester.getTopLeft(find.text('BLR to HAN')).dy - 30,
    );
    expect(planner.order!.$1, ['i3', 'i1', 'i2']);
    expect(planner.order!.$2, 'i3');
    expect(planner.orderDay, 1);

    await tester.ensureVisible(note);
    await tester.drag(note, const Offset(-330, 0));
    await _settle(tester);
    expect(planner.applied.single, {'type': 'remove', 'itemId': 'i3'});
    await tester.tap(find.text('Undo'));
    await _settle(tester);
    expect(planner.undone, ['u1']);
  });

  testWidgets('an item goes to another day, and back with undo', (
    tester,
  ) async {
    _phone(tester);
    final planner = _FakePlanner();
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 1), planner: planner),
    );
    await _settle(tester);
    final note = find.text('Carry cash for the night market');
    await tester.ensureVisible(note);
    await _settle(tester);

    final from = tester.getCenter(note).dy;
    final hold = await tester.startGesture(tester.getCenter(note));
    await tester.pump(const Duration(milliseconds: 700));
    final to =
        tester.getCenter(find.text('Day 2 of 2, Sun 7 Mar, Hanoi')).dy + 20;
    for (var i = 0; i < 8; i++) {
      await hold.moveBy(Offset(0, (to - from) / 8));
      await tester.pump(const Duration(milliseconds: 16));
    }
    // It says where it would land before it is let go.
    expect(find.text('Day 2'), findsWidgets);
    expect(find.byKey(const ValueKey('drop here')), findsOneWidget);
    await hold.up();
    await _settle(tester);
    expect(planner.orderDay, 2);
    expect(planner.order!.$1, ['i3']);
    expect(planner.order!.$2, 'i3');

    await tester.tap(find.text('Undo'));
    await _settle(tester);
    expect(planner.orderDay, 1);
    expect(planner.order!.$1, ['i1', 'i2', 'i3']);
  });

  testWidgets('a move that did not save goes back', (tester) async {
    _phone(tester);
    final planner = _FakePlanner()..orderFails = true;
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 1), planner: planner),
    );
    await _settle(tester);
    final note = find.text('Carry cash for the night market');
    final flight = find.text('BLR to HAN');
    await tester.ensureVisible(note);
    await _settle(tester);
    await _dragTo(tester, note, tester.getTopLeft(flight).dy - 30);
    expect(find.textContaining('changed on another phone'), findsOneWidget);
    expect(tester.getTopLeft(flight).dy, lessThan(tester.getTopLeft(note).dy));
  });

  testWidgets('a tap on the grip picks the day from a list', (tester) async {
    _phone(tester);
    final planner = _FakePlanner();
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 1), planner: planner),
    );
    await _settle(tester);
    final note = find.text('Carry cash for the night market');
    await tester.ensureVisible(note);
    await _settle(tester);
    await tester.tap(
      find.descendant(
        of: find.ancestor(of: note, matching: find.byType(DragRow)),
        matching: find.byIcon(Icons.drag_indicator_rounded),
      ),
    );
    await _settle(tester);
    await tester.tap(
      find.descendant(of: find.byType(HueDayPicker), matching: find.text('7')),
    );
    await _settle(tester);
    expect(planner.patched, {'day': 2});
  });

  testWidgets('a shared email becomes bookings on the right day', (
    tester,
  ) async {
    _phone(tester);
    final planner = _FakePlanner();
    await tester.pumpWidget(
      _app(
        const PlanScreen(id: 'p1', tab: 'Bookings'),
        planner: planner,
        shared: 'Your booking is confirmed. PNR AB12CD',
      ),
    );
    await _settle(tester);
    expect(find.text('We found 2 bookings'), findsOneWidget);
    expect(find.text('Code AB12CD'), findsOneWidget);

    // A booking without a day is asked about, not guessed.
    await tester.ensureVisible(find.text('Save 2 bookings'));
    await tester.tap(find.text('Save 2 bookings'));
    await _settle(tester);
    expect(planner.saved, isEmpty);
    expect(find.textContaining('Pick the day for'), findsOneWidget);
    await tester.tap(find.byType(Checkbox).last);
    await _settle(tester);
    await tester.ensureVisible(find.text('Save booking'));
    await tester.tap(find.text('Save booking'));
    await _settle(tester);
    expect(planner.saved.single.reference, 'AB12CD');
    expect(find.text('Booking saved'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
  });

  testWidgets('a booking is uploaded or typed, never pasted', (tester) async {
    _phone(tester);
    await tester.pumpWidget(
      _app(
        const PlanScreen(id: 'p1', tab: 'Bookings'),
        planner: _FakePlanner(),
      ),
    );
    await _settle(tester);
    expect(
      find.text('Upload the ticket or type it in. We put it on the right day.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Add a booking'));
    await _settle(tester);
    expect(find.text('Upload a ticket'), findsOneWidget);
    expect(find.text('OR TYPE IT IN'), findsOneWidget);
    expect(find.textContaining(RegExp('paste', caseSensitive: false)), findsNothing);
    await tester.tap(find.text('Stay'));
    await _settle(tester);
    expect(find.text('Upload my confirmation instead'), findsOneWidget);
    expect(find.textContaining(RegExp('paste', caseSensitive: false)), findsNothing);
  });

  testWidgets('a new flight brings the ride to its airport', (tester) async {
    _phone(tester);
    final planner = _FlyingPlanner();
    await tester.pumpWidget(
      _app(
        const PlanScreen(id: 'p1', tab: 'Bookings'),
        planner: planner,
        shared: 'PNR AB12CD to Hanoi',
      ),
    );
    await _settle(tester);
    await tester.tap(find.byType(Checkbox).last);
    await _settle(tester);
    await tester.ensureVisible(find.text('Save booking'));
    await tester.tap(find.text('Save booking'));
    await _settle(tester);
    expect(find.text('Getting to Bengaluru airport'), findsOneWidget);
    expect(
      find.text(
        'Your flight is saved. Be there by 22:15 the evening before, 3 hours before your flight.',
      ),
      findsOneWidget,
    );
    expect(find.text('Savaari'), findsOneWidget);
    // No account with them yet, so nothing is said about a commission.
    expect(find.textContaining('commission'), findsNothing);
    await tester.ensureVisible(find.text('Add the ride to my plan'));
    await tester.tap(find.text('Add the ride to my plan'));
    await _settle(tester);
    expect(planner.added.single, {
      'day': 1,
      'kind': 'Commute',
      'title': 'Ride to Bengaluru airport',
      'sub': 'Be there 3 hours before your flight',
      'booking': 'to_book',
      'details': {'to': 'BLR'},
      'at': 1,
    });
    expect(find.text('Ride added before your flight'), findsOneWidget);
  });

  testWidgets('the ride stays above the flight on its day', (tester) async {
    _phone(tester);
    final planner = _FlyingPlanner()..landed = true;
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 1), planner: planner),
    );
    await _settle(tester);
    // The airport is the stop before the flight, with the way to it.
    expect(find.text('Be there by 22:15 the evening before'), findsOneWidget);
    final row = find.text('Bengaluru airport');
    await tester.ensureVisible(row);
    await _settle(tester);
    await tester.tap(row);
    await _settle(tester);
    await tester.ensureVisible(find.text('I booked a ride'));
    await tester.tap(find.text('I booked a ride'));
    await _settle(tester);
    expect(planner.added.single['booking'], 'attached');
  });

  testWidgets('the itinerary shows photos, with who took them', (tester) async {
    _phone(tester);
    final json = _planJson();
    final day = (json['days'] as List).first as Map;
    final items = [...day['items'] as List];
    day['items'] = items;
    items.add({
      ...Map<String, dynamic>.from(items.last as Map),
      'id': 'x1',
      'kind': 'Sight',
      'title': 'Hoan Kiem Lake',
      'booking': 'none',
    });
    final planner = _FixedPlanner(json)..pictures = {'Hoan Kiem Lake'};
    await tester.pumpWidget(
      _app(const ItineraryView(planId: 'p1'), planner: planner),
    );
    await _settle(tester);
    // The overview: a small one for the day, and the names in one line.
    expect(find.text('Photos on Google Maps by '), findsOneWidget);
    expect(find.text('Somchai'), findsOneWidget);
    await tester.tap(find.text('Day 1'));
    await _settle(tester);
    expect(find.text('Somchai, Google Maps'), findsOneWidget);
    // Nobody asks for a picture of a flight or a note.
    expect(planner.pictured, contains('Hoan Kiem Lake'));
    expect(planner.pictured.where((n) => n.contains('cash')), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('what is said to Niya is written down, and sent by hand', (
    tester,
  ) async {
    _phone(tester);
    final ear = _FakeEar();
    await tester.pumpWidget(
      _app(
        const PlanScreen(id: 'p1'),
        planner: _FakePlanner(),
        ear: ear,
      ),
    );
    await _settle(tester);
    await tester.tap(find.text('Ask Niya'));
    await _settle(tester);
    await tester.tap(find.byTooltip('Speak'));
    await _settle(tester);
    expect(find.text('Listening'), findsOneWidget);
    ear.onText!('add two');
    ear.onText!('add two sights');
    await tester.pump();
    expect(find.text('add two sights'), findsOneWidget);
    await tester.tap(find.byTooltip('Stop listening'));
    await _settle(tester);
    expect(find.text('Two easy ones.'), findsNothing);
    // More is added after what is there.
    await tester.tap(find.byTooltip('Speak'));
    await tester.pump();
    ear.onText!('on day two');
    await tester.pump();
    ear.onOver!('Speech needs the internet.');
    await tester.pump();
    expect(find.text('add two sights on day two'), findsOneWidget);
    expect(find.text('Speech needs the internet.'), findsOneWidget);
    await tester.tap(find.byTooltip('Send'));
    await _settle(tester);
    expect(find.text('Two easy ones.'), findsOneWidget);
  });

  testWidgets('Niya proposes, the traveler decides', (tester) async {
    _phone(tester);
    final planner = _FakePlanner();
    await tester.pumpWidget(_app(const PlanScreen(id: 'p1'), planner: planner));
    await _settle(tester);
    await tester.tap(find.text('Ask Niya'));
    await _settle(tester);
    expect(find.text('Fill day 2 in Hanoi'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'add two sights');
    await _settle(tester);
    await tester.tap(find.byTooltip('Send'));
    await _settle(tester);
    expect(find.text('Two easy ones.'), findsOneWidget);
    expect(planner.applied, isEmpty);

    await tester.tap(find.text('Add Train Street to day 2'));
    await _settle(tester);
    await tester.tap(find.text('Make 1 change'));
    await _settle(tester);
    expect(planner.applied.single['title'], 'Hoan Kiem Lake');
    expect(find.text('Your plan is updated'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await _settle(tester);
    expect(planner.undone, ['u1']);
  });

  testWidgets('sharing: the owner sees people; a viewer cannot change', (
    tester,
  ) async {
    _phone(tester);
    final people = [
      {'id': 'u1', 'name': 'Asha Rao', 'role': 'owner', 'you': true},
      {'id': 'u2', 'name': 'Riya Sen', 'role': 'editor', 'you': false},
    ];
    final mine = _planJson()
      ..['share'] = {
        'role': 'owner',
        'people': people,
        'invite': {'code': 'ABCD2345', 'role': 'editor'},
      };
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 1), planner: _FixedPlanner(mine)),
    );
    await _settle(tester);
    await tester.tap(find.byTooltip('People on this trip'));
    await _settle(tester);
    expect(find.text('ABCD2345'), findsOneWidget);
    expect(find.text('Riya Sen'), findsOneWidget);
    expect(find.byTooltip('Options for Riya Sen'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    final theirs = _planJson()
      ..['share'] = {'role': 'viewer', 'people': people, 'invite': null};
    await tester.pumpWidget(
      _app(const PlanScreen(id: 'p1', day: 1), planner: _FixedPlanner(theirs)),
    );
    await _settle(tester);
    expect(find.textContaining('You can look at this trip'), findsOneWidget);
    expect(find.byTooltip('Add to day 1'), findsNothing);
    expect(find.text('Book'), findsNothing);
    expect(find.byType(Dismissible), findsNothing);
  });

  test('a trip code is found in a link, a message or typed text', () {
    expect(codeIn('https://x.example/trip/ABCD2345'), 'ABCD2345');
    expect(codeIn('travelhues://open/trips/join/abcd2345'), 'ABCD2345');
    expect(codeIn(' abcd-2345 '), 'ABCD2345');
    expect(codeIn('hello'), '');
  });

  testWidgets(
    'before you go shows entry rules with steps; bookings keep tickets',
    (tester) async {
      _phone(tester);
      final planner = _FakeThaiPlanner();
      await tester.pumpWidget(
        _app(
          const PlanScreen(id: 'p1', tab: 'Before you go'),
          planner: planner,
        ),
      );
      await _settle(tester);

      expect(find.text('No visa for up to 30 days'), findsOneWidget);
      expect(find.textContaining('Do it 3 Mar to 6 Mar'), findsOneWidget);
      await tester.tap(find.text('Thailand Digital Arrival Card'));
      await _settle(tester);
      expect(
        find.textContaining('up to 3 days before your arrival'),
        findsOneWidget,
      );
      await tester.tap(find.text('Mark as done'));
      await _settle(tester);
      expect(planner.ticked['tdac'], isTrue);
      // The sheet closes by itself; the list has the same tick.
      expect(find.text('HOW TO DO IT'), findsNothing);
      await tester.tap(
        find.byTooltip('Mark as done: Thailand Digital Arrival Card'),
      );
      await _settle(tester);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Bookings'));
      await _settle(tester);
      expect(find.text('HB-2041'), findsOneWidget);
      expect(
        find.byTooltip('Open the ticket for Old quarter boutique hotel'),
        findsOneWidget,
      );
      await tester.tap(find.text('Old quarter boutique hotel').last);
      await _settle(tester);
      expect(find.text('hotel-voucher.pdf'), findsOneWidget);
      expect(find.text('Booked by you'), findsOneWidget);
      expect(find.text('Open in Google Maps'), findsOneWidget);

      // Removing a ticket is permanent, so one stray tap must not do it.
      final remove = find.byTooltip('Remove hotel-voucher.pdf');
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await _settle(tester);
      await tester.tap(find.text('Keep'));
      await _settle(tester);
      expect(planner.removedFiles, isEmpty);
      await tester.tap(remove);
      await _settle(tester);
      await tester.tap(find.text('Remove'));
      await _settle(tester);
      expect(planner.removedFiles, hasLength(1));
    },
  );

  testWidgets('locked creator trip offers the unlock', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(const TemplateScreen(id: 't1'), planner: _FakePlanner()),
    );
    await _settle(tester);
    expect(find.text('Slow Vietnam'), findsOneWidget);
    expect(find.text('Unlock for ₹499'), findsOneWidget);
    expect(find.textContaining('3 days · Hanoi, Hoi An'), findsOneWidget);
    // The days as on the itinerary page: a list, then one at a time.
    expect(find.text('The 3 days'), findsOneWidget);
    await tester.ensureVisible(find.text('Old quarter'));
    await tester.tap(find.text('Old quarter'));
    await _settle(tester);
    expect(find.text('Day 1 of 3'), findsOneWidget);
    expect(find.text('Egg coffee'), findsOneWidget);
    await tester.ensureVisible(find.text('Next, day 2'));
    await tester.tap(find.text('Next, day 2'));
    await _settle(tester);
    expect(find.text('Day 2 of 3'), findsOneWidget);
  });

  testWidgets('studio home lists what needs the creator', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(const StudioHomeScreen(), studio: _FakeStudio()),
    );
    await _settle(tester);
    expect(find.text('Hi Aarav'), findsOneWidget);
    expect(find.textContaining('Next: Services and prices'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await _settle(tester);
    expect(find.text('Not taking bookings'), findsOneWidget);
    expect(find.text('2 brand offers'), findsOneWidget);
    expect(find.text('Slow Vietnam is a draft'), findsOneWidget);
  });

  testWidgets('a creator builds in the same planner, without the trip parts', (
    tester,
  ) async {
    _phone(tester);
    final planner = _FakePlanner()..building = true;
    await tester.pumpWidget(
      _app(
        const PlanScreen(id: 'p1'),
        planner: planner,
        studio: _FakeStudio(),
      ),
    );
    await _settle(tester);
    // The last step stands where a traveller sees what to book.
    expect(find.text('Publish'), findsOneWidget);
    expect(find.text('Ask Niya'), findsOneWidget);
    expect(find.text('Name, price and publish'), findsOneWidget);
    expect(find.text('Bookings'), findsNothing);
    expect(find.text('Checklist'), findsNothing);
    expect(find.byTooltip('People on this trip'), findsNothing);
    expect(find.textContaining('to go'), findsNothing);

    // What only a creator adds.
    await tester.tap(find.text('Add').last);
    await _settle(tester);
    expect(find.text('I have a booking'), findsNothing);
    await tester.tap(find.text('Your reel'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).last, 'instagram.com/reel/a');
    await _settle(tester);
    await tester.tap(find.text('Add the reel'));
    await _settle(tester);
    expect(planner.added.last, containsPair('source', 'reel'));
    expect(planner.added.last['title'], 'https://instagram.com/reel/a');

    await tester.tap(find.text('Add').last);
    await _settle(tester);
    await tester.tap(find.text('Things you use'));
    await _settle(tester);
    await tester.tap(find.text('Reef-safe sunscreen'));
    await _settle(tester);
    expect(planner.added.last, containsPair('source', 'partner'));
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('shop shows the storefront order and marketplace', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(const StudioShopScreen(), studio: _FakeStudio()),
    );
    await _settle(tester);
    // Among the parts of the page, and where it is picked.
    expect(find.text('Featured trip'), findsNWidgets(2));
    await tester.tap(find.byType(Switch).first);
    await _settle(tester);
    expect(find.text('Save storefront'), findsOneWidget);
    await tester.tap(find.text('Promo items').first);
    await _settle(tester);
    expect(find.text('Reef-safe sunscreen'), findsOneWidget);
    expect(find.text('₹8,000 for one reel'), findsOneWidget);
  });
}
