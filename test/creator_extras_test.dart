import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:travelhues_mapp/features/creator_studio/promo_group_screen.dart';
import 'package:travelhues_mapp/features/creator_studio/publish_trip_screen.dart';
import 'package:travelhues_mapp/features/creator_studio/studio_api.dart';
import 'package:travelhues_mapp/features/creator_studio/studio_trips.dart';
import 'package:travelhues_mapp/features/creator_studio/trip_notes.dart';
import 'package:travelhues_mapp/features/planner/creator_extras.dart';
import 'package:travelhues_mapp/features/planner/day_parts.dart';
import 'package:travelhues_mapp/features/planner/plan_extras.dart';
import 'package:travelhues_mapp/features/planner/plan_screen.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/template_screen.dart';
import 'package:travelhues_mapp/features/planner/trip_weather.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);
const _link = {'store': 'Klook', 'by': 'Nila', 'open': '/r/creator-links/t1?x'};
const _scam = {
  'id': 'n1',
  'kind': 'Scam alert',
  'title': 'The temple that is “closed today”',
  'text': 'A driver says it is closed.\n\nIt is not. Walk to the gate.',
  'photos': ['halong'],
};

class _Planner extends PlannerRepository {
  _Planner({this.building = false}) : super(Dio());
  final bool building;
  final sent = <Object>[];
  Map<String, dynamic> details = {};
  String title = '';

  @override
  Future<PlanView> plan(String id) async => PlanView.fromJson({
    'id': 'p1',
    'title': 'Slow Krabi',
    'destination': 'Thailand',
    'places': ['Krabi'],
    'travellers': 2,
    'nights': 1,
    'dateRange': '2 days',
    'dateMode': 'flexible',
    'buildsTripId': building ? 't1' : '',
    if (!building)
      'from': {
        'tripId': 't1',
        'by': 'Nila',
        'notes': [
          {..._scam, 'text': null, 'photos': null},
        ],
      },
    'answers': {'destination': 'Thailand', 'dateMode': 'flexible', 'days': 2},
    'stops': [
      {'id': 's1', 'place': 'Krabi', 'nights': 1, 'country': 'Thailand'},
    ],
    'days': [
      {
        'n': 1,
        'title': title,
        'label': 'Day 1',
        'place': 'Krabi',
        'items': [
          {
            'id': 'i1',
            'day': 1,
            'kind': 'Activity',
            'title': 'Kayak at Ao Thalane',
            'booking': building ? 'none' : 'to_book',
            'details': {
              'guide': {'about': 'Mangroves and cliffs.'},
              ...details,
            },
            if (!building) 'creatorLink': _link,
          },
        ],
      },
      {'n': 2, 'label': 'Day 2', 'place': 'Krabi', 'last': true, 'items': []},
    ],
  });

  @override
  Future<PlanView> patchItem(
    String id,
    String itemId,
    Map<String, dynamic> body,
  ) async {
    sent.add(body);
    details = {...details, ...body};
    return plan(id);
  }

  @override
  Future<PlanView> nameDay(String id, int day, String title) async {
    sent.add('$day $title');
    this.title = title;
    return plan(id);
  }

  @override
  Future<GooglePlace?> placeDetails(PlaceAsk ask) async => null;
  @override
  Future<PlacePhoto?> placePhoto(PlaceAsk ask) async => null;
  @override
  Future<TripWeather> weather(String id) async =>
      TripWeather.fromJson(const {});

  @override
  Future<TemplateDetail> template(String id) async => TemplateDetail.fromJson({
    'id': 't1',
    'title': 'Slow Krabi',
    'country': 'Thailand',
    'places': ['Krabi'],
    'cover': 'krabi',
    'price': 0,
    'source': 'creator',
    'creator': {'id': 'u1', 'username': 'nila', 'displayName': 'Nila'},
    'freeDays': 2,
    'unlocked': true,
    'notes': [_scam],
    'stops': [
      {
        'place': 'Krabi',
        'nights': 1,
        'stayName': 'Beach hut',
        'photos': ['bali'],
        'link': {..._link, 'store': 'Booking.com'},
      },
    ],
    'days': [
      {
        'n': 1,
        'title': 'Limestone and kayaks',
        'sub': 'Stay: Beach hut',
        'items': [
          {
            'name': 'Kayak at Ao Thalane',
            'kind': 'Activity',
            'photos': ['halong'],
            'link': _link,
          },
        ],
      },
    ],
  });
}

class _Studio extends StudioApi {
  _Studio() : super(Dio());
  final sent = <Object>[];
  List<Json> notes = [_scam];
  String status = 'live';

