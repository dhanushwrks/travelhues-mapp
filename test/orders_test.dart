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
import 'package:travelhues_mapp/features/creators/creator_shelves.dart';
import 'package:travelhues_mapp/features/orders/ask_creator_screen.dart';
import 'package:travelhues_mapp/features/orders/book_sheets.dart';
import 'package:travelhues_mapp/features/orders/order_files.dart';
import 'package:travelhues_mapp/features/orders/order_screen.dart';
import 'package:travelhues_mapp/features/orders/orders_repository.dart';
import 'package:travelhues_mapp/features/orders/orders_screen.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/trips/attachment_picker.dart';
import 'package:travelhues_mapp/shared/content_repository.dart';
import 'package:travelhues_mapp/shared/models/person.dart';

/// Requests between a traveller (Dev) and a creator (Nila): what each side
/// sees before and after the yes.
class _Orders extends OrdersRepository {
  _Orders(this.kind, this.status, {this.role = 'creator'}) : super(Dio());
  final String kind;
  final String role;
  String status;
  final done = <String>[];
  Json? ask;
  final thread = <Json>[];
  bool offline = false;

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
    'fileAsk': ?ask,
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
  Future<Json> page(String username) async => {
    'sections': ['help'],
    'services': <Json>[],
  };
  @override
  Future<Json> create(String kind, String creator, Json details) async {
    done.add('$kind to $creator: ${details['question']}');
    return order;
  }

  @override
  Future<void> payTest(String id) async => done.add('pay');
  @override
  Future<List<Json>> mine() async => [order];
  @override
  Future<List<Json>> messages(String id) async => [...thread];
  @override
  Future<void> askForFiles(String id, String note) async {
    done.add('ask: $note');
    ask = {'note': note, 'sent': 0, 'left': 5, 'open': true};
  }

  @override
  Future<void> sendFile(
    String id,
    PickedFile file, {
    void Function(double done)? onProgress,
  }) async {
    if (offline) throw DioException.connectionError(requestOptions: RequestOptions(), reason: 'off');
    onProgress?.call(.5);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    done.add('sent ${file.name}');
    thread.add({
      'senderId': 'b',
      'body': '',
      'attachments': [
        {'id': file.name, 'name': file.name, 'mimeType': file.mimeType, 'sizeBytes': file.bytes.length},
      ],
    });
    ask = {...ask!, 'sent': thread.length, 'left': 5 - thread.length};
  }

  @override
  Future<void> removeFile(String id, String fileId) async {
    done.add('removed $fileId');
    thread
      ..clear()
      ..add({'senderId': 'b', 'body': 'File removed', 'attachments': <Json>[]});
  }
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

/// Nila takes questions, Maya does not.
class _Content extends ContentRepository {
  _Content({this.paymentsOpen = true}) : super(Dio());
  final bool paymentsOpen;

