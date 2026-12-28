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
import 'package:travelhues_mapp/features/planner/close_day_screen.dart';
import 'package:travelhues_mapp/features/planner/journal_screen.dart';
import 'package:travelhues_mapp/features/planner/journal_writer_screen.dart';
import 'package:travelhues_mapp/features/planner/new_trip_screen.dart';
import 'package:travelhues_mapp/features/planner/plan_screen.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/traveler_tabs.dart';
import 'package:travelhues_mapp/features/planner/trip_photos.dart';
import 'package:travelhues_mapp/shared/hue/hue_kit.dart';
import 'package:travelhues_mapp/shared/hue/hue_pickers.dart';

final _now = DateTime.now();
DateTime _ago(int days) => DateTime(_now.year, _now.month, _now.day - days);

/// Five days that began [ago] days ago, as the server sends them.
Map<String, dynamic> _tripJson(
  String id,
  int ago, {
  String title = 'Thailand',
  Map<String, dynamic> progress = const {'startedAt': '', 'endedAt': ''},
  int booked = 0,
  String role = 'owner',
  Map<int, String> lines = const {},
}) => {
  'id': id,
  'title': title,
  'destination': 'Thailand',
  'countries': ['Thailand'],
  'cover': 'krabi',
  'mode': 'self',
  'dateMode': 'specific',
  'startDate': ymd(_ago(ago)),
  'endDate': ymd(_ago(ago - 4)),
  'dateRange': 'RANGE $id',
  'nights': 4,
  'daysToGo': -ago,
  'travellers': 2,
  'places': ['Krabi'],
  'bookings': {
    'total': booked,
    'done': booked,
    'pct': 100,
    'text': 'No bookings kept',
  },
  'share': {'role': role, 'people': <Object>[]},
  'progress': progress,
  'stops': [
    {'id': 's1', 'place': 'Krabi', 'country': 'Thailand', 'nights': 4, 'day': 1},
  ],
  'todo': <Object>[],
  'missing': [
    if (ago > 4 && role != 'viewer') ...[
      {'kind': 'Flight', 'place': 'Krabi', 'from': '', 'day': 1, 'nights': 0, 'leg': 'there', 'modes': ['Flight']},
      {'kind': 'Stay', 'place': 'Krabi', 'from': '', 'day': 1, 'nights': 1},
      {'kind': 'Move', 'place': 'Phuket', 'from': 'Krabi', 'day': 3, 'nights': 0},
    ],
  ],
  'checks': <Object>[],
  'answers': {'dateMode': 'specific', 'days': 5, 'who': 'Couple'},
  'days': [
    for (var n = 1; n <= 5; n++)
      {
        'n': n,
        'date': ymd(_ago(ago - n + 1)),
        'label': shortDate(_ago(ago - n + 1)),
        'place': 'Krabi',
        'last': n == 5,
        'closedAt': '',
        'line': lines[n] ?? '',
        'items': [
          if (n == 1)
            {'id': 'i1', 'day': 1, 'time': '09:00', 'kind': 'Sight', 'title': 'Railay Beach', 'booking': 'none', 'visit': ''},
          if (n == 2)
            {'id': 'i2', 'day': 2, 'kind': 'Stay', 'title': 'Sea View', 'booking': 'to_book', 'visit': ''},
        ],
      },
  ],
};

class _Repo extends PlannerRepository {
  _Repo({this.trips = const [], this.wishes = const {}}) : super(Dio());
  final List<Map<String, dynamic>> trips;
  final Map<String, dynamic> wishes;
  Map<String, dynamic>? created;
  List<RouteStop>? route;
  Answers? asked;
  final closed = <(int, Map<String, dynamic>)>[];
  final added = <Map<String, dynamic>>[];
  final copied = <(String, DateTime?)>[];
  final sold = <(String, bool, List<String>)>[];
  String memories = '';
  JournalDraft written = const JournalDraft(
    source: 'ai',
    days: [(n: 1, line: 'A slow morning at Railay.'), (n: 2, line: 'Rain.')],
    empty: [3, 4, 5],
  );
  List<TripPhoto> photos = const [];

  @override
  Future<PlanView> addItem(String id, Map<String, dynamic> body) {
    added.add(body);
    return plan(id);
  }

  @override
  Future<PlanView> copyPlan(String id, {DateTime? start}) async {
    copied.add((id, start));
    return PlanView.fromJson(_tripJson('new', -30, title: 'Thailand again'));
  }

