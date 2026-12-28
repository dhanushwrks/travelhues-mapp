import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/planner/found_booking_screen.dart';
import 'package:travelhues_mapp/features/planner/found_bookings.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';

Map<String, dynamic> _plan(String id, String title) => {
  'id': id,
  'title': title,
  'destination': 'Japan',
  'startDate': '2027-04-01',
  'endDate': '2027-04-05',
  'answers': {'who': 'Couple', 'dateMode': 'specific'},
  'days': [
    for (var n = 1; n <= 5; n++)
      {
        'n': n,
        'label': 'Apr $n',
        'date': '2027-04-0$n',
        'place': 'Tokyo',
        'items': <Object>[],
      },
  ],
};

Map<String, dynamic> _hotel({
  int day = 1,
  bool duplicate = false,
  Map<String, dynamic>? existing,
}) => {
  'kind': 'Stay',
  'title': 'Hotel Gracery',
  'reference': 'ABC123',
  'date': '2027-04-01',
  'dateLabel': 'Thu 1 Apr',
  'nights': 3,
  'day': day,
  'duplicate': duplicate,
  'existing': existing,
};

final _flight = {
  'kind': 'Flight',
  'title': 'DEL to NRT',
  'reference': 'PNR777',
  'date': '2027-04-02',
  'dateLabel': 'Fri 2 Apr',
  'time': '09:10',
  'day': 2,
};

const _japan = {'id': 'p1', 'title': 'Japan trip', 'fits': true};
const _spring = {'id': 'p2', 'title': 'Spring in Tokyo', 'fits': true};

Map<String, dynamic> _mail({
  String planId = 'p1',
  List<Object> trips = const [_japan],
  List<Object>? bookings,
  String status = 'ready',
  String change = '',
  Map<String, dynamic>? newTrip,
}) => {
  'id': 'm1',
  'receivedAt': '2026-12-22T10:00:00Z',
  'status': status,
  'change': change,
  'planId': planId.isEmpty ? null : planId,
  'planOptions': trips,
  'newTrip': newTrip,
  'startDate': '',
  'startLabel': '',
  'bookings': bookings ?? [_hotel(), _flight],
  'fileName': 'ticket.pdf',
};

class _Fake extends PlannerRepository {
  _Fake(this.mail, {this.proven = true}) : super(Dio());
  Map<String, dynamic>? mail;
  final bool proven;
  final said = <String>[];
  List<Map<String, dynamic>> sent = const [];

  @override
  Future<FoundInbox> foundInbox() async => FoundInbox.fromJson({
    'address': 'reservations@travelhues.test',
    'sendFrom': 'asha@example.test',
    'proven': proven,
    'code': 'TH-ABCD2345',
    'alsoFrom': <String>[],
    'reading': 0,
    'items': [?mail],
  });

  @override
  Future<FoundMail> foundMail(String id, {String planId = ''}) async {
    said.add('look $planId');
    return FoundMail.fromJson({
      ...mail!,
      if (planId.isNotEmpty) 'planId': planId,
      if (planId == 'p2') 'bookings': [_hotel(day: 0), _flight],
    });
  }

  @override
  Future<({PlanView plan, String undo})> confirmFound(
    String id,
    String planId,
    List<Map<String, dynamic>> bookings, {
    String startDate = '',
  }) async {
    said.add('confirm $planId');
    sent = bookings;
    return (plan: await plan(planId), undo: 'u1');
  }

  @override
  Future<void> dismissFound(String id) async => said.add('dismiss');
  @override
  Future<void> reopenFound(String id) async => said.add('reopen');
  @override
  Future<PlanView> undo(String id, String token) async {
    said.add('undo $id $token');
    return plan(id);
  }

  @override
  Future<PlanView> removeItem(String id, String itemId) async {
    said.add('remove $id $itemId');
    return plan(id);
  }

  @override
  Future<PlanView> plan(String id) async =>
      PlanView.fromJson(_plan(id, id == 'p1' ? 'Japan trip' : 'Spring'));
  @override
  Future<List<PlanSummary>> myPlans() async => const [];
}

class _SignedIn extends SessionController {
  @override
  Future<Session?> build() async => const Session(
    token: 't',
    refreshToken: 'r',
    role: SessionRole.traveler,
    displayName: 'Asha',
    username: 'asha',
  );
}

