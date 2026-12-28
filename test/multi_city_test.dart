import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/account/account_screen.dart';
import 'package:travelhues_mapp/features/planner/before_you_go.dart';
import 'package:travelhues_mapp/features/planner/booking_card.dart';
import 'package:travelhues_mapp/features/planner/new_trip_screen.dart';
import 'package:travelhues_mapp/features/planner/on_the_way.dart';
import 'package:travelhues_mapp/features/planner/plan_screen.dart';
import 'package:travelhues_mapp/features/planner/plan_sheets.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/travel_booking.dart';
import 'package:travelhues_mapp/features/planner/where_picker.dart';
import 'package:travelhues_mapp/shared/hue/hue_kit.dart';

/// What travelhues-api answered for: overnight from Bengaluru, Seoul, Busan,
/// Seoul again, overnight to Hong Kong, a day in Macao.
Map<String, dynamic> _json() =>
    jsonDecode(File('test/fixtures/multi_city_plan.json').readAsStringSync())
        as Map<String, dynamic>;

class _Planner extends PlannerRepository {
  _Planner() : super(Dio());
  final set = <(String, Map<String, dynamic>)>[];
  final ticked = <String>[];
  Map<String, dynamic>? created;

  @override
  Future<List<DestinationPreset>> destinations() async => [
    for (final n in ['Korea', 'Hong Kong', 'Macao', 'Thailand'])
      DestinationPreset.fromJson({'name': n, 'cover': 'dunes', 'sub': ''}),
  ];

  @override
  Future<List<TripArea>> areas(String destination) async => [
    for (final n in switch (destination) {
      'Korea' => ['Seoul', 'Busan'],
      'Hong Kong' => ['Kowloon'],
      _ => ['Macao Peninsula'],
    })
      TripArea(name: n, region: '', nights: 2),
  ];

  @override
  Future<PlanView> plan(String id) async => PlanView.fromJson(_json());

  @override
  Future<PlanView> setStop(
    String id,
    String stopId,
    Map<String, dynamic> body,
  ) async {
    set.add((stopId, body));
    return plan(id);
  }

  @override
  Future<PlanView> setCheck(String id, String checkId, bool done) async {
    ticked.add(checkId);
    return plan(id);
  }

  @override
  Future<PlanView> create({
    required Answers answers,
    required String mode,
    String? templateId,
    List<RouteStop>? route,
    List<Map<String, dynamic>>? items,
    Map<String, dynamic> journey = const {},
    bool forCreator = false,
  }) async {
    created = answers.toJson();
    return PlanView.fromJson({'id': 'p9', 'title': 'x'});
  }
}

class _SignedIn extends SessionController {
  @override
  Future<Session?> build() async => const Session(
    token: 't',
    refreshToken: 'r',
    role: SessionRole.traveler,
    username: 'dev',
    displayName: 'Dev',
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget child,
  _Planner planner, {
  Size size = const Size(360, 780),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => child),
      GoRoute(
        path: '/trips/plan/:id',
        builder: (_, _) => const Scaffold(body: Text('PLAN')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(_SignedIn.new),
        meProvider.overrideWith((ref) async => null),
        plannerRepositoryProvider.overrideWithValue(planner),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await _settle(tester);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 14 && finder.evaluate().isEmpty; i++) {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -250));
    await _settle(tester);
  }
  await tester.ensureVisible(finder.first);
  await tester.pump();
  await tester.tap(finder.first);
  await _settle(tester);
}