  @override
  Future<PlanView> sellTrip(
    String id, {
    bool story = true,
    List<String> photos = const [],
  }) async {
    sold.add((id, story, photos));
    return PlanView.fromJson(_tripJson('new', -30, title: 'Draft to sell'));
  }

  @override
  Future<JournalDraft> writeJournal(String id, {String memories = ''}) async {
    this.memories = memories;
    return written;
  }

  @override
  Future<List<PlanSummary>> myPlans() async => [
    for (final t in trips) PlanSummary.fromJson(t),
  ];
  @override
  Future<PlanView> plan(String id) async =>
      PlanView.fromJson(trips.firstWhere((t) => t['id'] == id));
  @override
  Future<Journal> journal(String id) async =>
      Journal(photos: photos, canShare: true);
  @override
  Future<PlanView> closeDay(String id, int day, Map<String, dynamic> body) {
    closed.add((day, body));
    return plan(id);
  }

  @override
  Future<TripWish> wish(String text) async => TripWish(wishes);
  @override
  Future<List<DestinationPreset>> destinations() async => [];
  @override
  Future<List<TripArea>> areas(String destination) async => const [
    TripArea(name: 'Krabi', region: 'South', nights: 3),
  ];
  @override
  Future<Draft> draft(
    Answers answers, {
    Draft? current,
    String change = '',
  }) async {
    asked = answers;
    return const Draft(
      fromAi: true,
      headline: '5 days in Krabi',
      summary: 'The long boats are yours. The rest is a guess to check.',
      stops: [RouteStop(place: 'Krabi', nights: 4)],
      days: [
        DraftDay(
          n: 1,
          dow: '',
          num: '1',
          label: 'Day 1',
          place: 'Krabi',
          items: [
            DraftItem(time: '10:00', kind: 'Activity', title: 'Long boats', sub: ''),
          ],
        ),
        DraftDay(n: 2, dow: '', num: '2', label: 'Day 2', place: 'Krabi', items: []),
      ],
    );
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
    return PlanView.fromJson(_tripJson('p9', 400));
  }
}

