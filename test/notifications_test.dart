import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/notifications/notifications.dart';
import 'package:travelhues_mapp/features/notifications/notifications_screen.dart';

Map<String, dynamic> _row(
  String id, {
  String kind = 'trip_change',
  String topic = 'trip:p1',
  String title = 'Meera changed Japan trip',
  String body = 'Added Meiji Jingu to Day 2',
  String go = '/trips/plan/p1',
  String by = '',
  bool read = false,
  Duration ago = const Duration(minutes: 5),
}) => {
  'id': id,
  'kind': kind,
  'topic': topic,
  'title': title,
  'body': body,
  'go': go,
  'by': by.isEmpty ? null : {'name': by, 'avatarUrl': ''},
  'read': read,
  'at': DateTime.now().toUtc().subtract(ago).toIso8601String(),
};

class _Fake extends NotificationsRepository {
  _Fake(this.rows, {this.fails = false}) : super(Dio());
  List<Map<String, dynamic>> rows;
  bool fails;
  final said = <Map<String, Object>>[];

  AppInbox get _now => AppInbox.fromJson({'items': rows});

  @override
  Future<AppInbox> inbox() async => fails ? throw Exception('off') : _now;

  @override
  Future<AppInbox> read(Map<String, Object> what) async {
    said.add(what);
    rows = [
      for (final r in rows)
        if (what['all'] == true ||
            r['id'] == what['id'] ||
            r['topic'] == what['topic'])
          {...r, 'read': true}
        else
          r,
    ];
    return _now;
  }
}

class _Session extends SessionController {
  _Session(this.session);
  final Session? session;
  @override
  Future<Session?> build() async => session;
}

Session _person([SessionRole role = SessionRole.traveler]) => Session(
  token: 'test',
  role: role,
  displayName: 'Dev Rao',
  username: 'dev',
);

Future<void> _open(
  WidgetTester tester,
  _Fake repo, {
  Session? session,
  bool signedIn = true,
  String at = '/notifications',
  double width = 390,
  double text = 1,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: Padding(padding: EdgeInsets.all(20), child: NoticeBell()),
          ),
        ),
      ),
      GoRoute(
        path: '/notifications',
        builder: (_, _) => const NotificationsScreen(),
      ),
      GoRoute(path: '/trips', builder: (_, _) => const Text('My trips')),
      GoRoute(
        path: '/trips/plan/:id',
        builder: (_, s) => Seen(
          topic: 'trip:${s.pathParameters['id']}',
          child: Material(child: Text('Trip ${s.pathParameters['id']}')),
        ),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        notificationsRepositoryProvider.overrideWithValue(repo),
        sessionProvider.overrideWith(
          () => _Session(signedIn ? session ?? _person() : null),
        ),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the bell says how many are new and opens the inbox', (
    tester,
  ) async {
    final repo = _Fake([_row('a', by: 'Meera Iyer'), _row('b', read: true)]);
    await _open(tester, repo, at: '/');
    expect(find.text('1'), findsOneWidget);
    expect(find.byIcon(Icons.notifications_rounded), findsOneWidget);
    await tester.tap(find.byType(NoticeBell));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Meera changed Japan trip'), findsNWidgets(2));
  });

  testWidgets('a line opens its page and is read', (tester) async {
    final repo = _Fake([
      _row('a', by: 'Meera Iyer'),
      _row(
        'b',
        topic: 'trip:p2',
        title: 'Zoya joined Goa',
        go: '/trips/plan/p2',
      ),
    ]);
    await _open(tester, repo);
    await tester.tap(find.text('Meera changed Japan trip'));
    await tester.pumpAndSettle();
    expect(find.text('Trip p1'), findsOneWidget);
    // Read by the tap; the page has nothing left to read.
    expect(repo.said, [
      {'id': 'a'},
    ]);
    expect(repo.rows.last['read'], false);
  });

  testWidgets('opening a trip another way reads what is about it', (
    tester,
  ) async {
    final repo = _Fake([_row('a'), _row('b', topic: 'order:o1')]);
    await _open(tester, repo, at: '/trips/plan/p1');
    expect(repo.said, [
      {'topic': 'trip:p1'},
    ]);
  });

  testWidgets('everything can be marked read at once', (tester) async {
    final repo = _Fake([_row('a'), _row('b', kind: 'later_kind')]);
    await _open(tester, repo);
    await tester.tap(find.text('Mark all read'));
    await tester.pumpAndSettle();
    expect(repo.said, [
      {'all': true},
    ]);
    expect(find.text('Mark all read'), findsNothing);
  });

  testWidgets('a page this app does not know is not followed', (tester) async {
    final repo = _Fake([_row('a', go: '/somewhere/new', title: 'A new thing')]);
    await _open(tester, repo);
    await tester.tap(find.text('A new thing'));
    await tester.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
    expect(repo.rows.single['read'], true);
  });

  testWidgets('says what will come when there is nothing', (tester) async {
    await _open(tester, _Fake([]));
    expect(find.text('Nothing new'), findsOneWidget);
    expect(find.textContaining('shared trip'), findsOneWidget);
    await _open(tester, _Fake([]), session: _person(SessionRole.tcc));
    await tester.pumpAndSettle();
  });

  testWidgets('can be tried again when it does not load', (tester) async {
    final repo = _Fake([_row('a')], fails: true);
    await _open(tester, repo);
    expect(find.text('Nothing new'), findsNothing);
    repo.fails = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Meera changed Japan trip'), findsOneWidget);
  });

  testWidgets('asks for nothing when signed out', (tester) async {
    final repo = _Fake([_row('a')]);
    await _open(tester, repo, at: '/trips/plan/p1', signedIn: false);
    expect(repo.said, isEmpty);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    await _open(
      tester,
      _Fake([
        _row(
          'a',
          by: 'Meera Iyer',
          body: 'Added a very long name of a temple by the river to Day 12, and 14 more changes',
        ),
        _row(
          'b',
          kind: 'trip_reminder',
          title: 'You can do this now: Thailand Digital Arrival Card (TDAC)',
          ago: const Duration(days: 9),
        ),
      ]),
      width: 320,
      text: 1.6,
    );
    expect(tester.takeException(), isNull);
  });

  test('goes under the day it came in, and says how long ago', () {
    final now = DateTime(2027, 3, 6, 9);
    AppNotice at(DateTime t) => AppNotice(id: '$t', at: t);
    final days = noticeDays([
      at(DateTime(2027, 3, 6, 1)),
      at(DateTime(2027, 3, 5, 23)),
      at(DateTime(2027, 3, 1)),
      at(DateTime(2027, 2, 20)),
    ], now);
    expect(days.map((d) => d.label), [
      'Today',
      'Yesterday',
      'This week',
      'Earlier',
    ]);
    expect(noticeAge(DateTime(2027, 3, 6, 8, 48), now), '12 min');
    expect(noticeAge(DateTime(2027, 3, 5, 23), now), '10 h');
    expect(noticeAge(DateTime(2027, 3, 4, 9), now), '2 days');
    expect(noticeAge(DateTime(2027, 2, 20), now), '20 Feb');
  });
}
