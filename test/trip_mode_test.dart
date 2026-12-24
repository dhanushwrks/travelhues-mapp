import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/features/planner/close_day_screen.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/today_screen.dart';
import 'package:travelhues_mapp/features/planner/trip_mode.dart';
import 'package:travelhues_mapp/features/planner/trip_photos.dart';
import 'package:travelhues_mapp/shared/hue/hue_kit.dart';

Map<String, dynamic> _item(
  String id,
  int day,
  String time,
  String kind,
  String title, [
  Map<String, dynamic> more = const {},
]) => {
  'id': id,
  'day': day,
  'time': time,
  'kind': kind,
  'title': title,
  'booking': 'none',
  ...more,
};

Map<String, dynamic> _json({
  bool started = true,
  bool ended = false,
  String role = 'owner',
}) => {
  'id': 'p1',
  'title': 'Thailand',
  'destination': 'Thailand',
  'startDate': '2027-03-06',
  'endDate': '2027-03-08',
  'nights': 2,
  'travellers': 2,
  'places': ['Bangkok'],
  'dateRange': '6 to 8 Mar',
  'daysToGo': -1,
  'share': {'role': role, 'people': []},
  'progress': {
    'startedAt': started ? '2027-03-06T02:00:00.000Z' : '',
    'endedAt': ended ? '2027-03-08T12:00:00.000Z' : '',
  },
  'stops': [],
  'checks': [],
  'days': [
    {
      'n': 1,
      'date': '2027-03-06',
      'label': 'Sat 6 Mar',
      'place': 'Bangkok',
      'closedAt': '2027-03-06T15:00:00.000Z',
      'line': 'Hot and happy',
      'items': [],
    },
    {
      'n': 2,
      'date': '2027-03-07',
      'label': 'Sun 7 Mar',
      'place': 'Bangkok',
      'items': [
        _item('wat', 2, '09:00', 'Sight', 'Wat Pho'),
        _item('eat', 2, '13:00', 'Food', 'Chinatown', {
          'booking': 'attached',
          'confirmation': 'AB12',
          'place': {'placeId': 'x', 'lat': 13.7, 'lng': 100.5},
        }),
        _item('note', 2, '', 'Note', 'Carry cash'),
        _item('boat', 2, '17:00', 'Activity', 'River cruise'),
      ],
    },
    {
      'n': 3,
      'date': '2027-03-08',
      'label': 'Mon 8 Mar',
      'place': 'Bangkok',
      'last': true,
      'items': [_item('fly', 3, '20:00', 'Flight', 'BKK to BLR')],
    },
  ],
};

class _Repo extends PlannerRepository {
  _Repo(this.json) : super(Dio());
  Map<String, dynamic> json;
  final visits = <(String, String)>[];
  final closed = <(int, Map<String, dynamic>)>[];
  final reopened = <int>[];
  bool fails = false;

  @override
  Future<PlanView> plan(String id) async => PlanView.fromJson(json);
  @override
  Future<Journal> journal(String id) async => const Journal();
  @override
  Future<List<PlanSummary>> myPlans() async => [PlanSummary.fromJson(json)];
  @override
  Future<PlanView> startTrip(String id, bool on) async {
    json = {...json, ..._json(started: on)};
    return plan(id);
  }

  @override
  Future<PlanView> setVisit(String id, String itemId, String state) async {
    if (fails) throw Exception('offline');
    visits.add((itemId, state));
    for (final d in json['days'] as List) {
      for (final i in d['items'] as List) {
        if (i['id'] == itemId) i['visit'] = state;
      }
    }
    return plan(id);
  }

  @override
  Future<PlanView> closeDay(
    String id,
    int day,
    Map<String, dynamic> body,
  ) async {
    closed.add((day, body));
    return plan(id);
  }

  @override
  Future<PlanView> reopenDay(String id, int day) async {
    reopened.add(day);
    return plan(id);
  }
}