class _SignedIn extends SessionController {
  _SignedIn([this.creator = false]);
  final bool creator;
  @override
  Future<Session?> build() async => Session(
    creator: creator,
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

Future<void> _tap(WidgetTester tester, Finder at) async {
  await tester.ensureVisible(at.first);
  await tester.pump();
  await tester.tap(at.first);
  await _settle(tester);
}

Future<GoRouter> _open(
  WidgetTester tester,
  String at,
  _Repo repo, {
  bool creator = false,
}) async {
  tester.view.physicalSize = const Size(400, 1500);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const TripsTabScreen(),
        routes: [
          GoRoute(
            path: 'trips/new',
            builder: (_, s) =>
                NewTripScreen(past: s.uri.queryParameters['past'] == '1'),
            routes: [
              GoRoute(path: 'ai', builder: (_, _) => const AiPlanScreen()),
            ],
          ),
          GoRoute(
            path: 'trips/plan/:id',
            builder: (_, s) => PlanScreen(
              id: s.pathParameters['id']!,
              day: int.tryParse(s.uri.queryParameters['day'] ?? ''),
              tab: s.uri.queryParameters['tab'] == 'checks'
                  ? 'Before you go'
                  : 'Plan',
            ),
            routes: [
              GoRoute(
                path: 'journal/write',
                builder: (_, s) =>
                    JournalWriterScreen(planId: s.pathParameters['id']!),
              ),
              GoRoute(
                path: 'journal',
                builder: (_, s) => JournalScreen(planId: s.pathParameters['id']!),
              ),
              GoRoute(
                path: 'close/:day',
                builder: (_, s) => CloseDayScreen(
                  planId: s.pathParameters['id']!,
                  day: int.parse(s.pathParameters['day']!),
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(() => _SignedIn(creator)),
        meProvider.overrideWith((ref) async => null),
        plannerRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await _settle(tester);
  return router;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('a trip is over the day after its last day', () {
    PlanSummary trip(int ago, {Map<String, dynamic>? progress}) =>
        PlanSummary.fromJson(_tripJson('p', ago, progress: progress ?? const {}));
    expect(trip(4).isOver(), isFalse);
    expect(trip(5).isOver(), isTrue);
    expect(trip(5).countdown, 'Finished');
    expect(trip(-9).isPast(), isFalse);
    // Started and not finished: the last day can still be closed.
    final live = trip(5, progress: {'startedAt': '2027-01-01', 'endedAt': ''});
    expect(live.isOver(), isFalse);
    expect(live.isPast(), isFalse);
  });

  test('past answers carry their year and no way there', () {
    Answers dated(int ago) => Answers(
      destination: 'Thailand',
      dateMode: 'specific',
      start: _ago(ago),
      end: _ago(ago - 4),
      getting: const Getting(from: 'Mysuru', mode: 'Flight'),
    );
    expect(dated(400).isPast, isTrue);
    expect(dated(400).when, endsWith(' ${_ago(396).year}'));
    expect(dated(400).toJson().containsKey('getting'), isFalse);
    expect(dated(4).isPast, isFalse);
    expect(dated(4).toJson().containsKey('getting'), isTrue);
  });

  testWidgets('the calendar opens on this month, earlier ones on request', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    DateTimeRange? got;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => got = await showHueDates(
                context,
                title: 'When?',
                first: DateTime(2027, 3, 15),
                last: DateTime(2029, 3, 15),
                earlier: DateTime(2017, 3, 15),
                earlierLabel: 'Already been? Add a past trip',
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('March 2027'), findsOneWidget);
    expect(find.byType(HueChip), findsNothing);
    // Days before today do nothing until they ask for them.
    await tester.tap(find.text('14').first);
    await tester.pumpAndSettle();
    expect(find.text('Pick the first day'), findsOneWidget);

    await tester.tap(find.text('Already been? Add a past trip'));
    await tester.pumpAndSettle();
    expect(find.text('March 2027'), findsOneWidget);
    expect(
      tester.widget<HueChip>(find.widgetWithText(HueChip, '2027')).selected,
      isTrue,
    );
    await tester.tap(find.text('2025'));
    await tester.pumpAndSettle();
    expect(find.text('January 2025'), findsOneWidget);
    expect(
      tester.widget<HueChip>(find.widgetWithText(HueChip, '2025')).selected,
      isTrue,
    );
    await tester.tap(find.text('10').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('16').first);
    await tester.pumpAndSettle();
    expect(find.text('Fri 10 Jan 2025'), findsOneWidget);
    await tester.tap(find.text('Done, 7 days'));
    await tester.pumpAndSettle();
    expect(got!.start, DateTime(2025, 1, 10));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a past trip asks where, when and who, and nothing to plan', (
    tester,
  ) async {
    final repo = _Repo(trips: [_tripJson('p9', 400)]);
    await _open(tester, '/', repo);
    await _tap(tester, find.text('Add a past trip'));
    expect(find.text('Add a past trip'), findsOneWidget);
    for (final gone in ['Getting there', 'Style', 'Plan it with Niya, our AI']) {
      expect(find.text(gone), findsNothing);
    }
    final page = ProviderScope.containerOf(
      tester.element(find.byType(NewTripScreen)),
    );
    page
        .read(newTripProvider.notifier)
        .set(const Answers(destination: 'Thailand'));
    await _settle(tester);
    expect(find.text('Tap the places you went to.'), findsOneWidget);
    await _tap(tester, find.text('When'));
    // No "Flexible": it was on certain days.
    expect(find.text('Flexible'), findsNothing);
    await _tap(tester, find.text('Pick your first and last day'));
    expect(find.text('When were you there?'), findsOneWidget);
    await _tap(tester, find.widgetWithText(HueChip, '${_now.year - 2}'));
    await _tap(tester, find.text('10'));
    await _tap(tester, find.text('14'));
    await _tap(tester, find.text('Done, 5 days'));
    expect(page.read(newTripProvider).isPast, isTrue);
    expect(find.text('10 Jan to 14 Jan ${_now.year - 2}'), findsOneWidget);

    await _tap(tester, find.text('Start with empty days'));
    expect(repo.created!['startDate'], startsWith('${_now.year - 2}-01-10'));
    expect(repo.created!.containsKey('getting'), isFalse);
    expect(find.byType(PlanScreen), findsOneWidget);
  });

  testWidgets('dates to come make it a trip to plan again', (tester) async {
    await _open(tester, '/trips/new?past=1', _Repo());
    ProviderScope.containerOf(tester.element(find.byType(NewTripScreen)))
        .read(newTripProvider.notifier)
        .set(
          Answers(
            destination: 'Thailand',
            dateMode: 'specific',
            start: _ago(-20),
            end: _ago(-25),
          ),
        );
    await _settle(tester);
    expect(find.text('Plan a trip'), findsOneWidget);
    expect(find.text('Getting there'), findsOneWidget);
  });

  testWidgets('a sentence about a trip they made asks for the dates', (
    tester,
  ) async {
    final repo = _Repo(
      wishes: {
        'destination': 'Thailand',
        'days': 5,
        'month': '',
        'who': 'Friends',
        'past': true,
      },
    );
    await _open(tester, '/trips/new', repo);
    expect(find.text('Plan a trip'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).first,
      'We went to Thailand with friends',
    );
    await _settle(tester);
    await _tap(tester, find.text('Fill in my answers'));
    expect(find.text('Add a past trip'), findsOneWidget);
    expect(find.textContaining('the dates you were there'), findsOneWidget);
    expect(find.text('Pick your first and last day'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('Niya writes down a past trip, without ideas for changes', (
    tester,
  ) async {
    final repo = _Repo();
    final router = await _open(tester, '/trips/new?past=1', repo);
    ProviderScope.containerOf(tester.element(find.byType(NewTripScreen)))
        .read(newTripProvider.notifier)
        .set(
          Answers(
            destination: 'Thailand',
            dateMode: 'specific',
            start: _ago(400),
            end: _ago(396),
          ),
        );
    router.go('/trips/new/ai');
    await _settle(tester);
    await _settle(tester);
    expect(repo.asked!.isPast, isTrue);
    expect(find.text('Is this how it went?'), findsOneWidget);
    expect(find.text('Slower mornings'), findsNothing);
    expect(find.text('Nothing here yet'), findsOneWidget);
    expect(find.textContaining('Take out what you did not do'), findsOneWidget);
  });

  testWidgets('past trips have their own part of the list, latest first', (
    tester,
  ) async {
    await _open(
      tester,
      '/',
      _Repo(
        trips: [
          _tripJson('a', 900, title: 'Oldest'),
          _tripJson('b', 100, title: 'Newer'),
          _tripJson('c', -30, title: 'Coming'),
        ],
      ),
    );
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Coming'), lessThan(top('PAST TRIPS')));
    expect(top('PAST TRIPS'), lessThan(top('Newer')));
    expect(top('Newer'), lessThan(top('Oldest')));
    expect(find.text('Finished'), findsNWidgets(2));
    // Only the coming one counts its bookings.
    expect(find.byType(HueProgress), findsOneWidget);
  });

  testWidgets('a past trip leads to its days and the journal', (tester) async {
    final repo = _Repo(trips: [_tripJson('p1', 400)]);
    await _open(tester, '/trips/plan/p1', repo);
    expect(find.text('Finished'), findsOneWidget);
    for (final gone in [
      'Checklist',
      'Before you go',
      'Packing list',
      'Worth booking',
    ]) {
      expect(find.text(gone), findsNothing);
    }
    expect(find.text('Nothing here yet. Tap to add what you did.'), findsWidgets);

    await _tap(tester, find.text('Add photos and a line for each day'));
    expect(find.byType(JournalScreen), findsOneWidget);
    await _tap(tester, find.text('Write a line about this day'));
    expect(find.text('Day 1'), findsOneWidget);
    expect(find.text('Did not go'), findsOneWidget);
    expect(find.textContaining('Close day'), findsNothing);
    await _tap(tester, find.text('Railay Beach'));
    await _tap(tester, find.text('Save'));
    expect(repo.closed.single.$1, 1);
    expect(repo.closed.single.$2['visited'], ['i1']);
    expect(find.byType(JournalScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a past trip keeps its flights and stays, and asks for the rest', (
    tester,
  ) async {
    final repo = _Repo(trips: [_tripJson('p1', 400)]);
    await _open(tester, '/trips/plan/p1', repo);
    expect(find.text('1 stay · 3 not written down'), findsOneWidget);
    await _tap(tester, find.text('Flights and stays'));
    // Kept, though nobody marked it as booked.
    expect(find.text('Sea View'), findsWidgets);
    expect(find.text('TO BOOK'), findsNothing);
    expect(find.text('Book'), findsNothing);
    expect(find.text('Add a flight, stay or ticket'), findsOneWidget);
    expect(find.text('How did you get to Krabi?'), findsOneWidget);

    await _tap(tester, find.text('Where did you stay in Krabi?'));
    expect(find.text('Where did you stay?'), findsOneWidget);
    expect(find.textContaining('Find one on'), findsNothing);
    await tester.tapAt(const Offset(200, 10));
    await _settle(tester);

    await _tap(tester, find.text('How did you get from Krabi to Phuket?'));
    await _tap(tester, find.text('Bus'));
    expect(repo.added.single, {
      'day': 3,
      'kind': 'Commute',
      'title': 'Bus from Krabi to Phuket',
      'source': 'search',
    });
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a past trip becomes a new one, for people who may look too', (
    tester,
  ) async {
    final repo = _Repo(trips: [
      _tripJson('p1', 400, role: 'viewer'),
      _tripJson('new', -30, title: 'Thailand again'),
    ]);
    await _open(tester, '/trips/plan/p1', repo);
    expect(find.textContaining('not written down'), findsNothing);
    expect(find.text('Let someone plan from it'), findsNothing);
    await _tap(tester, find.text('Use it for your own trip'));
    expect(find.textContaining('codes and tickets stay behind'), findsOneWidget);
    await _tap(tester, find.text('Without dates for now'));
    expect(repo.copied, [('p1', null)]);
    expect(find.text('Thailand again'), findsWidgets);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('Niya writes the days without words, and they decide', (
    tester,
  ) async {
    final repo = _Repo(trips: [_tripJson('p1', 400)]);
    await _open(tester, '/trips/plan/p1/journal', repo);
    await _tap(tester, find.text('Let Niya write it'));
    await tester.enterText(find.byType(TextField), 'We missed the ferry');
    await _tap(tester, find.text('Write my days'));
    expect(repo.memories, 'We missed the ferry');
    expect(repo.closed, isEmpty);
    expect(find.text('Save 2 days'), findsOneWidget);
    expect(find.textContaining('Days 3, 4, 5 are left out'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Railay, just us.');
    await tester.pump();
    await _tap(tester, find.text('Leave out').last);
    await _tap(tester, find.text('Save 1 day'));
    expect(repo.closed.single.$1, 1);
    expect(repo.closed.single.$2['line'], 'Railay, just us.');
    expect(find.byType(JournalScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('only a creator can sell a trip they took', (tester) async {
    await _open(tester, '/trips/plan/p1', _Repo(trips: [_tripJson('p1', 400)]));
    expect(find.text('Plan it again'), findsOneWidget);
    expect(find.text('Sell it as an itinerary'), findsNothing);
  });

  testWidgets('a creator makes a draft with their story', (tester) async {
    final repo = _Repo(trips: [
      _tripJson('p1', 400, lines: {1: 'We loved it.'}),
      _tripJson('new', -30, title: 'Draft to sell'),
    ]);
    await _open(tester, '/trips/plan/p1', repo, creator: true);
    await _tap(tester, find.text('Sell it as an itinerary'));
    expect(find.text('Add your story'), findsOneWidget);
    expect(find.textContaining('Nobody sees it until you publish'), findsOneWidget);
    await _tap(tester, find.text('Make the draft'));
    expect(repo.sold.single.$1, 'p1');
    expect(repo.sold.single.$2, isTrue);
    expect(repo.sold.single.$3, isEmpty);
    expect(find.text('Draft to sell'), findsWidgets);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('nothing on the days of a past trip asks to be booked', (
    tester,
  ) async {
    await _open(
      tester,
      '/trips/plan/p1?day=2',
      _Repo(trips: [_tripJson('p1', 400)]),
    );
    expect(find.text('Sea View'), findsWidgets);
    expect(find.text('Book'), findsNothing);
    expect(find.text('Get ideas'), findsNothing);
    expect(find.textContaining('Free day'), findsNothing);
    await _tap(tester, find.text('More').first);
    expect(find.text('Things to do'), findsOneWidget);
    expect(find.text('Niya’s ideas'), findsNothing);
  });

  testWidgets('a link to the checklist opens the days instead', (tester) async {
    await _open(
      tester,
      '/trips/plan/p1?tab=checks',
      _Repo(trips: [_tripJson('p1', 400)]),
    );
    expect(find.text('Before you go'), findsNothing);
    expect(find.text('Overview'), findsOneWidget);
  });
}