  @override
  Future<CreatorsPage> loadCreators({
    String q = '',
    String? country,
    int page = 1,
    int limit = 12,
    String ask = '',
  }) async => CreatorsPage.fromJson({
    'page': 1,
    'limit': 24,
    'total': 2,
    'hasMore': false,
    'paymentsOpen': paymentsOpen,
    'items': [
      for (final c in [
        {
          'username': 'nila',
          'displayName': 'Nila Rao',
          'blurb': 'Slow islands and ferries',
          'dm': {'kind': 'dm', 'priceInr': 199, 'slaHours': 24},
        },
        {'username': 'maya', 'displayName': 'Maya Sen', 'dm': null},
      ])
        if ('${c['displayName']}'.toLowerCase().contains(q.toLowerCase())) c,
    ],
  });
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

Future<void> _pump(
  WidgetTester tester,
  Widget child,
  _Orders orders, {
  bool paymentsOpen = true,
  PickedFiles picked = (files: const [], skipped: 0),
}) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(_SignedIn.new),
        ordersRepositoryProvider.overrideWithValue(orders),
        orderFilePicker.overrideWithValue(() async => picked),
        contentRepositoryProvider.overrideWithValue(
          _Content(paymentsOpen: paymentsOpen),
        ),
      ],
      child: Consumer(
        builder: (_, ref, _) {
          ref.watch(sessionProvider);
          return MaterialApp.router(
            routerConfig: GoRouter(
              routes: [
                GoRoute(path: '/', builder: (_, _) => child),
                GoRoute(
                  path: '/orders/ask',
                  builder: (_, _) => const AskCreatorScreen(),
                ),
                GoRoute(
                  path: '/orders/:id',
                  builder: (_, state) =>
                      OrderScreen(id: state.pathParameters['id']!),
                ),
              ],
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
  late RequestOptions options;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async {
    sent = options.data;
    this.options = options;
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

  testWidgets('a creator asks for files and still has to answer', (
    tester,
  ) async {
    final orders = _Orders('dm', 'in_progress');
    await _pump(tester, const OrderScreen(id: 'o1'), orders);
    await tester.ensureVisible(find.text('Ask for files'));
    await tester.tap(find.text('Ask for files'));
    await _settle(tester);
    expect(find.textContaining('This is not your answer yet'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Your hotel booking');
    await tester.tap(find.text('Ask'));
    await _settle(tester);
    expect(orders.done, ['ask: Your hotel booking']);
    expect(find.text('You asked for files'), findsOneWidget);
    expect(find.text('Priority DM · Waiting for files'), findsOneWidget);
    expect(find.textContaining('Answer by'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('nobody is asked for files in a call, or before the creator asks', (
    tester,
  ) async {
    await _pump(tester, const OrderScreen(id: 'o1'), _Orders('call', 'in_progress'));
    expect(find.text('Ask for files'), findsNothing);
    await _pump(tester, const SizedBox.shrink(), _Orders('dm', 'in_progress'));
    await _pump(tester, const OrderScreen(id: 'o1'), _Orders('dm', 'in_progress', role: 'buyer'));
    expect(find.text('Choose files'), findsNothing);
  });

  testWidgets('the traveller sends what was asked for, and can take it back', (
    tester,
  ) async {
    PickedFile file(String name) => (name: name, mimeType: 'application/pdf', bytes: Uint8List(2400000));
    final orders = _Orders('dm', 'in_progress', role: 'buyer')
      ..ask = {'note': 'Your hotel booking', 'sent': 0, 'left': 5, 'open': true};
    await _pump(
      tester,
      const OrderScreen(id: 'o1'),
      orders,
      picked: (files: [file('hotel.pdf'), file('map.pdf')], skipped: 1),
    );
    expect(find.text('Nila asked for files'), findsOneWidget);
    expect(find.text('Your hotel booking'), findsOneWidget);
    await tester.tap(find.text('Choose files'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Sending hotel.pdf'), findsOneWidget);
    await _settle(tester);
    expect(orders.done, ['sent hotel.pdf', 'sent map.pdf']);
    expect(find.text('You sent 2 files'), findsOneWidget);
    expect(find.textContaining('1 file left out'), findsOneWidget);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
    await _settle(tester);
    expect(find.text('2.3 MB'), findsNWidgets(2));
    await tester.ensureVisible(find.byTooltip('Remove map.pdf'));
    await tester.tap(find.byTooltip('Remove map.pdf'));
    await _settle(tester);
    await tester.tap(find.text('Remove'));
    await _settle(tester);
    expect(orders.done.last, 'removed map.pdf');
    expect(find.text('File removed'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a file that does not go through can be sent again', (tester) async {
    final orders = _Orders('dm', 'in_progress', role: 'buyer')
      ..offline = true
      ..ask = {'note': '', 'sent': 0, 'left': 5, 'open': true};
    await _pump(
      tester,
      const OrderScreen(id: 'o1'),
      orders,
      picked: (files: [(name: 'a.pdf', mimeType: 'application/pdf', bytes: Uint8List(9))], skipped: 0),
    );
    await tester.tap(find.text('Choose files'));
    await _settle(tester);
    expect(find.textContaining('No connection'), findsOneWidget);
    expect(find.text('Choose files'), findsOneWidget);
  });

  test('a file goes as it is, with its name beside it', () async {
    final wire = _Wire();
    await OrdersRepository(Dio()..httpClientAdapter = wire).sendFile(
      'o1',
      (name: 'Höt el.pdf', mimeType: 'application/pdf', bytes: Uint8List(9)),
    );
    expect(wire.options.path, '/orders/o1/files');
    expect(wire.options.contentType, 'application/pdf');
    expect(wire.options.headers['X-File-Name'], 'H%C3%B6t%20el.pdf');
    expect((wire.sent! as Uint8List).length, 9);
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

  testWidgets('from Calls and DMs to a sent Priority DM', (tester) async {
    final orders = _Orders('dm', 'in_progress', role: 'buyer');
    await _pump(tester, const OrdersScreen(), orders);
    await tester.tap(find.text('Ask a creator'));
    await _settle(tester);
    expect(find.text('Nila Rao'), findsOneWidget);
    expect(find.text('₹199'), findsOneWidget);
    expect(find.text('Answer within 24 hours'), findsOneWidget);
    // Not in the way until somebody looks for them.
    expect(find.text('Maya Sen'), findsNothing);
    // ask-list
    await tester.tap(find.text('Priority DM'));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const ValueKey('book-text')),
      'Is Koh Lanta calm in July?',
    );
    await _settle(tester);
    // ask-sheet
    await tester.ensureVisible(find.text('Pay ₹199'));
    await tester.tap(find.text('Pay ₹199'));
    await _settle(tester);
    expect(orders.done, ['dm to nila: Is Koh Lanta calm in July?', 'pay']);
    expect(find.text('Nila has your message'), findsOneWidget);
  });

  testWidgets('a search says who takes no questions', (tester) async {
    await _pump(tester, const AskCreatorScreen(), _Orders('dm', 'paid'));
    final search = find.byKey(const ValueKey('ask-search'));
    await tester.enterText(search, 'maya');
    await _settle(tester);
    expect(find.text('Takes no questions right now'), findsOneWidget);
    expect(find.text('Priority DM'), findsNothing);
    // ask-closed
    await tester.tap(find.text('See who takes questions'));
    await _settle(tester);
    expect(find.text('Priority DM'), findsOneWidget);
    await tester.enterText(search, 'zed');
    await _settle(tester);
    expect(find.text('No creator called "zed".'), findsOneWidget);
  });

  testWidgets('closed payments are said before writing', (tester) async {
    await _pump(
      tester,
      const AskCreatorScreen(),
      _Orders('dm', 'paid'),
      paymentsOpen: false,
    );
    expect(find.textContaining('Sending opens soon'), findsOneWidget);
    await tester.tap(find.text('Priority DM'));
    await _settle(tester);
    expect(find.textContaining('Booking opens soon'), findsOneWidget);
  });

  testWidgets('a creator page without services shows who does answer', (
    tester,
  ) async {
    await _pump(
      tester,
      const Scaffold(
        body: CreatorShelves(username: 'maya', name: 'Maya Sen', isOwn: false),
      ),
      _Orders('dm', 'paid'),
    );
    expect(find.text('Maya takes no questions right now'), findsOneWidget);
    // ask-page
    await tester.tap(find.text('See creators who do'));
    await _settle(tester);
    expect(find.text('Ask a creator'), findsOneWidget);
    expect(find.text('Nila Rao'), findsOneWidget);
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
