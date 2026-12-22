import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/account/account_screen.dart';
import 'package:travelhues_mapp/features/planner/ai_plan_screen.dart';
import 'package:travelhues_mapp/features/planner/new_trip_screen.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/self_plan_screen.dart';
import 'package:travelhues_mapp/features/planner/travel_booking.dart';

const _bangkok = TripArea(name: 'Bangkok', region: 'Centre', nights: 2);
const _krabi = TripArea(name: 'Krabi', region: 'South', nights: 3);

class _Planner extends PlannerRepository {
  _Planner() : super(Dio());
  final drafts = <({String brief, String change})>[];
  Map<String, dynamic>? created;
  bool aiUp = true;

  @override
  Future<List<DestinationPreset>> destinations() async => [];
  @override
  Future<List<TripArea>> areas(String destination) async => const [
    _bangkok,
    _krabi,
  ];
  @override
  Future<Draft> draft(
    Answers answers, {
    Draft? current,
    String change = '',
  }) async {
    drafts.add((brief: answers.brief, change: change));
    return Draft(
      fromAi: aiUp,
      headline: change.isEmpty ? 'Slow Thailand' : 'Slower Thailand',
      summary: 'Two calm places.',
      stops: const [(place: 'Bangkok', nights: 2), (place: 'Krabi', nights: 4)],
      days: const [
        DraftDay(
          n: 1,
          dow: '',
          num: '1',
          label: 'Day 1',
          place: 'Bangkok',
          items: [
            DraftItem(
              time: '10:00',
              kind: 'Activity',
              title: 'Wat Pho',
              sub: 'Reclining Buddha',
            ),
            DraftItem(
              time: '19:00',
              kind: 'Food',
              title: 'Chinatown dinner',
              sub: '',
            ),
          ],
        ),
      ],
    );
  }

  @override
  Future<FlightOptions> flightOptions(Answers answers, String from) async =>
      FlightOptions(
        from: from,
        to: 'BKK',
        back: 'KBV',
        url: 'https://www.skyscanner.co.in/',
        options: const [
          FlightOption(
            id: 'cheap',
            title: 'Lowest fare',
            stops: '1 stop',
            outDepart: '06:10',
            outArrive: '14:20',
            homeDepart: '16:00',
            homeArrive: '23:40',
            duration: '6h 40m',
            note: 'Cabin bag',
            price: 21000,
          ),
        ],
      );
  @override
  Future<List<StayOption>> stayOptions(
    Answers answers,
    String place,
    int day,
    int nights,
  ) async => [
    StayOption(
      id: 'a',
      title: 'Guesthouse in $place',
      sub: 'Near the centre',
      nightly: 2000,
      total: 2000.0 * nights,
      url: 'https://www.booking.com/',
    ),
  ];