RouteStop _stop(String place, int nights, {bool overnight = false}) =>
    RouteStop(place: place, nights: nights, overnight: overnight);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  group('routes', () {
    test('several countries typed at once', () {
      const known = ['Korea', 'Hong Kong', 'Macao', 'Sri Lanka'];
      expect(splitPlaces('korea-Hongkong-macau', known), [
        'Korea',
        'Hong Kong',
        'Macao',
      ]);
      expect(splitPlaces('South Korea and Hong Kong', known), [
        'Korea',
        'Hong Kong',
      ]);
      expect(splitPlaces('sri lanka', known), ['Sri Lanka']);
      // Not all ours: left as it was typed.
      expect(splitPlaces('Bosnia and Herzegovina', known), [
        'Bosnia and Herzegovina',
      ]);
    });

    test('a night journey takes a hotel night, and gives it back', () {
      final route = [_stop('Bangkok', 3), _stop('Chiang Mai', 2)];
      final on = turnNight(route, 1);
      expect(on, [
        _stop('Bangkok', 2),
        _stop('Chiang Mai', 2, overnight: true),
      ]);
      expect(nightsOf(on), nightsOf(route));
      expect(turnNight(on, 1), route);
      // One night each: both keep it, the trip gets longer.
      final short = turnNight([_stop('Goa', 1), _stop('Hampi', 1)], 1);
      expect(nightsOf(short), 3);
    });

    test('each day knows where it is', () {
      expect(
        [
          for (final d in routeDays([
            _stop('Seoul', 1, overnight: true),
            _stop('Busan', 1),
            _stop('Seoul', 1),
            _stop('Macao', 0),
          ]))
            '${d.place}${d.to.isEmpty ? '' : '>${d.to}'}',
        ],
        ['Seoul>Seoul', 'Seoul', 'Busan', 'Seoul', 'Seoul'],
      );
    });

    test('nights are shared over the places, repeats too', () {
      final a = Answers(
        destination: 'Korea',
        more: const ['Hong Kong'],
        areas: const [
          TripArea(name: 'Seoul', country: 'Korea', nights: 3),
          TripArea(name: 'Busan', country: 'Korea', nights: 2, stay: 2),
          TripArea(name: 'Seoul', country: 'Korea', nights: 3),
          TripArea(
            name: 'Kowloon',
            country: 'Hong Kong',
            nights: 3,
            overnight: true,
          ),
        ],
        dateMode: 'specific',
        start: DateTime(2027, 5, 4),
        end: DateTime(2027, 5, 14),
      );
      expect(a.where, 'Korea and Hong Kong');
      expect(nightsOf(a.route), 10);
      expect(a.route[1].nights, 2);
      expect(a.toJson()['countries'], ['Korea', 'Hong Kong']);
      expect(
        [for (final p in a.toJson()['places'] as List) (p as Map)['place']],
        ['Seoul', 'Busan', 'Seoul', 'Kowloon'],
      );
    });
  });

  test('a country without a place keeps its nights, in its turn', () {
    const a = Answers(
      destination: 'Korea',
      more: ['Hong Kong', 'Macao'],
      areas: [
        TripArea(name: 'Seoul', country: 'Korea', nights: 3),
        TripArea(name: 'Taipa', country: 'Macao', nights: 1),
      ],
      dateMode: 'flexible',
      days: 9,
      month: 'Mar 2027',
    );
    expect(a.placeless, ['Hong Kong']);
    expect([for (final s in a.route) s.place], ['Seoul', 'Hong Kong', 'Taipa']);
    expect(nightsOf(a.route), 8);
    expect((a.toJson()['places'] as List)[1], {
      'place': 'Hong Kong',
      'country': 'Hong Kong',
      'nights': null,
      'overnight': false,
    });
  });

  test('nights said in a sentence make the days', () {
    final a = const TripWish({
      'destination': 'Korea',
      'countries': ['Korea', 'Hong Kong', 'Macao'],
      'places': [
        {'place': 'Seoul', 'country': 'Korea', 'nights': 3},
        {'place': 'Busan', 'country': 'Korea', 'nights': 2},
        {'place': 'Seoul', 'country': 'Korea', 'nights': 1},
        {'place': 'Hong Kong', 'country': 'Hong Kong', 'nights': 3},
        {'place': 'Macao', 'country': 'Macao', 'nights': 0},
      ],
      'overnight': true,
      'month': 'Mar 2027',
    }).fill(const Answers(), const []);
    expect(a.days, 11);
    expect(a.datesProblem, isEmpty);
    expect(a.placeless, isEmpty);
    expect([for (final s in a.route) s.nights], [3, 2, 1, 3, 0]);
  });

  testWidgets('a landing before it left is the next day; day 1 is home', (
    tester,
  ) async {
    final plan = PlanView.fromJson(_json());
    expect(planDayOptions(plan.days).first.place, 'Home');
    expect(planDayOptions(plan.days)[1].place, 'Seoul');
    const stay = PlanTodo(
      kind: 'Stay',
      place: 'Seoul',
      from: '',
      day: 2,
      nights: 3,
      nightBefore: true,
    );
    expect(
      stay.nightsFrom(const Answers()),
      equals('3 nights from Day 2, plus the night before'),
    );
    final late = FoundBooking(
      title: 'BLR to ICN',
      day: 1,
      time: '21:00',
      endTime: '03:00',
    );
    Future<void> show() => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BookingCard(
              key: UniqueKey(),
              row: BookingDraft(late, edit: true),
              many: false,
              day: 1,
              days: plan.days,
              onChanged: () {},
            ),
          ),
        ),
      ),
    );
    await show();
    expect(find.text('Arrives next day'), findsOneWidget);
    expect(find.textContaining('21:00 to 03:00 the next day'), findsOneWidget);
    late.endTime = '23:00';
    await show();
    expect(find.text('Arrives'), findsOneWidget);
  });

  test('reads the trip the server sends', () {
    final plan = PlanView.fromJson(_json());
    expect(plan.summary.countries, ['Korea', 'Hong Kong', 'Macao']);
    expect(plan.summary.where, 'Korea, Hong Kong and Macao');
    expect([for (final s in plan.stops) s.day], [2, 4, 6, 8, 9]);
    expect(plan.days.first.home, isTrue);
    expect(plan.days[6].overnight, 'Hong Kong Island');
    expect(plan.days[8].trips.single.place, 'Macao Peninsula');
    expect(plan.days[1].arrivals.single.time, '06:30');
    expect(plan.countryOn(plan.days[7]), 'Hong Kong');
    expect(plan.countryOf('Macao Peninsula'), 'Macao');
    expect([for (final e in plan.entries) e.code], ['KR', 'HK', 'MO']);
    // Sent back whole, the route is the same one.
    expect(routeOf(plan).map((s) => s.toJson()['id']), [
      for (final s in plan.stops) s.id,
    ]);
    expect(routeOf(plan)[3].overnight, isTrue);
  });

  testWidgets('three countries, and Seoul twice', (tester) async {
    final planner = _Planner();
    await _pump(tester, const NewTripScreen(), planner);
    await tester.enterText(
      find.descendant(
        of: find.byType(CountryPicker),
        matching: find.byType(TextField),
      ),
      'korea-Hongkong-macau',
    );
    await _settle(tester);
    await _tap(tester, find.byTooltip('Use this place'));
    expect(find.text('Add a country'), findsOneWidget);
    await _tap(tester, find.text('Seoul'));
    await _tap(tester, find.text('Busan'));
    await _tap(tester, find.widgetWithText(HueChip, 'Seoul'));
    expect(find.text('Seoul, twice'), findsOneWidget);
    await _tap(tester, find.text('Kowloon'));
    await _tap(tester, find.text('Macao Peninsula'));
    // One night, then none: a day trip.
    await _tap(tester, find.byTooltip('Fewer nights in Macao Peninsula'));
    await _tap(tester, find.byTooltip('Make Macao Peninsula a day trip'));
    expect(find.text('Day trip'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('More nights in Kowloon'));
    await _settle(tester);
    await _tap(tester, find.bySemanticsLabel('Travel to Kowloon overnight'));
    await _tap(tester, find.text('Done'));
    await _tap(tester, find.text('Flexible'));
    await _tap(tester, find.text(monthsFrom(DateTime.now())[2]));
    await _tap(tester, find.textContaining('days in '));
    await _tap(tester, find.text('Start with empty days'));
    expect(planner.created, isNotNull);
    expect(planner.created!['countries'], ['Korea', 'Hong Kong', 'Macao']);
    final places = planner.created!['places'] as List;
    expect(
      [for (final p in places) (p as Map)['place']],
      ['Seoul', 'Busan', 'Seoul', 'Kowloon', 'Macao Peninsula'],
    );
    expect((places[3] as Map)['overnight'], isTrue);
    expect((places[4] as Map)['nights'], 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rules are grouped by country, ticks go to the right one', (
    tester,
  ) async {
    final planner = _Planner();
    await _pump(
      tester,
      Consumer(
        builder: (_, ref, _) {
          final plan = ref.watch(planProvider('p1')).asData?.value;
          return Scaffold(
            body: plan == null
                ? const SizedBox()
                : SingleChildScrollView(
                    child: BeforeYouGo(plan: plan, onBooked: (_) {}),
                  ),
          );
        },
      ),
      planner,
      size: const Size(360, 6000),
    );
    expect(tester.takeException(), isNull);
    double y(String text) => tester.getTopLeft(find.text(text).first).dy;
    expect(y('For the whole trip'), lessThan(y('South Korea')));
    expect(y('South Korea'), lessThan(y('Hong Kong')));
    expect(y('Hong Kong'), lessThan(y('Macao')));
    expect(find.text('Travel insurance'), findsOneWidget);
    expect(find.text('Internet on your phone'), findsNWidgets(3));
    expect(find.text('Hong Kong registration'), findsOneWidget);
    await _tap(tester, find.text('I have these').at(1));
    expect(planner.ticked, ['apps@HK']);
  });

  testWidgets('plan: nights on the way, arrivals and the early landing', (
    tester,
  ) async {
    final planner = _Planner();
    await _pump(
      tester,
      const PlanScreen(id: 'p1'),
      planner,
      size: const Size(360, 9000),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(NudgeCard), findsOneWidget);
    final nudge = PlanView.fromJson(_json()).nudges.single;
    await _tap(tester, find.text(nudge.actions.first.label));
    expect(planner.set.single.$1, nudge.stopId);
    expect(planner.set.single.$2, {'early': 'before'});

    expect(find.textContaining('after a night on the way'), findsNWidgets(2));
    await _tap(tester, find.text('Day 2').first);
    expect(tester.takeException(), isNull);
    expect(find.text('Overnight to Seoul'), findsWidgets);
    expect(find.text('Overnight to Hong Kong Island'), findsOneWidget);
    expect(find.text('You arrive at 06:30: BLR to ICN'), findsOneWidget);
    // Closing it keeps it closed.
    await _tap(tester, find.byTooltip('Close: ${nudge.title}'));
    expect(find.text(nudge.title), findsNothing);
  });
}
