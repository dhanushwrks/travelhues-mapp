import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/private_box.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/planner/experts.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/trip_menu.dart';
import 'package:travelhues_mapp/features/planner/trip_save.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

Map<String, dynamic> _file(String id, {bool pdf = false}) => {
  'id': id,
  'fileName': pdf ? '$id.pdf' : '$id.png',
  'mimeType': pdf ? 'application/pdf' : 'image/png',
  'sizeBytes': 70,
};

Map<String, dynamic> _trip({String role = 'owner'}) => {
  'id': 'p1',
  'title': 'Slow Thailand',
  'destination': 'Thailand',
  'cover': 'krabi',
  'startDate': '2027-03-06',
  'endDate': '2027-03-07',
  'dateRange': '6 to 7 Mar 2027',
  'share': {'role': role, 'people': []},
  'stops': [],
  'checks': [
    {
      'id': 'visa',
      'title': 'Visa',
      'sub': '',
      'files': [_file('visa', pdf: true)],
    },
  ],
  'days': [
    {
      'n': 1,
      'date': '2027-03-06',
      'place': 'Bangkok',
      'items': [
        {
          'id': 'boat',
          'day': 1,
          'kind': 'Activity',
          'title': 'River cruise',
          'booking': 'booked',
          'files': [_file('boat')],
        },
      ],
    },
  ],
};