  @override
  Future<PlanView> create({
    required Answers answers,
    required String mode,
    String? templateId,
    List<RouteStop>? route,
    List<Map<String, dynamic>>? items,
  }) async {
    created = {
      'answers': answers.toJson(),
      'mode': mode,
      'route': route,
      'items': items,
    };
    return PlanView.fromJson({'id': 'p9', 'title': answers.destination});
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

class _Given extends NewTripController {
  _Given(this.answers);
  final Answers answers;
  @override
  Answers build() => answers;
}

const _flexible = Answers(
  destination: 'Thailand',
  areas: [_bangkok, _krabi],
  dateMode: 'flexible',
  month: 'Mar 2027',
  days: 7,
);

Future<void> _pump(
  WidgetTester tester,
  Widget child,
  _Planner planner, {
  Answers answers = const Answers(),
}) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        // The real app keeps the session loaded from its router.
        builder: (_, _) => Consumer(
          builder: (_, ref, _) {
            ref.watch(sessionProvider);
            return child;
          },
        ),
      ),
      GoRoute(
        path: '/trips/plan/:id',
        builder: (_, s) =>
            Scaffold(body: Text('PLAN ${s.pathParameters['id']}')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(_SignedIn.new),
        meProvider.overrideWith((ref) async => null),
        newTripProvider.overrideWith(() => _Given(answers)),
        plannerRepositoryProvider.overrideWithValue(planner),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Long pages build their rows as they scroll in.
Future<void> _reach(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 12 && finder.evaluate().isEmpty; i++) {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -250));
    await _settle(tester);
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _reach(tester, finder);
  await tester.ensureVisible(finder.first);
  await tester.pump();
  await tester.tap(finder.first);
  await _settle(tester);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('answers: who sets the count, dates set the days', () {
    const base = Answers(destination: 'Thailand', adults: 3, infants: 1);
    expect(base.copyWith(who: 'Solo').travellers, 1);
    expect(base.copyWith(who: 'Couple').travellers, 2);
    expect(base.copyWith(who: 'Family').people, '3 adults, 1 infant');
    final dated = base.copyWith(
      dateMode: 'specific',
      start: DateTime(2027, 3, 27),
      end: DateTime(2027, 4, 2),
    );
    expect(dated.tripDays, 7);
    expect(dated.dayLabel(6), shortDate(DateTime(2027, 4, 1)));
    expect(dated.toJson()['endDate'], '2027-04-02');
    expect(_flexible.toJson()['startDate'], isNull);
    expect(_flexible.dayLabel(3), 'Day 3');
    expect(_flexible.route.fold(0, (a, s) => a + s.nights), 6);
    expect(_flexible.copyWith(days: 2).datesProblem, contains('2 places'));
  });

  test('a ticket suggests its own dates and lands on the right day', () {
    final a = _flexible.copyWith(
      dateMode: 'specific',
      start: DateTime(2027, 3, 6),
      end: DateTime(2027, 3, 12),
    );
    final d = FlightDraft()
      ..code = 'AB12CD'
      ..out = FlightLeg(from: 'BLR', to: 'BKK', date: '2027-03-06')
      ..home = FlightLeg(from: 'KBV', to: 'BLR', date: '2027-03-11');
    expect(d.toBookings(a, 'Bangkok').map((b) => b.day), [1, 6]);
    expect(d.betterDates(a)!.end, DateTime(2027, 3, 11));
    d.home.date = '2027-03-12';
    expect(d.betterDates(a), isNull);
  });

  testWidgets('questions: areas in order, flexible dates, people, luxury', (
    tester,
  ) async {
    await _pump(
      tester,
      const NewTripScreen(destination: 'Thailand'),
      _Planner(),
    );
    await _tap(tester, find.text('Next'));
    expect(find.text('Which part of Thailand?'), findsOneWidget);
    // Two taps before the next frame both count.
    await tester.tap(find.text('Krabi'));
    await tester.tap(find.text('Bangkok'));
    await _settle(tester);
    expect(find.text('2'), findsOneWidget);
    await _tap(tester, find.text('Next'));

    // Nothing is assumed about the dates.
    expect(find.text('How many days?'), findsNothing);
    await _tap(tester, find.text('Flexible'));
    expect(find.text('7 days'), findsOneWidget);
    await _tap(tester, find.text('Next'));
    expect(find.text('WHICH MONTH?'), findsOneWidget);
    await _tap(tester, find.text(monthsFrom(DateTime.now())[2]));
    await _tap(tester, find.text('Next'));

    expect(find.text('Adults'), findsNothing);
    await _tap(tester, find.text('Family'));
    expect(find.text('Adults'), findsOneWidget);
    await _tap(tester, find.byTooltip('More infants'));
    expect(find.text('3 people in all'), findsOneWidget);
    await _tap(tester, find.text('Next'));

    expect(find.text('Splurge'), findsNothing);
    await _tap(tester, find.text('Luxury'));
    await _tap(tester, find.text('See ways to plan'));
    expect(find.textContaining('2 adults, 1 infant'), findsOneWidget);
    expect(find.text('Plan it myself'), findsOneWidget);
  });

  testWidgets('plan with AI: brief, draft, change, save', (tester) async {
    final planner = _Planner();
    await _pump(tester, const AiPlanScreen(), planner, answers: _flexible);
    await tester.enterText(
      find.byType(TextField),
      'Slow days, no early starts',
    );
    await _settle(tester);
    await _reach(tester, find.text('Bangkok, Krabi'));
    expect(find.text('Bangkok, Krabi'), findsOneWidget);
    await _tap(tester, find.text('Build my itinerary'));
    expect(planner.drafts.single.brief, 'Slow days, no early starts');
    expect(find.text('Slow Thailand'), findsOneWidget);

    await _tap(tester, find.text('More food stops'));
    await _tap(tester, find.text('Change my plan'));
    expect(planner.drafts.last.change, 'More food stops');
    expect(find.text('Slower Thailand'), findsOneWidget);

    await _tap(tester, find.byTooltip('Remove Wat Pho'));
    await _tap(tester, find.text('Use this plan'));
    expect(planner.created!['mode'], 'ai');
    expect(planner.created!['route'], [
      (place: 'Bangkok', nights: 2),
      (place: 'Krabi', nights: 4),
    ]);
    expect((planner.created!['items'] as List).map((i) => i['title']), [
      'Chinatown dinner',
    ]);
    expect(find.text('PLAN p9'), findsOneWidget);
  });

  testWidgets('plan with AI says so when the agent is down', (tester) async {
    await _pump(
      tester,
      const AiPlanScreen(),
      _Planner()..aiUp = false,
      answers: _flexible,
    );
    await _tap(tester, find.text('Skip, just use my answers'));
    expect(find.textContaining('does not use what you wrote'), findsOneWidget);
    expect(find.text('Change my plan'), findsNothing);
  });

  testWidgets('plan it myself: PNR, sample stay, days without dates', (
    tester,
  ) async {
    final planner = _Planner();
    await _pump(tester, const SelfPlanScreen(), planner, answers: _flexible);
    await _tap(tester, find.text('Yes, booked'));
    await _tap(tester, find.text('Enter PNR'));
    await tester.enterText(find.byType(TextFormField).first, 'AB12CD');
    await _settle(tester);
    await _tap(tester, find.text('Next'));

    expect(find.text('Are your stays booked?'), findsOneWidget);
    await _tap(tester, find.text('Not yet'));
    await _tap(tester, find.text('Add to plan'));
    expect(find.text('In my plan'), findsOneWidget);
    await _tap(tester, find.text('Next'));

    expect(find.textContaining('without dates'), findsOneWidget);
    await _reach(tester, find.text('Day 7'));
    expect(find.text('Day 7'), findsOneWidget);
    await _tap(tester, find.text('Create my plan'));
    final items = planner.created!['items'] as List;
    expect(items.map((i) => (i['kind'], i['day'], i['booking'])), [
      ('Flight', 1, 'attached'),
      ('Flight', 7, 'attached'),
      ('Stay', 1, 'to_book'),
    ]);
    expect(items.first['confirmation'], 'AB12CD');
    expect(find.text('PLAN p9'), findsOneWidget);
  });

  testWidgets('plan it myself: both steps can be skipped', (tester) async {
    final planner = _Planner();
    await _pump(tester, const SelfPlanScreen(), planner, answers: _flexible);
    await _tap(tester, find.text('Not yet'));
    expect(find.text('Lowest fare'), findsOneWidget);
    expect(find.textContaining('Sample times and fares'), findsOneWidget);
    await _tap(tester, find.text('Skip for now'));
    await _tap(tester, find.text('Skip for now'));
    expect(find.text('Skip for now'), findsNothing);
    await _tap(tester, find.text('Create my plan'));
    expect(planner.created!['items'], isEmpty);
  });
}
