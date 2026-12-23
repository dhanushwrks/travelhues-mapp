import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelhues_mapp/features/planner/ai_plan_screen.dart';
import 'package:travelhues_mapp/features/planner/plan_overview.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/travel_booking.dart';
import 'package:travelhues_mapp/features/planner/traveler_tabs.dart';

PlanView _plan({
  List<Map<String, dynamic>> todo = const [],
  bool dated = false,
}) => PlanView.fromJson({
  'id': 'p1',
  'title': 'Vietnam trip',
  'destination': 'Vietnam',
  'places': ['Hanoi'],
  'travellers': 2,
  'nights': 3,
  'dateRange': dated ? 'Tue 4 May – Fri 7 May' : 'May 2027 · 4 days',
  'todo': todo,
  'answers': {
    'destination': 'Vietnam',
    'dateMode': dated ? 'specific' : 'flexible',
    'month': 'May 2027',
    if (dated) 'startDate': '2027-05-04',
    'days': 4,
  },
  'days': [
    for (var n = 1; n <= 4; n++)
      {'n': n, 'label': 'Day $n', 'place': 'Hanoi', 'items': <Object>[]},
  ],
});

Draft _draft(String title) => Draft(
  fromAi: true,
  headline: 'Four days',
  summary: '',
  stops: const [],
  days: [
    DraftDay(
      n: 1,
      dow: '',
      num: '',
      label: 'Day 1',
      place: 'Hanoi',
      items: [DraftItem(time: '', kind: 'Sight', title: title, sub: '')],
    ),
  ],
);

class _Repo extends PlannerRepository {
  _Repo() : super(Dio());
  final asked = <String>[];
  @override
  Future<PackingList> packing(String planId) => throw UnimplementedError();
  String kind = '';
  @override
  Future<List<TripCard>> catalog(CatalogQuery q) async {
    asked.add(q.q);
    return const [];
  }

  @override
  Future<PlaceSearchResult> searchAround(
    String destination,
    String place,
    String q, {
    String kind = '',
  }) async {
    this.kind = kind;
    return PlaceSearchResult.fromJson({
      'place': place,
      'source': 'google',
      'results': [
        {'placeId': 'x', 'name': 'Lotte Hotel Hanoi', 'kind': 'Stay'},
      ],
    });
  }
}

Future<void> _show(WidgetTester tester, Widget child, _Repo repo) async {
  tester.view.physicalSize = const Size(400, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [plannerRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(home: Scaffold(body: child)),
    ),
  );
  await tester.pump();
}

void main() {
  test('a stay starts on the nights that still need a bed', () {
    final open = _plan(
      todo: [
        {'kind': 'Flight', 'day': 1, 'nights': 0},
        {'kind': 'Stay', 'place': 'Hanoi', 'day': 1, 'nights': 2},
        {'kind': 'Stay', 'place': 'Hue', 'day': 3, 'nights': 1},
      ],
    );
    expect(open.bedFor(2), (day: 1, nights: 2));
    expect(open.bedFor(3), (day: 3, nights: 1));
    // The day they leave has no night: the first gap.
    expect(open.bedFor(4), (day: 1, nights: 2));
    // Everything has a bed: the day they look at, never past the last night.
    expect(_plan().bedFor(2), (day: 2, nights: 1));
    expect(_plan().bedFor(4), (day: 3, nights: 1));
  });

  test('changes to a draft fit what is in it', () {
    expect(changesFor(_draft('Hoan Kiem Lake')), [
      'Slower mornings',
      'More food stops',
    ]);
    expect(changesFor(_draft('Kata Beach')), contains('One more beach day'));
    expect(changesFor(_draft('Wat Pho')), contains('Fewer temples'));
    expect(changesFor(_draft('Temple of Literature')), hasLength(3));
  });

  for (final (dated, line) in [
    (false, '4 days · 2 travellers · May 2027'),
    (true, '4 days · 2 travellers · Tue 4 May – Fri 7 May'),
  ]) {
    testWidgets('the overview says $line', (tester) async {
      await _show(
        tester,
        SingleChildScrollView(
          child: TripOverview(
            plan: _plan(dated: dated),
            onDay: (_) {},
            onTab: (_) {},
            onView: () {},
            map: const SizedBox(),
          ),
        ),
        _Repo(),
      );
      expect(find.text(line), findsOneWidget);
    });
  }

  testWidgets('Discover searches while they type, once they pause', (
    tester,
  ) async {
    final repo = _Repo();
    await _show(tester, const DiscoverScreen(), repo);
    await tester.enterText(find.byType(TextField), 'Kra');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), 'Krabi');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(repo.asked, ['', 'Krabi']);
  });

  testWidgets('the stay form asks for stays only', (tester) async {
    final repo = _Repo();
    await _show(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showBookedStaySheet(
            context,
            answers: _plan().answers,
            route: const [
              RouteStop(place: 'Hanoi', nights: 3, country: 'Vietnam'),
            ],
            day: 1,
            nights: 3,
          ),
          child: const Text('open'),
        ),
      ),
      repo,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Lotte');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(repo.kind, 'Stay');
    await tester.tap(find.text('Lotte Hotel Hanoi'));
    await tester.pumpAndSettle();
    expect(find.text('Check out Day 4'), findsOneWidget);
  });
}
