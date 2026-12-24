import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/features/planner/help_screen.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/today_screen.dart';
import 'package:travelhues_mapp/features/planner/trip_mode.dart';
import 'package:travelhues_mapp/features/planner/trip_photos.dart';

Map<String, dynamic> _mission(String name, double lat, double lng, String no) =>
    {
      'name': name,
      'address': '$name street',
      'mapUrl': 'https://www.google.com/maps/search/?api=1&query=$name',
      'lat': lat,
      'lng': lng,
      'phones': [
        {'label': 'Emergency', 'number': no},
      ],
    };

/// A day in Bangkok, then two in Osaka.
Map<String, dynamic> _json({bool started = true, List<Object>? help}) => {
  'id': 'p1',
  'title': 'Two countries',
  'destination': 'Thailand',
  'startDate': '2027-03-06',
  'endDate': '2027-03-08',
  'share': {'role': 'owner', 'people': []},
  'progress': {
    'startedAt': started ? '2027-03-06T02:00:00.000Z' : '',
    'endedAt': '',
  },
  'stops': [
    {'id': 's1', 'place': 'Bangkok', 'country': 'Thailand', 'nights': 1},
    {
      'id': 's2',
      'place': 'Osaka',
      'country': 'Japan',
      'nights': 1,
      'lat': 34.69,
      'lng': 135.5,
    },
  ],
  'checks': [
    {'id': 'insurance', 'title': 'Travel insurance'},
  ],
  'help':
      help ??
      [
        {
          'country': 'TH',
          'countryName': 'Thailand',
          'names': ['Thailand'],
          'numbers': [
            {'label': 'Ambulance', 'number': '1669'},
            {'label': 'Tourist police', 'number': '1155'},
          ],
          'missions': [_mission('Bangkok embassy', 13.75, 100.5, '+661')],
          'checkedOn': '2026-12-24',
          'sources': [
            {'label': 'UK travel advice', 'url': 'https://www.gov.uk/'},
          ],
        },
        {
          'country': 'JP',
          'countryName': 'Japan',
          'names': ['Japan'],
          'numbers': [
            {'label': 'Ambulance and fire', 'number': '119'},
          ],
          'missions': [
            _mission('Tokyo embassy', 35.68, 139.76, '+813'),
            _mission('Osaka consulate', 34.69, 135.5, '+816'),
          ],
        },
      ],
  'days': [
    {
      'n': 1,
      'date': '2027-03-06',
      'place': 'Bangkok',
      'country': 'Thailand',
      'stay': 'Riverside Inn',
      'items': [
        {
          'id': 'inn',
          'day': 1,
          'time': '14:00',
          'kind': 'Stay',
          'title': 'Riverside Inn',
          'booking': 'booked',
          'place': {'placeId': 'x', 'address': '12 Charoen Krung Road'},
        },
        {
          'id': 'wat',
          'day': 1,
          'time': '16:00',
          'kind': 'Sight',
          'title': 'Wat Pho',
          'booking': 'none',
        },
      ],
    },
    {
      'n': 2,
      'date': '2027-03-07',
      'place': 'Osaka',
      'country': 'Japan',
      'items': [],
    },
    {
      'n': 3,
      'date': '2027-03-08',
      'place': 'Osaka',
      'country': 'Japan',
      'last': true,
      'items': [],
    },
  ],
};

class _Repo extends PlannerRepository {
  _Repo(this.json) : super(Dio());
  final Map<String, dynamic> json;
  final asked = <(String, DateTime?)>[];

  @override
  Future<PlanView> plan(String id) async => PlanView.fromJson(json);
  @override
  Future<Journal> journal(String id) async => const Journal();
  @override
  Future<({String answer, List<TripChange> changes})> ask(
    String id,
    String message, {
    List<({bool me, String text})> history = const [],
    int day = 0,
    DateTime? now,
  }) async {
    asked.add((message, now));
    return (answer: 'Go inside.', changes: const <TripChange>[]);
  }
}