  @override
  Future<Json> setup() async => {'paymentsOpen': true};
  @override
  Future<String> sendPhoto(String dataUrl) async =>
      '/media/${sent.length}${'a' * 15}.png';
  @override
  Future<List<Json>> trips() async => [await trip('t1')];
  @override
  Future<List<Json>> videos() async => [
    for (final (id, trip) in [('v1', 't1'), ('v2', 't2')])
      {
        'id': id,
        'templateId': trip,
        'source': 'upload',
        'caption': 'Clip $id',
        'showing': true,
        'instagramUrl': 'https://www.instagram.com/reel/abc/',
        'trip': {'title': 'Slow Krabi', 'cover': 'krabi'},
      },
  ];
  @override
  Future<void> patchVideo(String id, Json body) async => sent.add(body);
  @override
  Future<Json> trip(String id) async => {
    'id': id,
    'title': 'Slow Krabi',
    'cover': 'krabi',
    'pictures': ['halong', 'bali'],
    'places': ['Krabi'],
    'status': status,
    'notes': notes,
    'linkClicks': 7,
    'tally': {'bookLinks': 2},
    'days': <Json>[],
    'stops': <Json>[],
  };
  @override
  Future<Json> saveNote(String tripId, Json body) async {
    sent.add(body);
    notes = [
      ...notes,
      {...body, 'id': 'n2'},
    ];
    return trip(tripId);
  }

  @override
  Future<Json> removeNote(String tripId, String noteId) async {
    notes = [
      for (final n in notes)
        if (n['id'] != noteId) n,
    ];
    return trip(tripId);
  }

