import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/auth/auth_repository.dart';
import 'package:travelhues_mapp/features/creator_studio/service_forms.dart';
import 'package:travelhues_mapp/features/creator_studio/setup_screen.dart';
import 'package:travelhues_mapp/features/creator_studio/studio_api.dart';
import 'package:travelhues_mapp/features/creators/creator_shelves.dart';
import 'package:travelhues_mapp/features/onboarding/waitlist_screen.dart';
import 'package:travelhues_mapp/features/orders/live_events.dart';
import 'package:travelhues_mapp/features/orders/order_screen.dart';
import 'package:travelhues_mapp/features/orders/orders_repository.dart';
import 'package:travelhues_mapp/shared/content_repository.dart';
import 'package:travelhues_mapp/shared/models/person.dart';
import 'package:travelhues_mapp/shared/people_repository.dart';

Json _service(String kind, {bool on = false, bool configured = false}) => {
  'kind': kind,
  'configured': configured,
  'enabled': on,
  'priceInr': kind == 'call' ? 999 : 499,
  'youGetInr': 424.15,
  'durationMin': kind == 'call' ? 30 : null,
  'slaHours': kind == 'call' ? null : 24,
  'maxPerDay': null,
  'description': '',
  'suggestion': {'lowInr': 299, 'highInr': 699},
};

class _Studio extends StudioApi {
  _Studio() : super(Dio());
  final puts = <String, Json>{};
  Json hours = {'timezone': 'Asia/Kolkata', 'weekly': <String, dynamic>{}};
  Json settings = {};

  @override
  Future<Json> setup() async => {
    'status': 'onboarding',
    'seen': '',
    'steps': [
      for (final k in ['page', 'services', 'promo', 'trip', 'live'])
        {'key': k, 'done': false},
    ],
    'done': 0,
    'total': 5,
    'platformFeePercent': 15,
    'paymentsOpen': false,
  };
  @override
  Future<List<Json>> services() async => [
    for (final k in ['dm', 'call', 'custom_plan', 'plan_review'])
      {
        ..._service(
          k,
          on: puts[k]?['enabled'] == true,
          configured: puts[k] != null,
        ),
        if (puts[k]?['priceInr'] != null) 'priceInr': puts[k]!['priceInr'],
      },
  ];
  @override
  Future<void> putService(String kind, Json body) async => puts[kind] = body;
  @override
  Future<Json> availability() async => hours;
  @override
  Future<Json> putAvailability(Json body) async => hours = body;
  @override
  Future<void> patchSettings(Json body) async => settings = body;
  @override
  Future<List<Json>> products() async => [];
  @override
  Future<List<Json>> trips() async => [];
}

class _Orders extends OrdersRepository {
  _Orders() : super(Dio());
  final sent = <String>[];

  @override
  Future<Json> page(String username) async => {
    'sections': ['help', 'feat', 'trips', 'group', 'gear'],
    'services': [_service('dm', on: true), _service('call', on: true)],
    'nextCall': '2027-01-05T12:30:00.000Z',
    'featured': {'id': 't1'},
    'trips': [
      {
        'id': 't1',
        'title': 'Slow Lanta',
        'days': 4,
        'price': 0,
        'cover': 'krabi',
        'places': ['Koh Lanta'],
      },
    ],
    'groups': <Json>[],
    'gear': [
      {
        'id': 'p1',
        'title': 'Dry bag',
        'partner': 'Amazon',
        'openPath': '/r/products/p1',
      },
    ],
    'stats': {'completedOrders': 0, 'replyHours': null},
    'paymentsOpen': false,
  };
  @override
  Future<Json> one(String id) async => {
    'id': id,
    'kind': 'dm',
    'status': sent.isEmpty ? 'paid' : 'delivered',
    'role': 'creator',
    'buyer': {'id': 'b', 'displayName': 'Dev', 'avatarUrl': ''},
    'creator': {'id': 'c', 'displayName': 'Nila', 'avatarUrl': ''},
    'details': {'question': 'Is Koh Lanta calm in July?'},
    'amountInr': 499,
    'youGetInr': 424.15,
    'dueAt': '2027-01-05T12:30:00.000Z',
  };
  @override
  Future<List<Json>> messages(String id) async => [
    for (final m in sent) {'senderId': 'c', 'body': m},
  ];
  @override
  Future<Json> send(String id, String body, {required String messageId}) async {
    sent.add(body);
    return {'id': messageId, 'orderId': id, 'senderId': 'c', 'body': body, 'createdAt': '2026-12-28T10:00:00.000Z'};
  }

