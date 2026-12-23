import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/india/india_models.dart';
import 'package:travelhues_mapp/features/india/india_parts.dart';
import 'package:travelhues_mapp/features/india/india_screen.dart';
import 'package:travelhues_mapp/features/india/india_shapes.dart';
import 'package:travelhues_mapp/features/places/place_page_models.dart';
import 'package:travelhues_mapp/features/places/place_page_screen.dart';
import 'package:travelhues_mapp/features/planner/getting_there.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/shared/where.dart';

/// What the API answers for a few states, shortened.
final _api = jsonDecode(
  File('test/fixtures/india.json').readAsStringSync(),
) as Map<String, dynamic>;

/// The outlines the app carries, read once.
final _map = IndiaMap.fromJson(
  jsonDecode(File('assets/india/states.json').readAsStringSync())
      as Map<String, dynamic>,
);

final _states = [
  for (final m in _api['states']['states'] as List)
    IndiaState.fromJson((m as Map).cast()),
];

class _Planner extends PlannerRepository {
  _Planner() : super(Dio());
  var places = 0;

  @override
  Future<List<IndiaState>> indiaStates() async => _states;
  @override
  Future<List<IndiaPlace>> indiaPlaces() async {
    places++;
    return [
      for (final m in _api['places']['places'] as List)
        IndiaPlace.fromJson((m as Map).cast()),
    ];
  }

  @override
  Future<GuidePage> guidePage(
    String id, {
    GuideKind kind = GuideKind.place,
  }) async =>
      GuidePage.fromJson((_api[id] as Map).cast<String, dynamic>(), kind: kind);
  @override
  Future<PlacePhoto?> placePhoto(PlaceAsk ask) async => null;
}

/// A phone that answers as we set it.
class _Phone extends Locator {
  _Phone(this.answer, {this.where, this.before = false});
  final WhereAnswer answer;
  final Where? where;

  /// They said yes on an earlier day.
  final bool before;
  final settingsOf = <bool>[];
  var asked = 0;

  @override
  Future<bool> allowed() async => before;
  @override
  Future<WhereAnswer> ask() async {
    asked++;
    return answer;
  }

  @override
  Future<Where?> at() async => where;
  @override
  Future<void> settings({required bool app}) async => settingsOf.add(app);
}

const _kochi = Where(9.97, 76.28);
const _paris = Where(48.85, 2.35);

typedef _Opened = ({List<String> went, _Planner planner});

Future<_Opened> _open(
  WidgetTester tester,
  Widget child, {
  Locator? phone,
  Size size = const Size(390, 820),
  double text = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final went = <String>[];
  final planner = _Planner();
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => child),
      for (final path in ['/state/:id', '/india', '/place/:id', '/trips/new'])
        GoRoute(
          path: path,
          builder: (_, state) {
            went.add('${state.uri}');
            return const SizedBox();
          },
        ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        plannerRepositoryProvider.overrideWithValue(planner),
        indiaMapProvider.overrideWith((ref) => _map),
        locatorProvider.overrideWithValue(phone ?? _Phone(WhereAnswer.no)),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, app) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(text)),
          child: app!,
        ),
      ),
    ),
  );
  await _settle(tester);
  return (went: went, planner: planner);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Widget get _home => Scaffold(
  body: SingleChildScrollView(child: ExploreIndia(states: _states)),
);

