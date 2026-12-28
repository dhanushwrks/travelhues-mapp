import 'dart:async';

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
import 'package:travelhues_mapp/features/planner/writing_page.dart';
import 'package:travelhues_mapp/shared/hue/hue_kit.dart';

const _bangkok = TripArea(name: 'Bangkok', region: 'Centre', nights: 2);
const _krabi = TripArea(name: 'Krabi', region: 'South', nights: 3);

class _Planner extends PlannerRepository {
  _Planner() : super(Dio());
  final drafts = <({String brief, String change})>[];
  Map<String, dynamic>? created;
  bool aiUp = true;

  /// Says the day's requests are used up, once per entry.
  final stops = <AiStop>[];

  /// Holds the draft back, as Niya does while writing.
  Completer<void>? writing;

  /// How people can get there, and the journey in the draft.
  List<String> modes = const ['Flight'];
  DraftLeg? there;
  DraftLeg? home;
  Answers? asked;
  Map<String, dynamic> wishes = const {};

  @override
  Future<TripWish> wish(String text) async => TripWish(wishes);

  @override
  Future<List<DestinationPreset>> destinations() async => [];
  @override
  Future<List<TripArea>> areas(String destination) async {
    modesTo[destination] = modes;
    return const [_bangkok, _krabi];
  }

  List<DraftWish> understood = const [];
  List<DraftCredit> inspiredBy = const [];
  String question = '';

