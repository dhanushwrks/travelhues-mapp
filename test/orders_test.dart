import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/creator_studio/studio_api.dart';
import 'package:travelhues_mapp/features/orders/book_sheets.dart';
import 'package:travelhues_mapp/features/orders/order_screen.dart';
import 'package:travelhues_mapp/features/orders/orders_repository.dart';
import 'package:travelhues_mapp/features/orders/orders_screen.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';

/// Requests between a traveller (Dev) and a creator (Nila): what each side
/// sees before and after the yes.
class _Orders extends OrdersRepository {
  _Orders(this.kind, this.status, {this.role = 'creator'}) : super(Dio());
  final String kind;
  final String role;
  String status;
  final done = <String>[];

  Json get order => {
    'id': 'o1',
    'kind': kind,
    'status': status,
    'role': role,
    'buyer': {'id': 'b', 'displayName': 'Dev Shah', 'avatarUrl': ''},
    'creator': {'id': 'c', 'displayName': 'Nila Rao', 'avatarUrl': ''},
    'details': {
      if (kind == 'dm') 'question': 'Is Koh Lanta calm in July?',
      if (kind == 'call') 'topic': 'Which island for kids?',
      if (kind == 'custom_plan')
        'brief': {'destination': 'Krabi', 'days': 6, 'travellers': 2},
    },
    'amountInr': 999,
    'youGetInr': 849.15,
    'dueAt': '2027-01-05T12:30:00.000Z',
    if (status == 'refunded') 'refundReason': 'not_accepted',
    if (kind == 'call')
      'call': {
        'startsAt': '2027-01-08T12:30:00.000Z',
        'endsAt': '2027-01-08T13:00:00.000Z',
        'status': status == 'paid' ? 'held' : 'booked',
        'meetingUrl': '',
      },
  };

  @override
  Future<Json> one(String id) async => order;
  @override
  Future<List<Json>> mine() async => [order];
  @override
  Future<List<Json>> messages(String id) async => [];
  @override
  Future<List<Json>> slots(String username) async => [
    {'startsAt': '2027-01-08T12:30:00.000Z'},
  ];
  @override
  Future<void> accept(String id) async {
    done.add('accept');
    status = 'in_progress';
  }
}

class _SignedIn extends SessionController {
  @override
  Future<Session?> build() async => const Session(
    token: 't',
    refreshToken: 'r',
    role: SessionRole.traveler,
    username: 'dev',
    displayName: 'Dev Shah',
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(WidgetTester tester, Widget child, _Orders orders) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(_SignedIn.new),
        ordersRepositoryProvider.overrideWithValue(orders),
      ],
      child: Consumer(
        builder: (_, ref, _) {
          ref.watch(sessionProvider);
          return MaterialApp.router(
            routerConfig: GoRouter(
              routes: [GoRoute(path: '/', builder: (_, _) => child)],
            ),
          );
        },
      ),
    ),
  );
  await _settle(tester);
}

/// Keeps the last thing the app sent.
class _Wire implements HttpClientAdapter {
  Object? sent;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async {
    sent = options.data;
    return ResponseBody.fromString(
      jsonEncode({'id': 'p1'}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('a call waits for the creator, who accepts it first', (
    tester,
  ) async {
    final orders = _Orders('call', 'paid');
    await _pump(tester, const OrderScreen(id: 'o1'), orders);
    expect(find.text('1:1 video call · To accept'), findsOneWidget);
    expect(find.text('Can you take this?'), findsOneWidget);
    expect(find.textContaining('This time is held'), findsOneWidget);
    expect(find.text('Add meeting link'), findsNothing);
    expect(find.text('Decline and refund'), findsOneWidget);
    await tester.ensureVisible(find.text('Accept'));
    await tester.tap(find.text('Accept'));
    await _settle(tester);
    expect(orders.done, ['accept']);
    expect(find.text('1:1 video call · Booked'), findsOneWidget);
    expect(find.text('Accept'), findsNothing);
    expect(find.text('Add meeting link'), findsOneWidget);
    expect(find.text('Cancel and refund'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a trip can be sent only after the yes', (tester) async {
    await _pump(
      tester,
      const OrderScreen(id: 'o1'),
      _Orders('custom_plan', 'paid'),
    );
    expect(find.text('Accept'), findsOneWidget);
    expect(find.text('Send the trip'), findsNothing);
  });

  testWidgets('a Priority DM needs no yes', (tester) async {
    await _pump(
      tester,
      const OrderScreen(id: 'o1'),
      _Orders('dm', 'in_progress'),
    );
    expect(find.text('Priority DM · New'), findsOneWidget);
    expect(find.text('Accept'), findsNothing);
    expect(find.textContaining('Answer by'), findsOneWidget);
  });

  testWidgets('the traveller sees what they wait for', (tester) async {
    await _pump(
      tester,
      const OrderScreen(id: 'o1'),
      _Orders('call', 'paid', role: 'buyer'),
    );
    expect(find.text('Waiting for Nila to accept'), findsOneWidget);
    expect(find.text('Accept'), findsNothing);
    await _pump(
      tester,
      const SizedBox.shrink(),
      _Orders('call', 'paid', role: 'buyer'),
    );
    await _pump(
      tester,
      const OrdersScreen(),
      _Orders('custom_plan', 'in_progress', role: 'buyer'),
    );
    expect(find.text('Accepted'), findsOneWidget);
  });

  testWidgets('a request nobody accepted says why it was refunded', (
    tester,
  ) async {
    await _pump(
      tester,
      const OrderScreen(id: 'o1'),
      _Orders('custom_plan', 'refunded', role: 'buyer'),
    );
    expect(find.textContaining('not accepted in time'), findsOneWidget);
  });

  testWidgets('booking a call says the creator accepts first', (tester) async {
    await _pump(
      tester,
      Scaffold(
        body: Consumer(
          builder: (context, ref, _) => TextButton(
            onPressed: () => showBookSheet(
              context,
              ref,
              username: 'nila',
              name: 'Nila Rao',
              service: const {
                'kind': 'call',
                'priceInr': 999,
                'durationMin': 30,
                'acceptHours': 24,
              },
              paymentsOpen: true,
            ),
            child: const Text('Book'),
          ),
        ),
      ),
      _Orders('call', 'paid', role: 'buyer'),
    );
    await tester.tap(find.text('Book'));
    await _settle(tester);
    expect(
      find.textContaining('Nila has to accept first, within 24 hours'),
      findsOneWidget,
    );
  });

  test('a creator trip keeps "any month"', () async {
    final wire = _Wire();
    final repo = PlannerRepository(Dio()..httpClientAdapter = wire);
    const answers = Answers(destination: 'Thailand', dateMode: 'flexible');
    Future<Object?> month(bool creator) async {
      await repo.create(answers: answers, mode: 'self', forCreator: creator);
      return ((wire.sent! as Map)['answers'] as Map)['month'];
    }

    expect(await month(true), '');
    expect(await month(false), isNotEmpty);
  });
}