Future<void> _open(
  WidgetTester tester,
  _Repo repo,
  DateTime now, [
  String at = '/trips/plan/p1/today',
]) async {
  tester.view.physicalSize = const Size(1080, 4200);
  tester.view.devicePixelRatio = 2.7;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(
          body: StartTripCard(trip: PlanSummary.fromJson(repo.json)),
        ),
      ),
      GoRoute(
        path: '/trips/plan/:id/today',
        builder: (_, s) => TodayScreen(planId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/trips/plan/:id/close/:day',
        builder: (_, s) => CloseDayScreen(
          planId: s.pathParameters['id']!,
          day: int.parse(s.pathParameters['day']!),
        ),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        plannerRepositoryProvider.overrideWithValue(repo),
        clockProvider.overrideWithValue(() => now),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  final plan = PlanView.fromJson(_json());
  DateTime at(int day, int hour, [int minute = 0]) =>
      DateTime(2027, 3, day, hour, minute);
  String? next(int hour, [int minute = 0]) =>
      nextUp(plan.days[1], at(7, hour, minute))?.id;

  group('where the trip is', () {
    test('today by the phone, the first day before and the last after', () {
      expect(todayOf(plan, at(5, 12))?.n, 1);
      expect(todayOf(plan, at(7, 0))?.n, 2);
      expect(todayOf(plan, at(9, 12))?.n, 3);
    });

    test('next up follows the clock and leaves behind what has passed', () {
      expect(next(7), 'wat');
      expect(next(10), 'wat', reason: 'still going on');
      expect(next(11), 'eat');
      expect(next(16), 'boat');
      expect(next(22), isNull);
    });

    test('what is ticked is not next, and a note never is', () {
      final item = nextUp(
        plan.days[1],
        at(7, 9),
        visit: (i) => i.id == 'wat' ? 'visited' : '',
      );
      expect(item?.id, 'eat');
    });

    test('a trip going on is current and live, and over after two days', () {
      final trip = plan.summary;
      expect(trip.isLive(at(7, 9)), isTrue);
      expect(trip.isLive(at(10, 9)), isTrue);
      expect(trip.isLive(at(11, 9)), isFalse);
      expect(trip.isCurrent(at(7, 9)), isTrue);
      final fresh = PlanSummary.fromJson(_json(started: false));
      expect(fresh.canStart(at(4, 9)), isFalse);
      expect(fresh.canStart(at(5, 9)), isTrue);
      expect(fresh.canStart(at(9, 9)), isFalse);
      expect(fresh.isCurrent(at(7, 9)), isTrue, reason: 'stays on Home');
      expect(
        PlanSummary.fromJson(_json(started: false, role: 'viewer'))
            .canStart(at(6, 9)),
        isFalse,
      );
      expect(
        PlanSummary.fromJson(_json(ended: true)).isCurrent(at(8, 9)),
        isFalse,
      );
    });

    test('a forgotten yesterday is asked about, a closed one is not', () {
      expect(forgottenDay(plan, at(7, 9)), isNull);
      expect(forgottenDay(plan, at(8, 9))?.n, 2);
    });

    test('directions go to the pin, or search by name', () {
      final day = plan.days[1];
      final pin = Uri.parse(directionsTo(day.items[1], day)!);
      expect(pin.queryParameters['destination'], '13.7,100.5');
      final named = Uri.parse(directionsTo(day.items[0], day)!);
      expect(named.queryParameters['destination'], 'Wat Pho, Bangkok');
      expect(directionsTo(day.items[2], day), isNull);
    });
  });

  testWidgets('starting a trip opens today', (tester) async {
    final repo = _Repo(_json(started: false));
    await _open(tester, repo, at(6, 9), '/');
    expect(find.text('Thailand starts today'), findsOneWidget);
    await tester.tap(find.text('Start trip'));
    await tester.pumpAndSettle();
    expect(find.byType(TodayScreen), findsOneWidget);
    expect(find.text('Day 1 of 3, Bangkok'), findsOneWidget);
  });

  testWidgets('today shows what is next with its code; Visited moves on', (
    tester,
  ) async {
    final repo = _Repo(_json());
    await _open(tester, repo, at(7, 12));
    expect(find.text('Next up, 13:00'), findsOneWidget);
    expect(find.text('Code AB12'), findsOneWidget);
    await tester.tap(find.text('Visited'));
    await tester.pumpAndSettle();
    expect(repo.visits, [('eat', 'visited')]);
    expect(find.text('Next up, 17:00'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(repo.visits.last, ('eat', ''));
  });

  testWidgets('a flight without a time does not say "by" nothing', (
    tester,
  ) async {
    final json = _json();
    ((json['days'] as List)[2]['items'] as List)[0] = _item(
      'fly',
      3,
      '',
      'Flight',
      'BKK to BLR',
      {
        'ride': {
          'airport': {'code': 'BKK', 'name': 'Bangkok'},
        },
      },
    );
    await _open(tester, _Repo(json), DateTime(2027, 3, 8, 9));
    expect(find.text('Be at Bangkok airport'), findsOneWidget);
  });

  testWidgets('a tick that did not save goes back', (tester) async {
    final repo = _Repo(_json())..fails = true;
    await _open(tester, repo, at(7, 12));
    await tester.tap(find.text('Visited'));
    await tester.pumpAndSettle();
    expect(find.text('Next up, 13:00'), findsOneWidget);
    expect(find.textContaining('Something went wrong'), findsOneWidget);
  });

  testWidgets('people who only look cannot tick or close', (tester) async {
    await _open(tester, _Repo(_json(role: 'viewer')), at(7, 12));
    expect(find.text('Chinatown'), findsOneWidget);
    expect(find.text('Visited'), findsNothing);
    expect(find.text('Close day 2'), findsNothing);
  });

  testWidgets('closing a day sends ticks, moves, skips and the line', (
    tester,
  ) async {
    final repo = _Repo(_json());
    await _open(tester, repo, at(7, 20));
    await tester.tap(find.text('Close day 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wat Pho'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tomorrow').first);
    await tester.tap(find.text('Skip').last);
    await tester.enterText(find.byType(TextField), '  Loved it ');
    await tester.pumpAndSettle();
    expect(find.textContaining('booking itself does not move'), findsOneWidget);
    await tester.tap(find.widgetWithText(HueButton, 'Close day 2'));
    await tester.pumpAndSettle();
    expect(repo.closed.single.$1, 2);
    expect(repo.closed.single.$2, {
      'line': 'Loved it',
      'visited': ['wat'],
      'skipped': ['boat'],
      'moved': [
        {'id': 'eat', 'day': 3},
      ],
    });
    expect(find.byType(TodayScreen), findsOneWidget);
  });

  testWidgets('nothing has to be filled in, and a closed day opens again', (
    tester,
  ) async {
    final repo = _Repo(_json());
    await _open(tester, repo, at(7, 20), '/trips/plan/p1/close/2');
    await tester.tap(find.widgetWithText(HueButton, 'Close day 2'));
    await tester.pumpAndSettle();
    expect(repo.closed.single.$2['visited'], isEmpty);
    await tester.tap(find.text('Hot and happy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open this day again'));
    await tester.pumpAndSettle();
    expect(repo.reopened, [1]);
  });

  testWidgets('it all fits a small phone with large text', (tester) async {
    final repo = _Repo(_json());
    for (final at_ in ['today', 'close/2']) {
      await _open(tester, repo, at(7, 12), '/trips/plan/p1/$at_');
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      await tester.pumpWidget(const SizedBox());
    }
  });
}
