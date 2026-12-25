import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:travelhues_mapp/core/api_client.dart';
import 'package:travelhues_mapp/core/private_box.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/today_screen.dart';
import 'package:travelhues_mapp/features/planner/trip_mode.dart';
import 'package:travelhues_mapp/features/planner/trip_offline.dart';
import 'package:travelhues_mapp/features/planner/trip_photos.dart';
import 'package:travelhues_mapp/features/planner/trip_reminders.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

Map<String, dynamic> _item(
  String id,
  int day,
  String time,
  String kind,
  String title, {
  bool booked = false,
}) => {
  'id': id,
  'day': day,
  'time': time,
  'kind': kind,
  'title': title,
  'booking': booked ? 'booked' : 'none',
};

Map<String, dynamic> _trip() => {
  'id': 'p1',
  'title': 'Thailand',
  'destination': 'Thailand',
  'startDate': '2027-03-06',
  'endDate': '2027-03-07',
  'share': {'role': 'owner', 'people': []},
  'progress': {'startedAt': '2027-03-06T02:00:00.000Z', 'endedAt': ''},
  'stops': [],
  'checks': [],
  'days': [
    {
      'n': 1,
      'date': '2027-03-06',
      'place': 'Bangkok',
      'items': [
        _item('wat', 1, '09:00', 'Sight', 'Wat Pho'),
        _item('boat', 1, '17:00', 'Activity', 'River cruise', booked: true),
      ],
    },
    {
      'n': 2,
      'date': '2027-03-07',
      'place': 'Bangkok',
      'last': true,
      'items': [
        _item('eat', 2, '12:00', 'Food', 'Chinatown'),
        _item('fly', 2, '20:00', 'Flight', 'BKK to BLR', booked: true),
      ],
    },
  ],
};

/// The server, with a switch for the connection.
class _Server implements HttpClientAdapter {
  bool up = true;
  int refuse = 0;
  final trip = _trip();

  /// What `/me/plans` says. Null: the one trip.
  List<Object>? list;
  final got = <(String, Map<String, dynamic>)>[];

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
    ResponseBody json(Object? v, [int status = 200]) => ResponseBody.fromString(
      jsonEncode(v),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
    if (o.method != 'GET') {
      if (refuse > 0) {
        refuse--;
        return json({'message': 'This day has changed'}, 409);
      }
      got.add((
        '${o.method} ${o.path}',
        Map<String, dynamic>.from(o.data as Map? ?? const {}),
      ));
    }
    if (o.path == '/me/plans') return json(list ?? [trip]);
    if (o.path.contains('photos') || o.path.contains('journal')) {
      return json({'photos': []});
    }
    if (o.path == '/plans/gone') return json({'message': 'Not found'}, 404);
    return json(trip);
  }
}

class _SignedIn extends SessionController {
  @override
  Future<Session?> build() async => const Session(
    token: 't',
    role: SessionRole.traveler,
    username: 'dev',
    displayName: 'Dev',
  );
  void out() => state = const AsyncData(null);
}

class _Phone extends ReminderPhone {
  List<Reminder> now = const [];
  bool allows = true;
  @override
  bool get available => true;
  @override
  Future<bool> allow() async => allows;
  @override
  Future<void> set(List<Reminder> reminders) async => now = reminders;
}