  @override
  Future<Json> publishTrip(String id, Json body) async {
    sent.add(body);
    return trip(id);
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _open(
  WidgetTester tester,
  String at, {
  _Planner? planner,
  _Studio? studio,
}) async {
  tester.view.physicalSize = const Size(390, 1500);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(
        path: '/item',
        builder: (_, _) => Scaffold(
          body: Consumer(
            builder: (context, ref, _) => TextButton(
              onPressed: () => showItemSheet(context, ref, 'p1', 'i1'),
              child: const Text('open'),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/plan',
        builder: (_, _) => const PlanScreen(id: 'p1'),
      ),
      GoRoute(
        path: '/t/:id',
        builder: (_, _) => const TemplateScreen(id: 't1'),
        routes: [
          GoRoute(
            path: 'notes/:note',
            builder: (_, s) =>
                TripNoteScreen(tripId: 't1', noteId: s.pathParameters['note']!),
          ),
        ],
      ),
      GoRoute(
        path: '/creator/trips/:id',
        builder: (_, _) => const StudioTripScreen(id: 't1'),
        routes: [
          GoRoute(
            path: 'publish',
            builder: (_, _) => const PublishTripScreen(id: 't1'),
          ),
          GoRoute(
            path: 'note',
            builder: (_, s) => NoteFormScreen(
              tripId: 't1',
              noteId: s.uri.queryParameters['id'] ?? '',
            ),
          ),
        ],
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        plannerRepositoryProvider.overrideWithValue(planner ?? _Planner()),
        studioApiProvider.overrideWithValue(studio ?? _Studio()),
        promoPhotoPickerProvider.overrideWithValue(
          (_) async => [XFile.fromData(_png, name: 'a.png')],
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await _settle(tester);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('a creator puts a photo and a link on a place', (tester) async {
    final planner = _Planner(building: true);
    await _open(tester, '/item', planner: planner);
    await tester.tap(find.text('open'));
    await _settle(tester);
    expect(find.text('YOUR PHOTOS (OPTIONAL)'), findsOneWidget);
    expect(find.text('Save the link'), findsNothing);
    await tester.runAsync(() async {
      await tester.tap(find.text('Add photos'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await _settle(tester);
    expect(planner.sent, [
      {
        'photos': ['/media/0aaaaaaaaaaaaaaa.png'],
      },
    ]);
    expect(find.text('1 of 5'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('book-link')), 'klook');
    await _settle(tester);
    await tester.tap(find.text('Save the link'));
    await _settle(tester);
    expect(find.text('That is not a link'), findsOneWidget);
    expect(planner.sent, hasLength(1));
    await tester.enterText(
      find.byKey(const ValueKey('book-link')),
      'klook.com/a?aid=1',
    );
    await _settle(tester);
    await tester.tap(find.text('Save the link'));
    await _settle(tester);
    expect(planner.sent.last, {'bookUrl': 'https://klook.com/a?aid=1'});
    expect(find.text('Save the link'), findsNothing);

    await tester.tap(find.byTooltip('Remove photo 1'));
    await _settle(tester);
    expect(planner.sent.last, {'photos': <String>[]});
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a traveller sees whose photo and whose link it is', (
    tester,
  ) async {
    final planner = _Planner()
      ..details = {
        'photos': ['halong', 'bali'],
        'by': 'Nila',
      };
    await _open(tester, '/item', planner: planner);
    await tester.tap(find.text('open'));
    await _settle(tester);
    expect(find.text('Photos by Nila'), findsOneWidget);
    expect(find.text('Book on Klook'), findsOneWidget);
    expect(find.textContaining('Nila may earn'), findsOneWidget);
    expect(find.text('YOUR PHOTOS (OPTIONAL)'), findsNothing);
  });

  testWidgets('a creator names a day and takes the name off', (tester) async {
    final planner = _Planner(building: true);
    await _open(tester, '/plan', planner: planner);
    await tester.tap(find.text('Day 1').first);
    await _settle(tester);
    expect(find.text('Kayak at Ao Thalane'), findsWidgets);
    await tester.tap(find.byTooltip('Name day 1'));
    await _settle(tester);
    await tester.enterText(find.byKey(const ValueKey('day-name')), 'By kayak');
    await tester.tap(find.text('Save'));
    await _settle(tester);
    expect(planner.sent, ['1 By kayak']);
    expect(find.text('By kayak'), findsOneWidget);
    await tester.tap(find.byTooltip('Name day 1'));
    await _settle(tester);
    await tester.tap(find.text('Take the name off'));
    await _settle(tester);
    expect(planner.sent.last, '1 ');
    expect(find.text('By kayak'), findsNothing);
  });

  testWidgets('a plan shows the notes of the creator it came from', (
    tester,
  ) async {
    await _open(tester, '/plan');
    expect(find.byTooltip('Name day 1'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Notes from Nila'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Scam alert'));
    await _settle(tester);
    await tester.tap(find.text('Scam alert'));
    await _settle(tester);
    expect(find.textContaining('Walk to the gate'), findsOneWidget);
  });

  testWidgets('the trip page has photos, links, the stay and notes', (
    tester,
  ) async {
    await _open(tester, '/t/t1');
    await tester.scrollUntilVisible(
      find.text('Where Nila stayed'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Book on Booking.com'), findsOneWidget);
    await tester.ensureVisible(find.text('Limestone and kayaks'));
    await _settle(tester);
    await tester.tap(find.text('Limestone and kayaks'));
    await _settle(tester);
    expect(tester.widget<TripStop>(find.byType(TripStop)).photo!.own, 'halong');
    expect(find.text('Book on Klook'), findsOneWidget);
    expect(find.text('Photo by Nila'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Notes from Nila'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a creator writes a note, and is asked before losing it', (
    tester,
  ) async {
    final studio = _Studio();
    await _open(tester, '/creator/trips/t1/note', studio: studio);
    await tester.tap(find.text('Scam alert'));
    await _settle(tester);
    expect(find.textContaining('Leave out the names'), findsOneWidget);
    await tester.tap(find.text('Save the note'));
    await _settle(tester);
    expect(find.text('Give the note a title'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('note-title')), 'Taxis');
    await tester.enterText(
      find.byKey(const ValueKey('note-text')),
      'Agree on the price.',
    );
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.text('Leave without saving?'), findsOneWidget);
    await tester.tap(find.text('Keep writing'));
    await _settle(tester);
    await tester.tap(find.text('Save the note'));
    await _settle(tester);
    expect(studio.sent, [
      {
        'kind': 'Scam alert',
        'title': 'Taxis',
        'text': 'Agree on the price.',
        'photos': <String>[],
      },
    ]);
    // Back on the trip, with the note.
    await tester.scrollUntilVisible(
      find.text('Taxis'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a creator changes and deletes a note', (tester) async {
    final studio = _Studio();
    await _open(tester, '/creator/trips/t1/note?id=n1', studio: studio);
    expect(find.textContaining('Walk to the gate'), findsOneWidget);
    await tester.ensureVisible(find.text('Delete the note'));
    await tester.tap(find.text('Delete the note'));
    await _settle(tester);
    await tester.tap(find.text('Delete'));
    await _settle(tester);
    expect(studio.notes, isEmpty);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('publishing: a cover of their own, and this trip’s video', (
    tester,
  ) async {
    final studio = _Studio();
    await _open(tester, '/creator/trips/t1/publish', studio: studio);
    await tester.tap(find.bySemanticsLabel('Cover 2'));
    await _settle(tester);
    await tester.scrollUntilVisible(
      find.textContaining('on 2 places'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Clip v1'), findsOneWidget);
    expect(find.text('Clip v2'), findsNothing);
    await tester.tap(find.text('Publish changes').last);
    await _settle(tester);
    expect(studio.sent.single, containsPair('cover', 'bali'));
    expect(studio.sent.single as Json, isNot(contains('stays')));
    expect(find.text('2 links of your own, 7 taps from travellers'), findsOne);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('the Instagram link of a video, with its trip fixed', (
    tester,
  ) async {
    final studio = _Studio();
    await _open(tester, '/creator/trips/t1', studio: studio);
    await tester.ensureVisible(find.text('Clip v1'));
    await tester.tap(find.text('Clip v1'));
    await _settle(tester);
    expect(find.text('WHICH TRIP DOES IT OPEN?'), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('video-instagram')),
      'instagram.com/reel/new',
    );
    await tester.tap(find.text('Save'));
    await _settle(tester);
    expect(studio.sent.single, {
      'tripId': 't1',
      'caption': 'Clip v1',
      'instagram': 'instagram.com/reel/new',
    });
    await tester.pump(const Duration(seconds: 5));
  });
}
