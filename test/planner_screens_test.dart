import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/creator_studio/build_trip_screen.dart';
import 'package:travelhues_mapp/features/creator_studio/studio_api.dart';
import 'package:travelhues_mapp/features/creator_studio/studio_home.dart';
import 'package:travelhues_mapp/features/creator_studio/studio_shop.dart';
import 'package:travelhues_mapp/features/planner/plan_screen.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/template_screen.dart';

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

class _FakePlanner extends PlannerRepository {
  _FakePlanner() : super(Dio());
  String flight = 'to_book';
  final added = <Map<String, dynamic>>[];

  @override
  Future<PlanView> plan(String id) async =>
      PlanView.fromJson(_planJson(flightBooking: flight));

  @override
  Future<PlanView> patchItem(
    String id,
    String itemId,
    Map<String, dynamic> body,
  ) async {
    flight = body['booking'] as String;
    return plan(id);
  }

  @override
  Future<PlanView> addItem(String id, Map<String, dynamic> body) async {
    added.add(body);
    return plan(id);
  }

  @override
  Future<List<Quote>> quotes(String id, String itemId) async => const [
    Quote(
      partner: 'Flight partner A',
      note: 'Free cancellation until 48 h before',
      price: 36800,
    ),
    Quote(
      partner: 'Flight partner B',
      note: 'Pay now, no changes',
      price: 35330,
    ),
  ];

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
          {'name': 'Egg coffee', 'sub': 'Cafe Giang', 'kind': 'Food'},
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
    'perks': ['Day-by-day plan you can change with AI'],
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
  Future<List<Json>> presets() async => [
    {
      'name': 'Vietnam',
      'cover': 'halong',
      'sub': 'Hanoi, Hoi An',
      'stops': [
        {
          'place': 'Hanoi',
          'nights': 2,
          'options': [
            {
              'pick': 'a',
              'name': 'Old quarter boutique hotel',
              'partner': 'Stay partner A',
              'nightly': 4200,
              'share': 5,
            },
            {
              'pick': 'b',
              'name': 'Hanoi homestay',
              'partner': 'Stay partner B',
              'nightly': 1900,
              'share': 6,
            },
            {
              'pick': 'own',
              'name': 'My own affiliate link',
              'partner': '',
              'nightly': 0,
              'share': null,
            },
          ],
        },
      ],
    },
  ];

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

Widget _app(Widget child, {PlannerRepository? planner, StudioApi? studio}) =>
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(_SignedIn.new),
        if (planner != null)
          plannerRepositoryProvider.overrideWithValue(planner),
        if (studio != null) studioApiProvider.overrideWithValue(studio),
      ],
      child: MaterialApp(home: child),
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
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

  testWidgets('plan workspace shows the day and books through a partner', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final planner = _FakePlanner();
    await tester.pumpWidget(_app(const PlanScreen(id: 'p1'), planner: planner));
    await _settle(tester);

    expect(find.text('Vietnam'), findsOneWidget);
    expect(find.text('Day 1 · Hanoi'), findsOneWidget);
    expect(find.text('BLR to HAN'), findsOneWidget);
    expect(find.text('Book'), findsNWidgets(2));

    await tester.tap(find.text('Book').first);
    await _settle(tester);
    expect(find.text('Continue to Flight partner A'), findsOneWidget);
    await tester.ensureVisible(find.text('Continue to Flight partner A'));
    await tester.tap(find.text('Continue to Flight partner A'));
    await _settle(tester);
    expect(planner.flight, 'booked');
    expect(find.text('Booked'), findsOneWidget);

    await tester.tap(find.text('Before you go'));
    await _settle(tester);
    expect(find.text('Vietnam e-Visa'), findsOneWidget);
  });

  testWidgets(
    'before you go shows entry rules with steps; bookings keep tickets',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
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
      await tester.tap(find.byType(Checkbox).first);
      await _settle(tester);
      expect(planner.ticked['tdac'], isTrue);

      await tester.tap(find.text('Bookings'));
      await _settle(tester);
      expect(find.textContaining('1 file'), findsOneWidget);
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
    expect(find.text('Egg coffee'), findsOneWidget);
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

  testWidgets('build wizard walks from basics to stays', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(const BuildTripScreen(), studio: _FakeStudio()),
    );
    await _settle(tester);
    await tester.tap(find.text('Vietnam'));
    await _settle(tester);
    expect(find.text('My 2 days in Vietnam'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await _settle(tester);
    expect(find.text('Where they stay'), findsOneWidget);
    expect(find.text('Old quarter boutique hotel'), findsOneWidget);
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
    expect(find.text('Featured trip'), findsOneWidget);
    await tester.tap(find.byTooltip('Move down').first);
    await _settle(tester);
    expect(find.text('Save storefront'), findsOneWidget);
    await tester.tap(find.text('Promo items').first);
    await _settle(tester);
    expect(find.text('Reef-safe sunscreen'), findsOneWidget);
    expect(find.text('₹8,000 for one reel'), findsOneWidget);
  });
}
