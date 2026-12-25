import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/features/creator_studio/publish_trip_screen.dart';
import 'package:travelhues_mapp/features/creator_studio/studio_api.dart';
import 'package:travelhues_mapp/features/creator_studio/studio_trips.dart';

class _Studio extends StudioApi {
  _Studio(this.status) : super(Dio());
  String status;
  bool unpublished = false;
  Json? sent;
  final opened = <String>[];

  @override
  Future<Json> setup() async => {'paymentsOpen': false};

  @override
  Future<Json> trip(String id) async => {
    'id': id,
    'title': '4 days in Thailand',
    'country': 'Thailand',
    'cover': 'dunes',
    'places': ['Krabi', 'Bangkok'],
    'status': status,
    'unpublished': unpublished,
    'price': 0,
    'freeDays': 2,
    'who': 'Couples',
    'mood': 'Beaches',
    'stops': [
      {'place': 'Krabi', 'nights': 3, 'stayName': 'Hut', 'affiliateUrl': ''},
      {'place': 'Bangkok', 'nights': 0, 'stayName': '', 'affiliateUrl': ''},
    ],
    'days': [
      {
        'title': 'Railay',
        'place': 'Krabi',
        'stay': 'Hut',
        'items': [
          {'name': 'Railay', 'kind': 'Place'},
        ],
      },
      {'title': '', 'place': 'Krabi', 'stay': 'Hut', 'items': <Json>[]},
    ],
    'tally': <String, dynamic>{},
    'sales': <String, dynamic>{},
  };

  @override
  Future<String> tripPlan(String id) async {
    opened.add(id);
    return 'p7';
  }

  @override
  Future<Json> publishTrip(String id, Json body) async {
    sent = body;
    status = body.s('status');
    unpublished = false;
    return trip(id);
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(WidgetTester tester, _Studio studio, String at) async {
  tester.view.physicalSize = const Size(390, 1500);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(
        path: '/creator/trips/:id',
        builder: (_, s) => StudioTripScreen(id: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/creator/trips/:id/publish',
        builder: (_, s) => PublishTripScreen(id: s.pathParameters['id']!),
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
      overrides: [studioApiProvider.overrideWithValue(studio)],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await _settle(tester);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('name, price and stay link, then it is on the page', (
    tester,
  ) async {
    final studio = _Studio('draft');
    await _pump(tester, studio, '/creator/trips/t1/publish');
    expect(find.textContaining('One day has nothing on it'), findsOneWidget);
    // Only places they sleep in have a stay.
    expect(find.text('Stay in Krabi'), findsOneWidget);
    expect(find.text('Stay in Bangkok'), findsNothing);

    await tester.tap(find.text('₹499'));
    await _settle(tester);
    expect(find.textContaining('You get ₹399'), findsOneWidget);
    expect(find.textContaining('Payments are not open yet'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Slow Krabi');
    await tester.enterText(find.byType(TextField).last, 'not a link');
    await tester.tap(find.text('Publish').last);
    await _settle(tester);
    expect(studio.sent, isNull);
    expect(find.text('Check the link for Krabi'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'stay.test/x');
    await tester.tap(find.text('Publish').last);
    await _settle(tester);
    expect(studio.sent, {
      'title': 'Slow Krabi',
      'who': 'Couples',
      'mood': 'Beaches',
      'price': 499,
      'freeDays': 2,
      'status': 'live',
      'stays': [
        {'place': 'Krabi', 'url': 'https://stay.test/x'},
      ],
    });
    expect(find.byType(StudioTripScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a published trip says when its days changed', (tester) async {
    final studio = _Studio('live')..unpublished = true;
    await _pump(tester, studio, '/creator/trips/t1');
    expect(find.textContaining('not the ones travellers see'), findsOneWidget);
    await tester.tap(find.text('Change the days'));
    await _settle(tester);
    expect(studio.opened, ['t1']);
    expect(find.text('PLAN p7'), findsOneWidget);
  });
}