Future<void> _open(WidgetTester tester, _Fake repo, {String at = '/'}) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(
          body: SafeArea(
            child: Column(children: [FoundBookingsCard(), ForwardCard()]),
          ),
        ),
      ),
      GoRoute(
        path: '/found/:id',
        builder: (_, s) => FoundBookingScreen(
          id: s.pathParameters['id']!,
          planId: s.uri.queryParameters['plan'] ?? '',
        ),
      ),
      GoRoute(
        path: '/trips/new',
        builder: (_, s) => Scaffold(body: Text('new ${s.uri.query}')),
      ),
      GoRoute(
        path: '/trips/plan/:id',
        builder: (_, s) =>
            Scaffold(body: Text('trip ${s.pathParameters['id']}')),
      ),
      GoRoute(
        path: '/trips',
        builder: (_, _) => const Scaffold(body: Text('trips')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(_SignedIn.new),
        plannerRepositoryProvider.overrideWithValue(repo),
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

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).first);
  await tester.tap(find.text(text).first);
  await _settle(tester);
}

void main() {
  testWidgets('from the card to the trip, and back with Undo', (tester) async {
    final repo = _Fake(_mail());
    await _open(tester, repo);
    expect(find.text('We found 2 bookings'), findsOneWidget);
    expect(find.text('For your Japan trip. Check and add.'), findsOneWidget);
    await _tap(tester, 'We found 2 bookings');
    expect(find.text('Check your bookings'), findsOneWidget);
    expect(find.text('Hotel Gracery'), findsOneWidget);
    expect(find.text('Code PNR777'), findsOneWidget);
    expect(find.text('ticket.pdf, saved with the booking'), findsOneWidget);
    // Nothing is added until they say so.
    expect(repo.said, ['look ']);
    await tester.tap(find.byType(Checkbox).last);
    await tester.pump();
    await _tap(tester, 'Add to trip');
    expect(repo.said.last, 'confirm p1');
    expect(repo.sent.single, containsPair('title', 'Hotel Gracery'));
    expect(repo.sent.single, containsPair('day', 1));
    expect(repo.sent.single['date'], isEmpty);
    expect(find.text('trip p1'), findsOneWidget);
    await _tap(tester, 'Undo');
    expect(repo.said.sublist(2), ['undo p1 u1', 'reopen']);
  });

  testWidgets('several trips fit: they pick, and what they typed stays', (
    tester,
  ) async {
    final repo = _Fake(_mail(planId: '', trips: const [_japan, _spring]));
    await _open(tester, repo, at: '/found/m1');
    expect(find.text('Which trip is it for?'), findsOneWidget);
    expect(find.text('Pick a trip first'), findsOneWidget);
    await tester.tap(find.byTooltip('Change Hotel Gracery'));
    await _settle(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Hotel Gracery'),
      'Gracery Shinjuku',
    );
    await _tap(tester, 'Spring in Tokyo');
    expect(repo.said.last, 'look p2');
    expect(find.text('Gracery Shinjuku'), findsWidgets);
    // Its date is not on that trip.
    await _tap(tester, 'Add to trip');
    expect(find.text('Pick the day for Gracery Shinjuku.'), findsOneWidget);
    expect(repo.said.where((s) => s.startsWith('confirm')), isEmpty);
  });

  testWidgets('no trip fits: a new one starts from the booking', (
    tester,
  ) async {
    final repo = _Fake(
      _mail(
        planId: '',
        trips: const [],
        newTrip: {
          'destination': 'Japan',
          'startDate': '2027-04-01',
          'endDate': '2027-04-04',
        },
      ),
    );
    await _open(tester, repo, at: '/found/m1');
    expect(find.text('You have no trip for this yet'), findsOneWidget);
    await _tap(tester, 'Start a Japan trip');
    expect(
      find.text('new to=Japan&from=2027-04-01&until=2027-04-04&found=m1'),
      findsOneWidget,
    );
  });

  testWidgets('an old ticket adds a trip that is over', (tester) async {
    final repo = _Fake(
      _mail(
        planId: '',
        trips: const [],
        bookings: [
          {..._hotel(day: 0), 'date': '2024-06-01', 'dateLabel': 'Sat 1 Jun'},
        ],
        newTrip: {
          'destination': 'Vietnam',
          'startDate': '2024-06-01',
          'endDate': '2024-06-04',
        },
      ),
    );
    await _open(tester, repo, at: '/found/m1');
    expect(find.textContaining('Sat 1 Jun 2024'), findsOneWidget);
    await _tap(tester, 'Add your past Vietnam trip');
    expect(
      find.text(
        'new to=Vietnam&from=2024-06-01&until=2024-06-04&past=1&found=m1',
      ),
      findsOneWidget,
    );
  });

  test('the email waits for its new trip only', () {
    final app = ProviderContainer();
    addTearDown(app.dispose);
    final waiting = app.read(foundWaitingProvider.notifier);
    expect((waiting..made('p1')).take('p1'), '');
    waiting
      ..wait('m1')
      ..made('p9');
    expect(waiting.take('p1'), '');
    expect(waiting.take('p9'), 'm1');
    expect(waiting.take('p9'), '');
  });

  testWidgets('on the trip already: nothing to add twice', (tester) async {
    final repo = _Fake(
      _mail(
        bookings: [
          _hotel(
            duplicate: true,
            existing: {
              'planId': 'p1',
              'itemId': 'i1',
              'title': 'Hotel Gracery',
              'day': 1,
            },
          ),
        ],
      ),
    );
    await _open(tester, repo, at: '/found/m1');
    expect(find.textContaining('on your trip already'), findsOneWidget);
    expect(find.text('Add to trip'), findsNothing);
    await _tap(tester, 'Got it');
    expect(repo.said.last, 'dismiss');
  });

  testWidgets('a changed booking takes the place of the old one', (
    tester,
  ) async {
    final repo = _Fake(
      _mail(
        change: 'changed',
        bookings: [
          _hotel(
            day: 3,
            existing: {
              'planId': 'p1',
              'itemId': 'i1',
              'title': 'Hotel Gracery',
              'day': 1,
            },
          ),
        ],
      ),
    );
    await _open(tester, repo, at: '/found/m1');
    expect(find.text('Your booking changed'), findsOneWidget);
    expect(find.text('Replaces Hotel Gracery on day 1'), findsOneWidget);
    await _tap(tester, 'Update my trip');
    expect(repo.sent.single, containsPair('itemId', 'i1'));
    expect(repo.sent.single, containsPair('day', 3));
    expect(find.text('Booking updated'), findsOneWidget);
  });

  testWidgets('a cancelled booking leaves the trip after a question', (
    tester,
  ) async {
    final repo = _Fake(
      _mail(
        change: 'cancelled',
        bookings: [
          _hotel(
            existing: {
              'planId': 'p1',
              'itemId': 'i1',
              'title': 'Hotel Gracery',
              'day': 1,
            },
          ),
        ],
      ),
    );
    await _open(tester, repo, at: '/found/m1');
    await _tap(tester, 'Remove from my trip');
    expect(repo.said.where((s) => s.startsWith('remove')), isEmpty);
    await _tap(tester, 'Remove');
    expect(repo.said.sublist(1), ['remove p1 i1', 'dismiss']);
  });

  testWidgets('an email without a booking can be added by hand', (
    tester,
  ) async {
    final repo = _Fake(
      _mail(planId: '', status: 'unreadable', bookings: const []),
    );
    await _open(tester, repo);
    expect(find.text('We could not read an email you sent'), findsOneWidget);
    await _tap(tester, 'We could not read an email you sent');
    await _tap(tester, 'Japan trip');
    expect(find.text('trip p1'), findsOneWidget);
  });

  testWidgets('forwarding: the address, and the code the first time', (
    tester,
  ) async {
    String copied = '';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    final repo = _Fake(null, proven: false);
    await _open(tester, repo);
    // Nothing found: no card, only the address.
    expect(find.textContaining('We found'), findsNothing);
    await tester.tap(find.byTooltip('Copy the address'));
    await tester.pump();
    expect(copied, 'reservations@travelhues.test');
    await _tap(tester, 'Forward your bookings');
    expect(find.text('Send it from asha@example.test to:'), findsOneWidget);
    expect(find.text('TH-ABCD2345'), findsOneWidget);
    expect(find.text('Email us the code'), findsOneWidget);
    expect(
      codeMail(await repo.foundInbox()),
      'mailto:reservations@travelhues.test?subject=My%20code%20TH-ABCD2345&body=My%20Travelhues%20code%20is%20TH-ABCD2345',
    );
  });
}