typedef _App = ({ProviderContainer c, PlanController plan});

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  List<Object> overrides(_Server server, PrivateBox box, _Phone phone) => [
    dioProvider.overrideWithValue(
      Dio(BaseOptions(baseUrl: 'http://x'))..httpClientAdapter = server,
    ),
    privateBoxProvider.overrideWithValue(box),
    sessionProvider.overrideWith(_SignedIn.new),
    reminderPhoneProvider.overrideWithValue(phone),
    clockProvider.overrideWithValue(() => DateTime(2027, 3, 6, 10)),
  ];

  /// The app as it opens, with what [box] has from last time.
  Future<_App> open(_Server server, PrivateBox box, [_Phone? phone]) async {
    final c = ProviderContainer(
      overrides: overrides(server, box, phone ?? _Phone()).cast(),
    );
    addTearDown(c.dispose);
    await c.read(sessionProvider.future);
    c.listen(planProvider('p1'), (_, _) {});
    await c.read(planProvider('p1').future);
    return (c: c, plan: c.read(planProvider('p1').notifier));
  }

  PlanItem item(_App a, String id) => a.c
      .read(planProvider('p1'))
      .requireValue
      .days
      .expand((d) => d.items)
      .firstWhere((i) => i.id == id);

  group('the private box', () {
    late Directory dir;
    final key = Uint8List.fromList(List.filled(32, 7));
    setUp(() => dir = Directory.systemTemp.createTempSync('box'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('keeps things sealed, and only opens them with its key', () async {
      final box = SealedBox(dir, key);
      await box.writeJson('/plans/p1', {'code': 'AB12SECRET'});
      expect(await box.readJson('/plans/p1'), {'code': 'AB12SECRET'});
      final file = dir.listSync().single as File;
      expect(latin1.decode(file.readAsBytesSync()), isNot(contains('SECRET')));
      final other = SealedBox(dir, Uint8List(32));
      expect(await other.readJson('/plans/p1'), null);
      await box.clear();
      expect(dir.listSync(), isEmpty);
    });

    test('drops old copies, never what still has to be sent', () async {
      final box = SealedBox(dir, key);
      await box.writeJson('/plans/p1', {});
      await box.writeJson('outbox', []);
      await box.prune(DateTime.now().add(const Duration(days: 90)));
      expect(await box.readJson('/plans/p1'), null);
      expect(await box.readJson('outbox'), []);
    });

    test('never drops a trip that was saved for offline', () async {
      final box = SealedBox(dir, key);
      for (final id in ['p1', 'p2']) {
        await box.writeJson('/plans/$id', {});
        await box.writeJson('/plans/$id/packing', {});
      }
      await box.writeJson(savedTripsFile, {
        'p1': {'at': '2027-01-01T00:00:00.000Z'},
      });
      await box.prune(DateTime.now().add(const Duration(days: 90)));
      expect(await box.readJson('/plans/p1'), {});
      expect(await box.readJson('/plans/p1/packing'), {});
      expect(await box.readJson('/plans/p2'), null);
      expect(await box.readJson('/plans/p2/packing'), null);
    });
  });

  test('a trip opens from the copy without a connection', () async {
    final server = _Server();
    final box = MemoryBox();
    final before = await open(server, box);
    await before.c.read(myPlansProvider.future);
    server.up = false;
    final a = await open(server, box);
    expect(item(a, 'wat').title, 'Wat Pho');
    expect(a.c.read(offlineProvider), true);
    expect((await a.c.read(myPlansProvider.future)).single.title, 'Thailand');
  });

  test('a trip that is gone is not shown from the copy', () async {
    final box = MemoryBox();
    await box.writeJson('/plans/gone', _trip());
    final repo = PlannerRepository(
      Dio(BaseOptions(baseUrl: 'http://x'))..httpClientAdapter = _Server(),
      copies: box,
    );
    await expectLater(repo.plan('gone'), throwsA(isA<DioException>()));
    expect(await box.readJson('/plans/gone'), null);
  });

  /// The app as it opens on Home, which asks for the list.
  Future<ProviderContainer> home(_Server server, PrivateBox box) async {
    final c = ProviderContainer(
      overrides: overrides(server, box, _Phone()).cast(),
    );
    addTearDown(c.dispose);
    await c.read(sessionProvider.future);
    c.listen(myPlansProvider, (_, _) {});
    await c.read(myPlansProvider.future);
    return c;
  }

  List<String> titles(ProviderContainer c) => [
    for (final p in c.read(myPlansProvider).requireValue) p.title,
  ];

  test('a trip just made is in the list without a connection', () async {
    final server = _Server()..list = [];
    final box = MemoryBox();
    final before = await home(server, box);
    expect(titles(before), isEmpty);
    final repo = before.read(plannerRepositoryProvider);
    await repo.create(answers: const Answers(), mode: 'ai');
    // The list was not asked for again before the connection went.
    server.up = false;
    final c = await home(server, box);
    expect(titles(c), ['Thailand']);
    final row = c.read(myPlansProvider).requireValue.single;
    expect(row.startDate, '2027-03-06');
    expect(row.startedAt, isNotEmpty);
    expect(row.raw.containsKey('days'), false, reason: 'only what a list has');
  });

  test('the list without a connection follows changes and deleting', () async {
    final other = {..._trip(), 'id': 'p0', 'title': 'Goa'};
    final server = _Server();
    server.list = [other, server.trip];
    final box = MemoryBox();
    final before = await home(server, box);
    final repo = before.read(plannerRepositoryProvider);
    server.trip['title'] = 'Thailand, longer';
    await repo.plan('p1');
    server.up = false;
    expect(titles(await home(server, box)), ['Goa', 'Thailand, longer']);
    server.up = true;
    await repo.deletePlan('p1');
    server.up = false;
    expect(titles(await home(server, box)), ['Goa']);
  });

  test('an open list comes again by itself with the connection', () async {
    final server = _Server()..list = [];
    final box = MemoryBox();
    await home(server, box);
    server.up = false;
    final c = await home(server, box);
    expect(c.read(offlineProvider), true);
    expect(titles(c), isEmpty);
    server
      ..up = true
      ..list = null;
    await c.read(offlineProvider.notifier).send();
    await pumpEventQueue();
    expect(c.read(offlineProvider), false);
    expect(titles(c), ['Thailand']);
  });

  test('ticks and a closed day wait, also when the app closes', () async {
    final server = _Server();
    final box = MemoryBox();
    var a = await open(server, box);
    server.up = false;
    await a.plan.setVisit('wat', 'visited');
    expect(item(a, 'wat').visit, 'visited');
    await a.plan.closeDay(1, {
      'line': 'Hot',
      'visited': ['wat'],
      'skipped': [],
      'moved': [
        {'id': 'boat', 'day': 2},
      ],
    });
    expect(server.got, isEmpty);

    a = await open(server, box);
    final days = a.c.read(planProvider('p1')).requireValue.days;
    expect(days.first.line, 'Hot');
    expect(days.first.closed, true);
    // By time, between lunch and the flight.
    expect(days.last.items.map((i) => i.id), ['eat', 'boat', 'fly']);

    server.up = true;
    await a.c.read(offlineProvider.notifier).send();
    expect(server.got.map((g) => g.$1), [
      'PUT /plans/p1/items/wat/visit',
      'PUT /plans/p1/days/1/close',
    ]);
    expect(server.got.last.$2['line'], 'Hot');
    expect(a.c.read(tripOutboxProvider), isEmpty);
    expect(a.c.read(offlineProvider), false);
    expect(await box.readJson('outbox'), isEmpty);
  });

  test(
    'a day somebody changed meanwhile still keeps what they wrote',
    () async {
      final server = _Server();
      final a = await open(server, MemoryBox());
      server.up = false;
      await a.plan.closeDay(1, {
        'line': 'Hot',
        'visited': ['wat'],
        'skipped': [],
        'moved': [],
      });
      server
        ..up = true
        ..refuse = 1;
      await a.c.read(offlineProvider.notifier).send();
      expect(server.got.map((g) => g.$1), [
        'PUT /plans/p1/items/wat/visit',
        'PUT /plans/p1/days/1/close',
      ]);
      expect(server.got.last.$2, {'line': 'Hot'});
      expect(a.c.read(refusedProvider), 0);
    },
  );

  test('what the server will not take is told, and the rest goes on', () async {
    final server = _Server();
    final a = await open(server, MemoryBox());
    server.up = false;
    await a.plan.setVisit('wat', 'visited');
    await a.plan.setVisit('boat', 'skipped');
    server
      ..up = true
      ..refuse = 1;
    await a.c.read(offlineProvider.notifier).send();
    expect(server.got.single.$1, 'PUT /plans/p1/items/boat/visit');
    expect(a.c.read(refusedProvider), 1);
    expect(a.c.read(tripOutboxProvider), isEmpty);
  });

  test('online, a refusal is an error at once', () async {
    final server = _Server()..refuse = 1;
    final a = await open(server, MemoryBox());
    await expectLater(
      a.plan.setVisit('wat', 'visited'),
      throwsA(isA<DioException>()),
    );
    expect(a.c.read(tripOutboxProvider), isEmpty);
    expect(item(a, 'wat').visit, '');
  });

  test('photos wait, survive a restart, and keep their id', () async {
    final server = _Server()..up = false;
    final box = MemoryBox();
    await box.writeJson('/plans/p1', _trip());
    var a = await open(server, box);
    await a.c.read(photoQueueProvider.notifier).add('p1', 1, [
      XFile.fromData(_png, name: 'a'),
    ]);
    await pumpEventQueue();
    final id = a.c.read(photoQueueProvider).waiting.single.id;
    expect(a.c.read(photoQueueProvider).running, false);
    expect(await a.c.read(waitingPhotoProvider(id).future), _png);

    a = await open(server, box);
    await a.c.read(photoQueueProvider.notifier).ready;
    server.up = true;
    await a.c.read(offlineProvider.notifier).send();
    expect(server.got.single.$2['id'], id);
    expect(a.c.read(photoQueueProvider).waiting, isEmpty);
    expect(box.files.keys, isNot(contains('photo-$id')));
  });

  group('reminders', () {
    // 6 March, 07:00 in Bangkok.
    final dawn = DateTime.utc(2027, 3, 6);

    test('come in the morning, before bookings and at the end of a day', () {
      final all = remindersFor(PlanView.fromJson(_trip()), dawn);
      expect(all.map((r) => '${r.at.toIso8601String()} ${r.title}'), [
        '2027-03-06T00:30:00.000Z Day 1, Bangkok',
        '2027-03-06T08:00:00.000Z River cruise, 17:00',
        '2027-03-06T13:30:00.000Z How was day 1?',
        '2027-03-07T00:30:00.000Z Day 2, Bangkok',
        '2027-03-07T08:00:00.000Z BKK to BLR, 20:00',
        '2027-03-07T15:00:00.000Z How was your trip?',
      ]);
      expect(all.first.body, 'First up: Wat Pho, 09:00. 1 more after that.');
    });

    test('are only for a trip that is on, and what is left of it', () {
      final json = _trip();
      final late = DateTime.utc(2027, 3, 7, 10);
      expect(remindersFor(PlanView.fromJson(json), late), hasLength(1));
      TripChangeLater.close('p1', 1, {'line': ''}, dawn).applyTo(json);
      expect(
        remindersFor(PlanView.fromJson(json), dawn).map((r) => r.title),
        everyElement(isNot(contains('day 1'))),
      );
      TripChangeLater.start('p1', false, dawn).applyTo(json);
      expect(remindersFor(PlanView.fromJson(json), dawn), isEmpty);
    });

    test('are set when they say so, follow ticks, and stop', () async {
      final phone = _Phone();
      final a = await open(_Server(), MemoryBox(), phone);
      await pumpEventQueue();
      expect(phone.now, isEmpty);
      final reminders = a.c.read(remindersProvider.notifier);
      phone.allows = false;
      expect(await reminders.turn(true), false);
      expect(phone.now, isEmpty);
      phone.allows = true;
      await reminders.turn(true);
      final before = phone.now.length;
      expect(phone.now.map((r) => r.title), contains('River cruise, 17:00'));

      (a.c.read(dioProvider).httpClientAdapter as _Server).up = false;
      await a.plan.setVisit('boat', 'skipped');
      await pumpEventQueue();
      expect(phone.now.length, before - 1);
      await reminders.turn(false);
      expect(phone.now, isEmpty);
    });
  });

  testWidgets('Today works without a connection and says so', (t) async {
    t.view.physicalSize = const Size(400, 2200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final server = _Server()..up = false;
    final box = MemoryBox();
    await box.writeJson('/plans/p1', _trip());
    final phone = _Phone();
    await t.pumpWidget(
      ProviderScope(
        overrides: overrides(server, box, phone).cast(),
        child: const TripSync(
          child: MaterialApp(home: TodayScreen(planId: 'p1')),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('No connection'), findsOneWidget);
    await t.tap(find.text('Remind me'));
    await t.pumpAndSettle();
    expect(phone.now, isNotEmpty);
    expect(find.text('Remind me'), findsNothing);
    await t.tap(find.byTooltip('Mark done: River cruise'));
    await t.pumpAndSettle();
    expect(find.textContaining('sent when you are back'), findsOneWidget);
    expect(find.textContaining('17:00, Visited'), findsOneWidget);

    // It finds out by itself.
    server.up = true;
    await t.pump(const Duration(seconds: 21));
    await t.pumpAndSettle();
    expect(server.got, hasLength(1));
    expect(find.textContaining('No connection'), findsNothing);

    // Signing out leaves nothing on the phone.
    final c = ProviderScope.containerOf(t.element(find.byType(TodayScreen)));
    (c.read(sessionProvider.notifier) as _SignedIn).out();
    await t.pumpAndSettle();
    expect(box.files, isEmpty);
    expect(phone.now, isEmpty);
  });
}