  @override
  Stream<LiveEvent> live() => const Stream.empty();
  @override
  Future<void> seen(String id) async {}
  @override
  Future<void> typing(String id) async {}
}

class _Content extends ContentRepository {
  _Content([this.people]) : super(Dio());
  final _People? people;
  @override
  Future<Person?> loadMe() async => people?.me;
}

class _NoAuth extends Fake implements AuthRepository {}

class _People extends PeopleRepository {
  _People() : super(Dio(), _NoAuth());
  var me = Person.fromJson({'role': 'tcc', 'username': 'nila'});
  @override
  Future<Person> updateMe(Map<String, dynamic> patch) async =>
      me = Person.fromJson({
        'role': 'tcc',
        'username': 'nila',
        'hobbies': me.hobbies,
        'countriesTraveled': me.countriesTraveled,
        ...patch,
      });
}

class _SignedIn extends SessionController {
  @override
  Future<Session?> build() async => const Session(
    token: 't',
    refreshToken: 'r',
    role: SessionRole.tcc,
    username: 'nila',
    displayName: 'Nila Rao',
  );
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  _Studio? studio,
  _Orders? orders,
  _People? people,
}) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => child),
      GoRoute(
        path: '/storefront',
        builder: (_, _) => const Scaffold(body: Text('HOME')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(_SignedIn.new),
        contentRepositoryProvider.overrideWithValue(_Content(people)),
        if (people != null)
          peopleRepositoryProvider.overrideWithValue(people),
        allCountriesProvider.overrideWith(
          (ref) async => const [CountryItem(code: 'NP', name: 'Nepal')],
        ),
        studioApiProvider.overrideWithValue(studio ?? _Studio()),
        ordersRepositoryProvider.overrideWithValue(orders ?? _Orders()),
      ],
      // The app loads the session at start; here nothing else would.
      child: Consumer(
        builder: (_, ref, _) {
          ref.watch(sessionProvider);
          return MaterialApp.router(routerConfig: router);
        },
      ),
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
  await tester.pump();
  await tester.tap(find.text(text).first);
  await _settle(tester);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('hours draft uses presets and refuses bad times', () {
    final d = HoursDraft({
      'timezone': 'Asia/Bangkok',
      'weekly': {},
    }, suggest: true);
    expect(d.changed, isTrue);
    expect(d.matches('Weekday evenings'), isTrue);
    d.usePreset('Weekends');
    expect(d.weekly.keys, ['sat', 'sun']);
    d.edit(() => d.weekly['sat'] = [(start: '10:00', end: '09:00')]);
    expect(d.problem, contains('Saturday'));
    d.edit(
      () => d.weekly['sat'] = [
        (start: '10:00', end: '12:00'),
        (start: '11:00', end: '13:00'),
      ],
    );
    expect(d.problem, contains('overlap'));
  });

  testWidgets('setup: skip, turn calls on, set hours, go live', (tester) async {
    final studio = _Studio();
    await _pump(tester, const CreatorSetupScreen(), studio: studio);
    expect(find.text('Show who you are'), findsOneWidget);
    expect(find.text('Step 1 of 5'), findsOneWidget);
    await _tap(tester, 'Skip for now');

    // A Priority DM is suggested, with what the creator keeps.
    expect(find.text('What can people book?'), findsOneWidget);
    expect(find.text('You get ₹424'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('price-dm')), '20');
    await _tap(tester, 'Continue');
    expect(find.textContaining('at least ₹49'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('price-dm')), '600');
    // Let the message go; it floats over the lower cards.
    await tester.pump(const Duration(seconds: 5));
    await _settle(tester);
    await tester.ensureVisible(find.text('1:1 video call'));
    await _tap(tester, '1:1 video call');
    await _tap(tester, 'Continue');
    expect(studio.puts['dm'], {
      'enabled': true,
      'priceInr': 600,
      'slaHours': 24,
    });
    expect(studio.puts['call']!['durationMin'], 30);

    expect(find.text('When do you take calls?'), findsOneWidget);
    await _tap(tester, 'Weekends');
    await _tap(tester, 'Continue');
    expect((studio.hours['weekly'] as Map).keys, ['sat', 'sun']);

    expect(find.text('Share things you use'), findsOneWidget);
    await _tap(tester, 'Skip for now');
    await _tap(tester, 'Skip for now');
    expect(find.text('Ready to open'), findsOneWidget);
    // Holds the "Skip for now" spot, so tapping on cannot publish the page.
    expect(find.text('Not yet'), findsOneWidget);
    expect(find.text('Priority DM, ₹600, within 24 hours'), findsOneWidget);
    expect(find.textContaining('Payments are not open yet'), findsOneWidget);
    await _tap(tester, 'Go live');
    expect(studio.settings, {'onboardingStep': 'done', 'status': 'live'});
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('skipping services never publishes the suggestion', (
    tester,
  ) async {
    final studio = _Studio();
    await _pump(tester, const CreatorSetupScreen(), studio: studio);
    for (var i = 0; i < 4; i++) {
      await _tap(tester, 'Skip for now');
    }
    expect(find.text('Nothing to book yet'), findsOneWidget);
    await _tap(tester, 'Finish');
    expect(studio.puts, isEmpty);
    expect(studio.settings, {'onboardingStep': 'done'});
  });

  testWidgets('setup asks where they have been and how they explore', (
    tester,
  ) async {
    final people = _People();
    await _pump(tester, const CreatorSetupScreen(), people: people);
    final bio = find.widgetWithText(TextField, 'About you');
    await tester.ensureVisible(bio);
    await tester.enterText(bio, 'Not saved yet');
    await _tap(tester, 'How you explore');
    await _tap(tester, 'Hiking');
    await _tap(tester, 'Save');
    expect(people.me.hobbies, ['Hiking']);
    expect(find.text('Hiking'), findsOneWidget);
    await _tap(tester, 'Countries you have been to');
    await _tap(tester, 'Nepal');
    await tester.tap(find.textContaining('Done'));
    await _settle(tester);
    expect(people.me.countriesTraveled, ['NP']);
    // What was typed on the page is still there.
    expect(find.text('Not saved yet'), findsOneWidget);
  });

  testWidgets('creator answers a Priority DM', (tester) async {
    final orders = _Orders();
    await _pump(tester, const OrderScreen(id: 'o1'), orders: orders);
    expect(find.text('Is Koh Lanta calm in July?'), findsOneWidget);
    expect(find.text('Priority DM · New'), findsOneWidget);
    expect(find.textContaining('Answer in'), findsOneWidget);
    // The way out is there, and not in the way.
    await tester.tap(find.bySemanticsLabel('Details and options'));
    await _settle(tester);
    expect(find.text('Decline and refund'), findsOneWidget);
    await tester.tapAt(const Offset(180, 20));
    await _settle(tester);
    await tester.enterText(find.byKey(const ValueKey('order-reply')), 'Yes');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Send'));
    await _settle(tester);
    expect(orders.sent, ['Yes']);
    expect(find.text('Yes'), findsOneWidget);
    expect(find.text('Priority DM · Answered'), findsOneWidget);
    expect(find.textContaining('Answer in'), findsNothing);
  });

  testWidgets('page shows shelves, and booking waits for payments', (
    tester,
  ) async {
    await _pump(
      tester,
      const Scaffold(
        body: SingleChildScrollView(
          child: CreatorShelves(
            username: 'nila',
            name: 'Nila Rao',
            isOwn: false,
          ),
        ),
      ),
    );
    expect(find.text('Ask Nila'), findsOneWidget);
    expect(find.text('Slow Lanta'), findsOneWidget);
    expect(find.text('Start here'), findsNothing);
    expect(find.text('Amazon · Affiliate link'), findsOneWidget);
    await _tap(tester, 'Priority DM');
    await tester.enterText(find.byKey(const ValueKey('book-text')), 'Hello?');
    await _settle(tester);
    expect(find.textContaining('Booking opens soon'), findsOneWidget);
    final pay = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Pay ₹499'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(pay.onPressed, isNull);
  });
}