  @override
  Future<Draft> draft(
    Answers answers, {
    Draft? current,
    String change = '',
  }) async {
    drafts.add((brief: answers.brief, change: change));
    asked = answers;
    await writing?.future;
    final stopped = stops.isEmpty ? null : stops.removeAt(0);
    return Draft(
      there: there,
      home: home,
      wishes: understood,
      inspiredBy: inspiredBy,
      question: change.isEmpty ? question : '',
      options: const ['Temples', 'Beaches'],
      fromAi: aiUp && stopped == null,
      stopped: stopped,
      headline: change.isEmpty ? 'Slow Thailand' : 'Slower Thailand',
      summary: 'Two calm places.',
      stops: const [
        RouteStop(place: 'Bangkok', nights: 2),
        RouteStop(place: 'Krabi', nights: 4),
      ],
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
  Future<PlanView> create({
    required Answers answers,
    required String mode,
    String? templateId,
    List<RouteStop>? route,
    List<Map<String, dynamic>>? items,
    Map<String, dynamic> journey = const {},
    bool forCreator = false,
  }) async {
    created = {
      'answers': answers.toJson(),
      'mode': mode,
      'route': route,
      'items': items,
      'journey': journey,
      'forCreator': forCreator,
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

/// Not signed in until [arrive].
class _Guest extends _SignedIn {
  @override
  Future<Session?> build() async => null;
  Future<void> arrive() async => state = AsyncData(await super.build());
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
  _SignedIn Function() session = _SignedIn.new,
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
      GoRoute(path: '/trips/new/ai', builder: (_, _) => const AiPlanScreen()),
      GoRoute(
        path: '/creator/build/ai',
        builder: (_, _) => const AiPlanScreen(forCreator: true),
      ),
      GoRoute(
        path: '/login',
        builder: (context, s) => Consumer(
          builder: (_, ref, _) => TextButton(
            onPressed: () {
              (ref.read(sessionProvider.notifier) as _Guest).arrive();
              context.go(s.uri.queryParameters['next']!);
            },
            child: const Text('LOG IN'),
          ),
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
        sessionProvider.overrideWith(session),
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

  testWidgets('one page: areas in order, flexible, people, empty days', (
    tester,
  ) async {
    final planner = _Planner();
    await _pump(tester, const NewTripScreen(destination: 'Thailand'), planner);
    // Two taps before the next frame both count, in order.
    await tester.tap(find.text('Krabi'));
    await tester.tap(find.text('Bangkok'));
    await _settle(tester);
    // The tags only say what is chosen. The order is in the route below.
    HueChip tag(String name) =>
        tester.widget(find.widgetWithText(HueChip, name));
    expect(tag('Krabi').selected, isTrue);
    expect(tag('Bangkok').selected, isTrue);
    expect(find.textContaining(RegExp(r'^\d+(, \d+)*  ')), findsNothing);
    expect(find.textContaining('You visit them in this order'), findsOneWidget);

    // Done moves on to the next open answer, and nothing is assumed there.
    await _tap(tester, find.text('Done'));
    expect(find.text('How many days?'), findsNothing);
    await _tap(tester, find.text('Flexible'));
    expect(find.text('7 days'), findsOneWidget);
    await _tap(tester, find.text('10 days'));
    await _tap(tester, find.text(monthsFrom(DateTime.now())[2]));
    // Both can still be changed before going on.
    await _tap(tester, find.byTooltip('More days'));
    await _tap(
      tester,
      find.text('Go for 11 days in ${monthsFrom(DateTime.now())[2]}'),
    );
    expect(find.text('How many days?'), findsNothing);

    await _tap(tester, find.text('Who'));
    expect(find.text('Adults'), findsNothing);
    await _tap(tester, find.text('Family'));
    await _tap(tester, find.byTooltip('More infants'));
    expect(find.text('Family, 2 adults, 1 infant'), findsOneWidget);
    await _tap(tester, find.text('Style'));
    expect(find.text('Splurge'), findsNothing);
    await _tap(tester, find.text('Luxury'));

    await _tap(tester, find.text('Start with empty days'));
    expect(planner.created!['mode'], 'self');
    expect(planner.created!['items'], anyOf(isNull, isEmpty));
    expect((planner.created!['route'] as List).first.place, 'Krabi');
    expect((planner.created!['answers'] as Map)['budget'], 'Luxury');
    expect(find.text('PLAN p9'), findsOneWidget);
    expect(
      ProviderScope.containerOf(tester.element(find.text('PLAN p9')))
          .read(newTripProvider)
          .destination,
      isEmpty,
    );
  });

  testWidgets('a creator answers the same questions, for a trip to publish', (
    tester,
  ) async {
    final planner = _Planner();
    await _pump(
      tester,
      const NewTripScreen(destination: 'Thailand', forCreator: true),
      planner,
    );
    expect(find.text('Build a trip'), findsOneWidget);
    await _tap(tester, find.text('Krabi'));
    await _tap(tester, find.text('Done'));
    // A length, not dates, and no way there from their own home.
    expect(find.text('How many days?'), findsOneWidget);
    expect(find.text('Flexible'), findsNothing);
    await _tap(tester, find.text('10 days'));
    await _tap(tester, find.text('Done'));
    expect(find.text('Getting there'), findsNothing);
    await _tap(tester, find.text('Who it is for'));
    await _tap(tester, find.text('Family'));
    expect(find.text('Adults'), findsNothing);
    await _tap(tester, find.text('Start with empty days'));
    expect(planner.created!['forCreator'], true);
    expect(planner.created!['journey'], isEmpty);
    expect(
      planner.created!['answers'],
      allOf(containsPair('days', 10), containsPair('dateMode', 'flexible')),
    );
    expect(find.text('PLAN p9'), findsOneWidget);
  });

  testWidgets('Niya writes the first version of a creator trip', (
    tester,
  ) async {
    final planner = _Planner();
    await _pump(
      tester,
      const NewTripScreen(forCreator: true),
      planner,
      answers: _flexible,
    );
    await _tap(tester, find.textContaining('Niya').last);
    await tester.pump(const Duration(seconds: 2));
    await _settle(tester);
    await _tap(tester, find.text('Use this plan'));
    expect(planner.created!['forCreator'], true);
    expect(planner.created!['mode'], 'ai');
    expect(planner.created!['items'], isNotEmpty);
    expect(find.text('PLAN p9'), findsOneWidget);
  });

  testWidgets('a season card brings place, dates and comfort', (tester) async {
    await _pump(
      tester,
      NewTripScreen(
        destination: 'Thailand',
        budget: 'Budget',
        from: DateTime(2027, 4, 11),
        until: DateTime(2027, 4, 17),
      ),
      _Planner(),
    );
    final answers = ProviderScope.containerOf(
      tester.element(find.byType(NewTripScreen)),
    ).read(newTripProvider);
    expect(answers.destination, 'Thailand');
    expect(answers.budget, 'Budget');
    expect(answers.dateMode, 'specific');
    expect(answers.tripDays, 7);
  });

  testWidgets('one sentence fills in the answers', (tester) async {
    final planner = _Planner()
      ..wishes = {
        'destination': 'Thailand',
        'areas': ['krabi'],
        'days': 5,
        'month': monthsFrom(DateTime.now())[1],
        'who': 'Friends',
        'adults': 4,
        'budget': 'Budget',
        'interests': ['Food'],
      };
    await _pump(tester, const NewTripScreen(), planner);
    await tester.enterText(
      find.byType(TextField).first,
      'five days in krabi with three friends, cheap',
    );
    await _settle(tester);
    await _tap(tester, find.text('Fill in my answers'));
    expect(find.text('Thailand: Krabi'), findsOneWidget);
    expect(find.text('Friends, 4 travellers'), findsOneWidget);
    expect(find.textContaining('Budget'), findsOneWidget);

    // And straight on to a draft that knows the same sentence.
    await _tap(tester, find.text('Plan it with Niya, our AI'));
    expect(planner.drafts.single.brief, contains('three friends'));
    expect(find.text('Slow Thailand'), findsOneWidget);
  });

  testWidgets('a sentence alone is enough to plan', (tester) async {
    final planner = _Planner()
      ..wishes = {
        'destination': 'Thailand',
        'days': 5,
        'month': monthsFrom(DateTime.now())[1],
      };
    await _pump(tester, const NewTripScreen(), planner);
    await tester.enterText(find.byType(TextField).first, 'five days thailand');
    await _settle(tester);
    await _tap(tester, find.text('Plan it with Niya, our AI'));
    expect(find.text('Slow Thailand'), findsOneWidget);
  });

  testWidgets('a missing answer opens instead of an error page', (
    tester,
  ) async {
    final planner = _Planner();
    await _pump(
      tester,
      const NewTripScreen(),
      planner,
      answers: const Answers(destination: 'Thailand', areas: [_krabi]),
    );
    await _tap(tester, find.text('Plan it with Niya, our AI'));
    expect(planner.drafts, isEmpty);
    expect(find.text('Pick when you are going'), findsOneWidget);
    expect(find.text('Specific dates'), findsOneWidget);
  });

  testWidgets('a new trip starts empty after leaving, not after sign-in', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('HOME')),
        ),
        GoRoute(path: '/trips/new', builder: (_, _) => const NewTripScreen()),
        GoRoute(
          path: '/login',
          builder: (_, _) => const Scaffold(body: Text('LOGIN')),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_SignedIn.new),
          plannerRepositoryProvider.overrideWithValue(_Planner()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await _settle(tester);
    Future<void> openIt() async {
      router.push('/trips/new');
      await _settle(tester);
    }

    await openIt();
    expect(find.text('Pick a country'), findsOneWidget);
    ProviderScope.containerOf(tester.element(find.byType(NewTripScreen)))
        .read(newTripProvider.notifier)
        .set(_flexible.copyWith(brief: 'slow please'));
    await _settle(tester);
    expect(find.text('Pick a country'), findsNothing);

    // Sign-in opens on top and then goes to the same page anew.
    router.push('/login');
    await _settle(tester);
    router.go('/trips/new');
    await _settle(tester);
    expect(find.text('Pick a country'), findsNothing);
    expect(find.text('slow please'), findsOneWidget);

    // The arrow, with nothing to go back to.
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded).first);
    await _settle(tester);
    expect(find.text('HOME'), findsOneWidget);
    await openIt();
    expect(find.text('Pick a country'), findsOneWidget);
    expect(find.text('slow please'), findsNothing);

    // The phone's own back.
    ProviderScope.containerOf(tester.element(find.byType(NewTripScreen)))
        .read(newTripProvider.notifier)
        .set(_flexible);
    await _settle(tester);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.text('HOME'), findsOneWidget);
    await openIt();
    expect(find.text('Pick a country'), findsOneWidget);
  });

  testWidgets('plan with AI: draft at once, change, save', (tester) async {
    final planner = _Planner();
    await _pump(
      tester,
      const AiPlanScreen(),
      planner,
      answers: _flexible.copyWith(brief: 'Slow days'),
    );
    expect(planner.drafts.single.brief, 'Slow days');
    expect(find.text('Slow Thailand'), findsOneWidget);

    await _tap(tester, find.text('More food stops'));
    await _tap(tester, find.text('Change my plan'));
    expect(planner.drafts.last.change, 'More food stops');
    expect(find.text('Slower Thailand'), findsOneWidget);

    await _tap(tester, find.byTooltip('Remove Wat Pho'));
    await _tap(tester, find.text('Save this trip'));
    expect(planner.created!['mode'], 'ai');
    expect(planner.created!['route'], [
      const RouteStop(place: 'Bangkok', nights: 2),
      const RouteStop(place: 'Krabi', nights: 4),
    ]);
    expect((planner.created!['items'] as List).map((i) => i['title']), [
      'Chinatown dinner',
    ]);
    expect(find.text('PLAN p9'), findsOneWidget);
  });

  testWidgets('a page of its own covers the screen while Niya writes', (
    tester,
  ) async {
    final planner = _Planner()..writing = Completer();
    await _pump(tester, const AiPlanScreen(), planner, answers: _flexible);
    expect(find.text('Planning Thailand'), findsOneWidget);
    expect(tester.getSize(find.byType(WritingPage)), const Size(360, 780));
    planner.writing!.complete();
    await _settle(tester);
    expect(find.byType(WritingPage), findsNothing);
    expect(find.text('Slow Thailand'), findsOneWidget);

    // The same while a change is made; one that fails leaves the draft.
    planner.writing = Completer();
    await _tap(tester, find.text('More food stops'));
    await _tap(tester, find.text('Change my plan'));
    expect(find.text('Changing your plan'), findsOneWidget);
    expect(find.text('More food stops'), findsOneWidget);
    expect(find.text('Slow Thailand'), findsNothing);
    planner.writing!.completeError(StateError('Niya is busy'));
    await _settle(tester);
    expect(find.byType(WritingPage), findsNothing);
    expect(find.text('Slow Thailand'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('creators Niya learned from are thanked', (tester) async {
    final credits = Draft.fromJson({
      'inspiredBy': [
        {
          'title': 'Bangkok food in three nights',
          'creator': {'username': 'nila', 'displayName': 'Nila Sen'},
        },
        {'title': 'No creator', 'creator': null},
      ],
    }).inspiredBy;
    expect(credits.single.username, 'nila');
    await _pump(
      tester,
      const AiPlanScreen(),
      _Planner()
        ..inspiredBy = credits
        ..understood = const [
          DraftWish(wish: 'vegetarian', met: 'yes', note: ''),
        ],
      answers: _flexible,
    );
    expect(find.text('Inspired by'), findsOneWidget);
    expect(find.textContaining('Nila Sen'), findsOneWidget);
    expect(find.text('Vegetarian'), findsOneWidget);
  });

  test('a draft says what was understood, and drops a way with its place', () {
    final draft = Draft.fromJson({
      'source': 'ai',
      'wishes': [
        {'wish': 'Vegetarian food', 'met': 'yes', 'note': 'Market stalls'},
      ],
      'question': {
        'ask': 'Temples or beaches first?',
        'options': ['Temples', 'Beaches'],
      },
      'days': [
        {
          'n': 1,
          'items': [
            {'title': 'Museum'},
            {'title': 'Market', 'way': 'Walk, 1 km, about 13 min'},
          ],
        },
      ],
    });
    expect(draft.wishes.single.met, 'yes');
    expect(draft.options, ['Temples', 'Beaches']);
    final day = draft.days.single;
    expect(day.items.last.way, isNotEmpty);
    expect(day.without(day.items.first).items.single.way, isEmpty);
    expect(Draft.fromJson({'question': null}).question, isEmpty);
  });

  testWidgets('a question from Niya is answered with one tap', (tester) async {
    final planner = _Planner()
      ..understood = const [
        DraftWish(wish: 'Slow days', met: 'yes', note: 'Two places a day'),
        DraftWish(wish: 'See Phi Phi', met: 'no', note: 'Too far for a day'),
      ]
      ..question = 'Temples or beaches first?';
    await _pump(tester, const AiPlanScreen(), planner, answers: _flexible);
    expect(find.text('What you asked for'), findsOneWidget);
    expect(find.text('Too far for a day'), findsOneWidget);
    await _tap(tester, find.text('Beaches'));
    expect(planner.drafts.last.change, 'Temples or beaches first? Beaches');
  });

  testWidgets('getting there: asked once after the dates, five ways in India', (
    tester,
  ) async {
    final planner = _Planner()
      ..modes = const ['Flight', 'Train', 'Bus', 'Drive', 'Taxi'];
    await _pump(
      tester,
      const NewTripScreen(),
      planner,
      answers: _flexible.copyWith(destination: 'Kerala'),
    );
    await _tap(tester, find.text('Getting there'));
    await _tap(tester, find.text('Bengaluru'));
    await _tap(tester, find.text('Train'));
    await _tap(tester, find.text('Evening'));
    await _tap(tester, find.text('Done'));
    expect(find.text('From Bengaluru by train in the evening'), findsOneWidget);
    await _tap(tester, find.text('Start with empty days'));
    expect((planner.created!['answers'] as Map)['getting'], {
      'from': 'Bengaluru',
      'mode': 'Train',
      'arrive': 'Evening',
      'leave': '',
    });
  });

  testWidgets('getting there: no road or rails abroad', (tester) async {
    await _pump(tester, const NewTripScreen(), _Planner(), answers: _flexible);
    await _tap(tester, find.text('Getting there'));
    expect(find.text('Where do you start?'), findsOneWidget);
    expect(find.text('How do you want to go?'), findsNothing);
  });

  testWidgets('a draft starts with the arrival and ends with the departure', (
    tester,
  ) async {
    const ways = [
      TravelWay(mode: 'Flight', about: 'About 1 h', title: 'Fly'),
      TravelWay(mode: 'Train', about: 'About 11 h', title: 'By train'),
      TravelWay(mode: 'Taxi', about: 'About 10 h', title: 'By taxi'),
    ];
    final planner = _Planner()
      ..there = const DraftLeg(mode: 'Flight', ways: ways)
      ..home = const DraftLeg(mode: 'Flight', ways: ways);
    await _pump(tester, const AiPlanScreen(), planner, answers: _flexible);
    await _reach(tester, find.text('ARRIVAL'));
    expect(
      tester.getTopLeft(find.text('ARRIVAL')).dy,
      lessThan(tester.getTopLeft(find.text('Wat Pho')).dy),
    );

    // Another way there brings them home the same way.
    await _tap(tester, find.text('Change'));
    expect(find.text('How do you get there?'), findsOneWidget);
    await _tap(tester, find.text('Train'));
    expect(find.text('By train'), findsWidgets);

    // The pick stays when an item goes or the days are written again.
    await _tap(tester, find.byTooltip('Remove Wat Pho'));
    await _tap(tester, find.text('More food stops'));
    await _tap(tester, find.text('Change my plan'));
    await _tap(tester, find.text('Save this trip'));
    final journey = planner.created!['journey'] as Map;
    expect((journey['there'] as Map)['mode'], 'Train');
    expect((journey['home'] as Map)['mode'], 'Train');
    expect((journey['there'] as Map)['ways'], hasLength(3));
  });

  testWidgets('plan with AI says so when the agent is down', (tester) async {
    await _pump(
      tester,
      const AiPlanScreen(),
      _Planner()..aiUp = false,
      answers: _flexible,
    );
    expect(find.textContaining('does not use what you wrote'), findsOneWidget);
    expect(find.text('Change my plan'), findsNothing);
  });

  testWidgets('used-up requests: a member reads why, and is not asked twice', (
    tester,
  ) async {
    final planner = _Planner()
      ..stops.add(const AiStop("You have used today's 40 AI requests."));
    await _pump(tester, const AiPlanScreen(), planner, answers: _flexible);
    expect(find.textContaining("today's 40 AI requests"), findsOneWidget);
    expect(find.textContaining('not available'), findsNothing);
    expect(planner.drafts, hasLength(1));
    await _tap(tester, find.text('Ask Niya again'));
    expect(find.text('Change my plan'), findsOneWidget);
  });

  for (final open in ['/', '/trips/new/ai']) {
    testWidgets('used-up requests: a guest signs in and Niya writes ($open)', (
      tester,
    ) async {
      final planner = _Planner()
        ..stops.add(
          const AiStop(
            "Today's 15 free AI requests are used up. Sign in for more.",
            signIn: true,
          ),
        );
      await _pump(
        tester,
        open == '/'
            ? const AiPlanScreen()
            : Builder(
                builder: (context) => TextButton(
                  onPressed: () => context.go(open),
                  child: const Text('PLAN'),
                ),
              ),
        planner,
        answers: _flexible,
        session: _Guest.new,
      );
      if (open != '/') await _tap(tester, find.text('PLAN'));
      expect(find.textContaining('requests are used up'), findsOneWidget);
      expect(find.text('Ask Niya again'), findsNothing);
      await _tap(tester, find.text('Sign in and ask Niya'));
      expect(planner.drafts, hasLength(1));
      await _tap(tester, find.text('LOG IN'));
      expect(planner.drafts, hasLength(2));
      expect(find.text('Change my plan'), findsOneWidget);
    });
  }

  testWidgets('used-up requests: signing in to save keeps the plan', (
    tester,
  ) async {
    final planner = _Planner()
      ..stops.add(const AiStop('Used up.', signIn: true));
    await _pump(
      tester,
      const AiPlanScreen(),
      planner,
      answers: _flexible,
      session: _Guest.new,
    );
    await _tap(tester, find.text('Save this trip'));
    await _tap(tester, find.text('LOG IN'));
    expect(planner.drafts, hasLength(1));
    expect(find.textContaining('You are signed in now'), findsOneWidget);
    await _tap(tester, find.text('Ask Niya again'));
    expect(find.text('Change my plan'), findsOneWidget);
  });
}