class _Server implements HttpClientAdapter {
  bool up = true;
  String broken = '';
  final asked = <String>[];
  Map<String, dynamic> trip = _trip();

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async {
    if (!up) {
      throw DioException(
        requestOptions: o,
        type: DioExceptionType.connectionError,
      );
    }
    final path = o.uri.path;
    asked.add(path);
    ResponseBody json(Object? v, [int status = 200]) => ResponseBody.fromString(
      jsonEncode(v),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
    if (path == '/me/plans') return json([trip]);
    if (path.endsWith('/packing')) {
      return json({
        'groups': ['Clothes'],
        'items': [
          {'id': 'k1', 'title': 'Hat', 'group': 'Clothes', 'packed': false},
        ],
      });
    }
    if (path.endsWith('/link')) {
      final id = path.split('/')[4];
      return id == broken ? json({}, 500) : json({'url': '/files/$id?t=1'});
    }
    if (path.startsWith('/files/')) return ResponseBody.fromBytes(_png, 200);
    if (path == '/planner/experts') {
      return json([
        {
          'creator': {'displayName': 'Ploy Suwan', 'username': 'ploy'},
          'places': ['Krabi', 'Bangkok'],
          'rating': 4.8,
          'reviews': 12,
          'services': [
            {'kind': 'dm', 'priceInr': 499},
            {'kind': 'call', 'priceInr': 1499},
          ],
        },
      ]);
    }
    return json(trip);
  }
}

class _SignedIn extends SessionController {
  @override
  Future<Session?> build() async =>
      const Session(
        token: 't',
        role: SessionRole.traveler,
        username: 'dev',
        displayName: 'Dev',
      );
}

typedef _Phone = ({ProviderContainer c, MemoryBox box, _Server server});

_Phone _phone({MemoryBox? box, _Server? server}) {
  final at = server ?? _Server();
  final kept = box ?? MemoryBox();
  final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
    ..httpClientAdapter = at;
  final c = ProviderContainer(
    overrides: [
      privateBoxProvider.overrideWithValue(kept),
      sessionProvider.overrideWith(_SignedIn.new),
      plannerRepositoryProvider.overrideWithValue(
        PlannerRepository(dio, copies: kept),
      ),
    ],
  );
  addTearDown(c.dispose);
  return (c: c, box: kept, server: at);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('a saved trip opens later without a connection, tickets too', () async {
    final a = _phone();
    expect(await a.c.read(savedTripsProvider.notifier).save('p1'), true);
    final saved = a.c.read(savedTripsProvider).trips['p1']!;
    expect(saved.files, unorderedEquals(['boat', 'visa']));
    expect(saved.missing, 0);

    // The app was closed, and there is no connection now.
    final b = _phone(box: a.box, server: _Server()..up = false);
    final saver = b.c.read(savedTripsProvider.notifier);
    expect(await saver.ticket('p1', 'boat'), _png);
    expect(await saver.ticket('p1', 'other'), isNull);
    final repo = b.c.read(plannerRepositoryProvider);
    expect((await repo.plan('p1')).summary.title, 'Slow Thailand');
    expect((await repo.packing('p1')).items.single.title, 'Hat');
    expect((await repo.myPlans()).single.id, 'p1');

    // Off the phone again: no ticket is left behind.
    await saver.forget('p1');
    expect(b.c.read(savedTripsProvider).trips, isEmpty);
    expect(a.box.files.keys.where((k) => k.startsWith('ticket-')), isEmpty);
  });

  test('says what is missing, and gets it with the next save', () async {
    final a = _phone();
    a.server.broken = 'visa';
    final saver = a.c.read(savedTripsProvider.notifier);
    await saver.save('p1');
    expect(a.c.read(savedTripsProvider).trips['p1']!.missing, 1);

    a.server
      ..broken = ''
      ..asked.clear();
    await saver.save('p1');
    expect(a.c.read(savedTripsProvider).trips['p1']!.missing, 0);
    // The one it had is not fetched twice.
    expect(a.server.asked.where((p) => p.startsWith('/files/')), [
      '/files/visa',
    ]);

    // A ticket taken off the trip leaves the phone.
    a.server.trip = _trip()..['checks'] = [];
    await saver.save('p1');
    expect(a.box.files.keys, isNot(contains('ticket-visa')));
  });

  test('cannot be saved without a connection, and says so', () async {
    final a = _phone()..server.up = false;
    expect(await a.c.read(savedTripsProvider.notifier).save('p1'), false);
    final s = a.c.read(savedTripsProvider);
    expect(s.trips, isEmpty);
    expect(s.busy, '');
    expect(s.error, contains('Connect to the internet'));
  });

  Future<_Phone> menu(WidgetTester tester, {String role = 'owner'}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final p = _phone(server: _Server()..trip = _trip(role: role));
    final plan = PlanView.fromJson(p.server.trip);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: p.c,
        child: MaterialApp.router(
          routerConfig: GoRouter(
            routes: [
              GoRoute(
                path: '/',
                builder: (context, _) => Scaffold(
                  body: TextButton(
                    onPressed: () => showTripMenu(
                      context,
                      plan: plan,
                      onView: () {},
                      onPeople: () {},
                      onRoute: () {},
                      onDates: () {},
                      onName: () {},
                      onDelete: () {},
                      onAgain: () {},
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
              GoRoute(
                path: '/u/:name',
                builder: (_, s) => Scaffold(
                  body: Text('CREATOR ${s.pathParameters['name']}'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await _settle(tester);
    return p;
  }

  testWidgets('the menu saves the trip and leads to a creator', (tester) async {
    final p = await menu(tester);
    expect(find.text('Places and nights'), findsOneWidget);
    expect(find.text('Delete trip'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await _settle(tester);
    expect(find.text('Saved for offline'), findsOneWidget);
    expect(find.textContaining('2 tickets'), findsOneWidget);
    expect(p.c.read(savedTripsProvider).trips.keys, ['p1']);

    expect(find.text('1 creator can help, from ₹499'), findsOneWidget);
    await tester.tap(find.text('Ask someone who has been'));
    await _settle(tester);
    await tester.tap(find.byType(ExpertCard));
    await _settle(tester);
    expect(find.text('CREATOR ploy'), findsOneWidget);
  });

  testWidgets('someone who only looks can read and save, not change', (
    tester,
  ) async {
    await menu(tester, role: 'viewer');
    expect(find.text('View itinerary'), findsOneWidget);
    expect(find.text('Save for offline'), findsOneWidget);
    expect(find.text('Places and nights'), findsNothing);
    expect(find.text('Delete trip'), findsNothing);
  });
}
