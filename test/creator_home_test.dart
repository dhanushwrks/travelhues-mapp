import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/api_client.dart';
import 'package:travelhues_mapp/core/router.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/account/account_screen.dart';
import 'package:travelhues_mapp/features/creator_studio/studio_api.dart';
import 'package:travelhues_mapp/features/creator_studio/studio_earn.dart';
import 'package:travelhues_mapp/features/orders/live_events.dart';
import 'package:travelhues_mapp/features/orders/orders_repository.dart';
import 'package:travelhues_mapp/shared/models/person.dart';

class _Creator extends SessionController {
  @override
  Future<Session?> build() async => const Session(
    token: 't',
    refreshToken: 'r',
    role: SessionRole.tcc,
    username: 'nila',
    displayName: 'Nila Rao',
  );
}

class _Offline extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) =>
      handler.reject(DioException(requestOptions: options));
}

class _Studio extends StudioApi {
  _Studio(this.status) : super(Dio());
  final String status;
  Json? saved;

  @override
  Future<Json> summary() async => {
    'earnings': {'total': 1200},
    'stats': {'views': 40, 'unlocks': 2, 'trips': 7},
    'todos': [
      {'mark': 'DM', 'title': 'Dev waits', 'sub': '', 'go': 'inbox:DMs'},
      {
        'mark': 'DRAFT',
        'title': 'Kochi is a draft',
        'sub': 'Price it',
        'go': '/creator/build/k',
      },
    ],
  };
  @override
  Future<Json> setup() async => {
    'status': status,
    'steps': [
      {'key': 'page', 'done': true},
      {'key': 'promo', 'done': false},
    ],
    'done': 1,
    'total': 2,
  };
  @override
  Future<Json> money() async => {
    'pendingInr': 300,
    'availableInr': 900,
    'paidOutInr': 0,
    'last7Days': {'orders': 1, 'earnedInr': 300},
  };
  @override
  Future<Json> earnings() async => {
    'total': 1200,
    'note': 'Later.',
    'rows': [
      {'key': 'dms', 'label': 'Priority DMs', 'sub': '1 DM', 'amount': 300},
      {'key': 'groups', 'label': 'Group trips', 'sub': '', 'amount': 0},
      {'key': 'unlocks', 'label': 'Trip unlocks', 'sub': '', 'amount': 900},
    ],
  };
  @override
  Future<List<Json>> trips() async => [];
  @override
  Future<Json> layout() async => {
    'sections': ['help', 'feat', 'trips'],
    'hidden': <String>[],
    'reelLinks': <String, dynamic>{},
  };
  @override
  Future<Json> saveLayout(Json body) async => saved = body;
}

class _Orders extends OrdersRepository {
  _Orders(this.list) : super(Dio());
  final List<Json> list;
  final events = StreamController<LiveEvent>.broadcast();

  @override
  Future<List<Json>> forCreator() async => [...list];
  @override
  Stream<LiveEvent> live() => events.stream;
}

Json _order(String id, String who, String kind, String due) => {
  'id': id,
  'kind': kind,
  'role': 'creator',
  'status': 'in_progress',
  'buyer': {'id': id, 'displayName': who, 'avatarUrl': ''},
  'details': {'question': 'Is it calm?'},
  'youGetInr': 424,
  'dueAt': due,
  'paidAt': '2026-12-28T08:00:00.000Z',
};

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  late GoRouter router;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> open(
    WidgetTester tester,
    String path,
    _Orders orders, {
    _Studio? studio,
  }) async {
    FlutterSecureStorage.setMockInitialValues({'th_intro_seen': '1'});
    tester.view.physicalSize = const Size(400, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          sessionProvider.overrideWith(_Creator.new),
          dioProvider.overrideWithValue(Dio()..interceptors.add(_Offline())),
          studioApiProvider.overrideWithValue(studio ?? _Studio('live')),
          ordersRepositoryProvider.overrideWithValue(orders),
          meProvider.overrideWith(
            (ref) async => Person.fromJson({
              'role': 'tcc',
              'username': 'nila',
              'displayName': 'Nila Rao',
            }),
          ),
        ],
        child: Consumer(
          builder: (_, ref, _) {
            router = ref.watch(routerProvider);
            return MaterialApp.router(routerConfig: router);
          },
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    router.go(path);
    await settle(tester);
  }

  double top(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  testWidgets('home shows who waits, the closest deadline on top', (
    tester,
  ) async {
    await open(
      tester,
      '/storefront',
      _Orders([
        _order('o1', 'Meera Iyer', 'custom_plan', '2099-02-01T00:00:00.000Z'),
        _order('o2', 'Dev Shah', 'dm', '2099-01-01T00:00:00.000Z'),
      ]),
    );
    expect(top(tester, 'Dev Shah'), lessThan(top(tester, 'Meera Iyer')));
    // By name above, so not once more as a to-do.
    expect(find.text('Dev waits'), findsNothing);
    expect(find.text('Kochi is a draft'), findsOneWidget);
    expect(find.text('₹1,200'), findsOneWidget);
    // Live already: the rest of the setup is not in the way.
    expect(
      top(tester, 'Earned so far'),
      lessThan(top(tester, 'Finish your page')),
    );
    await tester.tap(find.text('Earned so far'));
    await settle(tester);
    expect(find.byType(StudioEarnScreen), findsOneWidget);
    // The biggest first, and what brought nothing apart.
    expect(top(tester, 'Trip unlocks'), lessThan(top(tester, 'Priority DMs')));
    expect(
      top(tester, 'Nothing yet from'),
      lessThan(top(tester, 'Group trips')),
    );
  });

  testWidgets('setup comes first while nobody can book', (tester) async {
    await open(
      tester,
      '/storefront',
      _Orders([]),
      studio: _Studio('onboarding'),
    );
    expect(find.text('All caught up'), findsOneWidget);
    expect(
      top(tester, 'Finish your page'),
      lessThan(top(tester, 'All caught up')),
    );
  });

  testWidgets('a new DM shows up in the inbox and on its tab by itself', (
    tester,
  ) async {
    final orders = _Orders([]);
    await open(tester, '/creator/inbox?tab=Requests', orders);
    expect(find.text('No plan requests yet'), findsOneWidget);
    expect(find.text('Nobody is waiting for you'), findsOneWidget);
    orders.events.add(
      LiveEvent('order', {
        'order': _order('o9', 'Asha Menon', 'dm', '2099-01-01T00:00:00.000Z'),
      }),
    );
    await settle(tester);
    expect(find.text('1 person is waiting for you'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    // Only plans are asked for here.
    expect(find.text('Asha Menon'), findsNothing);
    await tester.tap(find.text('All'));
    await settle(tester);
    expect(find.text('Asha Menon'), findsOneWidget);
    expect(find.text('Is it calm?'), findsOneWidget);
  });

  testWidgets('the parts of the page are dragged into place', (tester) async {
    final studio = _Studio('live');
    await open(tester, '/creator/shop', _Orders([]), studio: studio);
    final drag = await tester.startGesture(
      tester.getCenter(find.byTooltip('Move All trips')),
    );
    await tester.pump(const Duration(milliseconds: 200));
    for (var i = 0; i < 8; i++) {
      await drag.moveBy(const Offset(0, -20));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await drag.up();
    await settle(tester);
    await tester.tap(find.text('Save storefront'));
    await settle(tester);
    expect(studio.saved?['sections'], ['trips', 'help', 'feat']);
  });
}