ProviderContainer _of(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('Home has a card for each state, with its shape and culture', (
    tester,
  ) async {
    final (:went, :planner) = await _open(tester, _home);
    expect(find.text('Explore India'), findsOneWidget);
    expect(find.text(_states.first.name), findsOneWidget);
    expect(find.text(_states.first.culture), findsOneWidget);
    expect(find.byType(StateShape), findsWidgets);
    // Nobody was asked for their location, and nothing nearby was looked up.
    expect(find.text('See what is near you'), findsOneWidget);
    expect(planner.places, 0);
    await tester.tap(find.text(_states.first.name));
    await _settle(tester);
    expect(went, ['/state/${_states.first.id}']);
  });

  testWidgets('their location puts their state and places nearby first', (
    tester,
  ) async {
    final phone = _Phone(WhereAnswer.yes, where: _kochi);
    final (went: _, :planner) = await _open(tester, _home, phone: phone);
    expect(phone.asked, 0);
    await tester.tap(find.text('See what is near you'));
    await _settle(tester);
    expect(phone.asked, 1);
    expect(planner.places, 1);
    expect(find.text('See what is near you'), findsNothing);
    expect(find.text('Trips from Kochi'), findsOneWidget);
    expect(find.text('You are here'), findsOneWidget);
    expect(
      tester.widget<StateCard>(find.byType(StateCard).first).state.id,
      'kerala',
    );
    expect(find.text('Fort Kochi'), findsOneWidget);
    expect(find.text('Close by, Kerala'), findsWidgets);
    final near = _of(tester).read(nearMeProvider);
    expect(near.map((p) => p.km), everyElement(lessThanOrEqualTo(500)));
    expect([
      for (var i = 1; i < near.length; i++) near[i].km >= near[i - 1].km,
    ], everyElement(isTrue));
  });

  testWidgets(
    'a no changes nothing, and the phone\u2019s own no can be undone',
    (tester) async {
      await _open(tester, _home, phone: _Phone(WhereAnswer.no));
      await tester.tap(find.text('See what is near you'));
      await _settle(tester);
      expect(
        find.text('No problem. Everything works without it.'),
        findsOneWidget,
      );
      expect(find.text('See what is near you'), findsOneWidget);
    },
  );

  for (final (answer, says, button, app) in [
    (WhereAnswer.never, 'Your phone does not let', 'Settings', true),
    (WhereAnswer.off, 'Location is off', 'Turn on', false),
  ]) {
    testWidgets('${answer.name}: shows the way to the settings', (
      tester,
    ) async {
      final phone = _Phone(answer);
      await _open(tester, _home, phone: phone);
      await tester.tap(find.text('See what is near you'));
      await _settle(tester);
      expect(find.textContaining(says), findsOneWidget);
      await tester.tap(find.text(button));
      await _settle(tester);
      expect(phone.settingsOf, [app]);
    });
  }

  testWidgets('a yes is remembered, until they turn it off in the app', (
    tester,
  ) async {
    final phone = _Phone(WhereAnswer.yes, where: _kochi, before: true);
    await _open(tester, _home, phone: phone);
    expect(phone.asked, 0);
    expect(find.text('You are here'), findsOneWidget);
    await _of(tester).read(whereProvider.notifier).turnOff();
    await _settle(tester);
    expect(find.text('You are here'), findsNothing);
    // The phone still allows it; the app no longer looks.
    _of(tester).invalidate(whereProvider);
    await _settle(tester);
    expect(_of(tester).read(whereProvider), isNull);
    expect(
      await _of(tester).read(secureStorageProvider).readAll(),
      isNot(contains('9.97')),
    );
  });

  testWidgets('outside India nothing is near, and nothing breaks', (
    tester,
  ) async {
    await _open(
      tester,
      _home,
      phone: _Phone(WhereAnswer.yes, where: _paris, before: true),
    );
    expect(find.text('You are here'), findsNothing);
    expect(find.textContaining('Trips from'), findsNothing);
    expect(find.byType(StateCard), findsWidgets);
  });

  testWidgets('a trip starts from the town they are in', (tester) async {
    var getting = const Getting();
    await _open(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (context, set) => GettingForm(
              destination: 'Goa',
              value: getting,
              onChanged: (g) => set(() => getting = g),
              onDone: () {},
            ),
          ),
        ),
      ),
      phone: _Phone(WhereAnswer.yes, where: _kochi),
    );
    await tester.tap(find.text('Use my location'));
    await _settle(tester);
    expect(getting.from, 'Kochi');
  });

  testWidgets('a tap on the map picks the state under it', (tester) async {
    final (:went, planner: _) = await _open(tester, const IndiaScreen());
    final map = _of(tester).read(indiaMapProvider).requireValue;
    final paint = find
        .descendant(
          of: find.byType(InteractiveViewer),
          matching: find.byType(CustomPaint),
        )
        .first;
    Future<void> tap(double lat, double lng) async {
      final rect = tester.getRect(paint);
      final spot = IndiaMap.spot(lat, lng);
      await tester.tapAt(
        rect.topLeft +
            Offset(
              (spot.dx - map.box.left) / map.box.width * rect.width,
              (spot.dy - map.box.top) / map.box.height * rect.height,
            ),
      );
      await _settle(tester);
    }

    await tap(26.6, 72.9);
    expect(find.text('Rajasthan'), findsOneWidget);
    // Delhi, not Haryana around it.
    await tap(28.61, 77.2);
    expect(find.text('Rajasthan'), findsNothing);
    await tester.tap(find.text('Delhi').first);
    await _settle(tester);
    expect(went, ['/state/delhi']);
  });

  testWidgets('a state page has places, food, festivals and history', (
    tester,
  ) async {
    await _open(
      tester,
      const PlacePageScreen(id: 'kerala', kind: GuideKind.state),
    );
    expect(find.text('Kerala'), findsWidgets);
    for (final (tab, shows) in [
      ('Places', 'Alappuzha'),
      ('Food', 'Sadya'),
      ('Festivals and arts', 'Onam'),
      ('History', 'Vasco da Gama'),
    ]) {
      await tester.tap(find.byTooltip(tab));
      await _settle(tester);
      expect(find.text(shows), findsWidgets, reason: tab);
    }
  });

  testWidgets('a state with a permit says so, with the official site', (
    tester,
  ) async {
    await _open(
      tester,
      const PlacePageScreen(id: 'nagaland', kind: GuideKind.state),
      size: const Size(390, 3000),
    );
    expect(find.text('Inner Line Permit'), findsOneWidget);
  });

  for (final (name, child) in [
    ('Home', _home),
    ('India', const IndiaScreen()),
    ('a state', const PlacePageScreen(id: 'kerala', kind: GuideKind.state)),
  ]) {
    testWidgets('$name fits a small phone with large text', (tester) async {
      await _open(
        tester,
        child,
        size: const Size(320, 640),
        text: 1.5,
        phone: _Phone(WhereAnswer.yes, where: _kochi, before: true),
      );
      expect(tester.takeException(), isNull);
      final page = find.byType(Scrollable).first;
      for (var i = 0; i < 8; i++) {
        await tester.drag(page, const Offset(0, -400), warnIfMissed: false);
        await _settle(tester);
        expect(tester.takeException(), isNull);
      }
    });
  }

  test('the outlines cover every state we list', () {
    final map = _map;
    expect(map.states, hasLength(36));
    for (final s in _states) {
      expect(map.states.keys, contains(s.id));
    }
    for (final (where, id) in [
      (_kochi, 'kerala'),
      // On the shore, just off the rough outline.
      (const Where(9.9658, 76.2421), 'kerala'),
      (const Where(12.97, 77.59), 'karnataka'),
      (const Where(34.08, 74.8), 'jammu-and-kashmir'),
      (const Where(34.16, 77.58), 'ladakh'),
      (const Where(27.59, 91.87), 'arunachal-pradesh'),
      (const Where(11.67, 92.73), 'andaman'),
      (const Where(10.57, 72.64), 'lakshadweep'),
    ]) {
      expect(map.at(where)?.id, id);
    }
    expect(map.at(_paris), isNull);
    // The sea between the islands and Kerala.
    expect(map.at(const Where(10, 74.8)), isNull);
    expect(map.townNear(_kochi), 'Kochi');
    expect(map.townNear(_paris), '');
  });
}