Future<void> _open(
  WidgetTester t,
  _Repo repo,
  DateTime now, {
  String at = 'help',
  Size size = const Size(1080, 7200),
  double text = 1,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 2.7;
  addTearDown(t.view.reset);
  final router = GoRouter(
    initialLocation: '/trips/plan/p1/$at',
    routes: [
      GoRoute(
        path: '/trips/plan/:id/today',
        builder: (_, s) => TodayScreen(planId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/trips/plan/:id/help',
        builder: (_, s) => TripHelpScreen(planId: s.pathParameters['id']!),
      ),
    ],
  );
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        plannerRepositoryProvider.overrideWithValue(repo),
        clockProvider.overrideWithValue(() => now),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  final first = DateTime(2027, 3, 6, 15, 5);
  final second = DateTime(2027, 3, 7, 11);

  test('goes by the country and the town of today', () {
    final plan = PlanView.fromJson(_json());
    expect(helpToday(plan, first)?.country, 'TH');
    final japan = helpToday(plan, second)!;
    expect(japan.country, 'JP');
    expect(nearestFirst(plan, japan, second).map((m) => m.name), [
      'Osaka consulate',
      'Tokyo embassy',
    ]);
    // From Bangkok the list stays as it came.
    expect(nearestFirst(plan, japan, first).first.name, 'Tokyo embassy');
    expect(helpToday(PlanView.fromJson(_json(help: [])), first), isNull);
  });

  testWidgets('the numbers, the stay and the embassy, one tap from a call', (
    t,
  ) async {
    final calls = <String>[];
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      m,
    ) async {
      calls.add('${(m.arguments as Map)['url']}');
      return true;
    });
    await _open(t, _Repo(_json()), first);
    expect(find.text('Emergency in Thailand'), findsOneWidget);
    expect(find.text('1669'), findsOneWidget);
    expect(find.text('12 Charoen Krung Road'), findsOneWidget);
    expect(find.text('Bangkok embassy'), findsOneWidget);
    expect(find.text('If a passport is lost'), findsOneWidget);
    expect(find.text('No policy added to this trip'), findsOneWidget);
    expect(find.textContaining('24 December 2026'), findsOneWidget);
    expect(calls, isEmpty, reason: 'nothing is called by itself');
    await t.tap(find.text('1669'));
    await t.pumpAndSettle();
    expect(calls, contains('tel:1669'));

    await t.tap(find.text('Japan'));
    await t.pumpAndSettle();
    expect(find.text('119'), findsOneWidget);
    expect(find.text('1669'), findsNothing);
  });

  testWidgets('says so when there are no checked numbers', (t) async {
    await _open(
      t,
      _Repo(
        _json(
          help: [
            {
              'country': 'MN',
              'countryName': 'Mongolia',
              'names': ['Thailand'],
              'numbers': [],
              'missions': [],
              'sources': [],
            },
          ],
        ),
      ),
      first,
    );
    expect(
      find.textContaining('no checked emergency numbers for Mongolia'),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('fits a small phone with large letters', (t) async {
    await _open(
      t,
      _Repo(_json()),
      first,
      size: const Size(864, 1728),
      text: 1.6,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('Today leads to help, and asks Niya with the clock', (t) async {
    final repo = _Repo(_json());
    await _open(t, repo, first, at: 'today');
    await t.tap(find.text('It is raining'));
    await t.pumpAndSettle();
    expect(repo.asked, [('It is raining', first)]);
    expect(find.text('Go inside.'), findsOneWidget);
    await t.tap(find.byTooltip('Close'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Help'));
    await t.pumpAndSettle();
    expect(find.byType(TripHelpScreen), findsOneWidget);
  });

  testWidgets('Niya leads to help herself', (t) async {
    await _open(t, _Repo(_json()), first, at: 'today');
    await t.tap(find.text('Ask Niya'));
    await t.pumpAndSettle();
    expect(find.text('What now?'), findsNWidgets(2));
    await t.tap(find.text('I need help'));
    await t.pumpAndSettle();
    expect(find.byType(TripHelpScreen), findsOneWidget);
  });

  testWidgets('before the start she is asked without the clock', (t) async {
    final repo = _Repo(_json(started: false));
    await _open(t, repo, first, at: 'today');
    expect(find.text('It is raining'), findsNothing);
    await t.tap(find.text('Ask Niya'));
    await t.pumpAndSettle();
    expect(find.text('I need help'), findsNothing);
    await t.tap(find.text('What is still to book?'));
    await t.pumpAndSettle();
    expect(repo.asked, [('What is still to book?', null)]);
  });
}
