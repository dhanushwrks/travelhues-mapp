import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:travelhues_mapp/features/planner/journal_screen.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/recap_screen.dart';
import 'package:travelhues_mapp/features/planner/trip_mode.dart';
import 'package:travelhues_mapp/features/planner/trip_photos.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

Map<String, dynamic> _day(int n, String line, List<(String, String)> items) => {
  'n': n,
  'date': '2027-03-0${n + 5}',
  'label': 'Day label $n',
  'place': 'Bangkok',
  'line': line,
  'closedAt': line.isEmpty ? '' : '2027-03-06T15:00:00.000Z',
  'items': [
    for (final (title, visit) in items)
      {'id': title, 'day': n, 'kind': 'Sight', 'title': title, 'visit': visit},
  ],
};

PlanView _plan({int days = 3}) => PlanView.fromJson({
  'id': 'p1',
  'title': 'Thailand',
  'startDate': '2027-03-06',
  'nights': days - 1,
  'dateRange': '6 to 8 Mar',
  'share': {'role': 'owner', 'people': []},
  'progress': {'startedAt': '2027-03-06T02:00:00.000Z', 'endedAt': ''},
  'stops': [],
  'checks': [],
  'days': [
    _day(1, 'Hot and happy', [('Wat Pho', 'visited'), ('Zoo', 'skipped')]),
    _day(2, '', [('Chinatown', 'visited')]),
    for (var n = 3; n <= days; n++) _day(n, '', []),
  ],
});

TripPhoto _photo(
  String id,
  int day, {
  bool shared = true,
  String caption = '',
}) => TripPhoto(
  id: id,
  day: day,
  url: '/x/$id',
  shared: shared,
  caption: caption,
);

class _Repo extends PlannerRepository {
  _Repo(this.now) : super(Dio());
  Journal now;
  final added = <(int, String)>[];
  final changed = <(String, Map<String, dynamic>)>[];
  final shares = <Map<String, dynamic>>[];
  int failures = 0;

  Journal _with({List<TripPhoto>? photos, String? code}) => now = Journal(
    photos: photos ?? now.photos,
    canShare: now.canShare,
    code: code ?? now.code,
    shared: (code ?? now.code).isNotEmpty,
  );

  @override
  Future<PlanView> plan(String id) async => _plan();
  @override
  Future<Journal> journal(String id) async => now;
  @override
  Future<Journal> addPhoto(
    String id,
    int day,
    String dataUrl,
    String photoId,
  ) async {
    if (failures > 0) {
      failures--;
      throw Exception('offline');
    }
    added.add((day, dataUrl));
    return _with(photos: [...now.photos, _photo('new${added.length}', day)]);
  }

  @override
  Future<Journal> patchPhoto(
    String id,
    String photoId,
    Map<String, dynamic> body,
  ) async {
    changed.add((photoId, body));
    return now;
  }

  @override
  Future<Journal> removePhoto(String id, String photoId) async => _with(
    photos: [
      for (final p in now.photos)
        if (p.id != photoId) p,
    ],
  );

  @override
  Future<Journal> shareJournal(String id, Map<String, dynamic> body) async {
    shares.add(body);
    return _with(code: body['on'] == true ? 'abc' : '');
  }
}

Future<void> _open(
  WidgetTester tester,
  _Repo repo, {
  String at = '/trips/plan/p1/journal',
  List<Uint8List> picks = const [],
  double scale = 1,
  Size size = const Size(400, 1700),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final router = GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(
        path: '/trips/plan/:id/journal',
        builder: (_, _) => const JournalScreen(planId: 'p1'),
      ),
      GoRoute(
        path: '/trips/plan/:id/recap',
        builder: (_, _) => const RecapScreen(planId: 'p1'),
      ),
      GoRoute(
        path: '/trips/plan/:id/close/:day',
        builder: (_, s) => Text('close ${s.pathParameters['day']}'),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        plannerRepositoryProvider.overrideWithValue(repo),
        clockProvider.overrideWithValue(() => DateTime(2027, 3, 7, 18)),
        photoImageProvider.overrideWithValue((_) => MemoryImage(_png)),
        photoPickerProvider.overrideWithValue(
          ({camera = false}) async => [
            for (final p in picks) XFile.fromData(p, name: 'a'),
          ],
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  test('a picture is known by its bytes, not its name', () {
    expect(photoDataUrl(_png), startsWith('data:image/png;base64,'));
    expect(
      photoDataUrl(Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0])),
      startsWith('data:image/jpeg;base64,'),
    );
    expect(photoDataUrl(Uint8List.fromList(utf8.encode('RIFFxxxxWEBP'))), null);
  });

  group('the recap', () {
    test('has a cover, the days with something, and what they saw', () {
      final cards = recapOf(
        _plan(),
        Journal(photos: [_photo('a', 2), _photo('b', 3, shared: false)]),
      );
      // Day 3 only has a photo that is kept out.
      expect(cards.map((c) => c.id), ['cover', 'day 1', 'day 2', 'seen']);
      expect(cards.first.photos.map((p) => p.id), ['a']);
      expect(cards[1].text, 'Hot and happy');
      expect(cards.last.places, ['Wat Pho', 'Chinatown']);
    });

    test('does not start a day with the cover, when it has another', () {
      final cards = recapOf(
        _plan(),
        Journal(photos: [_photo('a', 1), _photo('b', 1)]),
      );
      expect(cards[1].photos.map((p) => p.id), ['b', 'a']);
    });

    test('of a long trip keeps the days with photos, in order', () {
      final cards = recapOf(
        _plan(days: 12),
        Journal(photos: [for (var n = 3; n <= 12; n++) _photo('$n', n)]),
      );
      expect(cards.where((c) => c.id.startsWith('day')).map((c) => c.id), [
        for (var n = 3; n <= 10; n++) 'day $n',
      ]);
    });

    testWidgets('leaves pictures out, and becomes 1080 pixel images', (
      t,
    ) async {
      final repo = _Repo(Journal(photos: [_photo('a', 1), _photo('b', 1)]));
      await _open(t, repo, at: '/trips/plan/p1/recap', scale: 1.6);
      expect(find.text('Share 3 pictures'), findsOneWidget);
      expect(find.text('Hot and happy'), findsOneWidget);
      await t.tap(find.byType(Checkbox).first);
      await t.tap(find.byType(Switch));
      await t.pumpAndSettle();
      expect(find.text('Share 2 pictures'), findsOneWidget);
      expect(find.text('Hot and happy'), findsNothing);

      await t.tap(find.text('Post'));
      await t.pumpAndSettle();
      final box = t.renderObject<RenderRepaintBoundary>(
        find
            .ancestor(
              of: find.byType(RecapPicture).first,
              matching: find.byType(RepaintBoundary),
            )
            .first,
      );
      await t.runAsync(() async {
        final image = await decodeImageFromList(await cardPng(box));
        expect((image.width, image.height), (1080, 1350));
      });
    });

    testWidgets('reaches the share menu as named files', (t) async {
      final temp = Directory.systemTemp.createTempSync('recap');
      addTearDown(() => temp.deleteSync(recursive: true));
      final messenger = t.binding.defaultBinaryMessenger;
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      const share = MethodChannel('dev.fluttercommunity.plus/share');
      Map? shared;
      messenger.setMockMethodCallHandler(paths, (_) async => temp.path);
      messenger.setMockMethodCallHandler(share, (call) async {
        shared = call.arguments as Map;
        return '';
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(paths, null);
        messenger.setMockMethodCallHandler(share, null);
      });

      final repo = _Repo(Journal(photos: [_photo('a', 1), _photo('b', 1)]));
      await _open(t, repo, at: '/trips/plan/p1/recap');
      await t.tap(find.text('Share 3 pictures'));
      for (var i = 0; i < 100 && shared == null; i++) {
        await t.runAsync(
          () => Future.delayed(const Duration(milliseconds: 50)),
        );
        await t.pump();
      }
      final files = [for (final p in shared!['paths'] as List) File('$p')];
      expect(
        [for (final f in files) f.uri.pathSegments.last],
        ['trip-1.png', 'trip-2.png', 'trip-3.png'],
      );
      expect(files.every((f) => f.lengthSync() > 1000), isTrue);
      expect(find.text('The pictures could not be made'), findsNothing);
      await t.pumpAndSettle();
    });
  });

  testWidgets('the journal has the days so far with lines, places and photos', (
    t,
  ) async {
    await _open(t, _Repo(Journal(photos: [_photo('a', 1, caption: 'Gold')])));
    expect(find.text('3 days, 2 places, 1 photo'), findsOneWidget);
    expect(find.text('Hot and happy'), findsOneWidget);
    expect(find.text('Wat Pho'), findsOneWidget);
    expect(find.text('Zoo'), findsNothing);
    // Day 3 has not come yet.
    expect(find.text('Day label 3, Bangkok'), findsNothing);
    await t.tap(find.text('Write a line about this day'));
    await t.pumpAndSettle();
    expect(find.text('close 2'), findsOneWidget);
  });

  testWidgets('adds photos to a day, and keeps what did not get through', (
    t,
  ) async {
    final repo = _Repo(const Journal())..failures = 1;
    await _open(
      t,
      repo,
      picks: [_png, _png, Uint8List.fromList(utf8.encode('not a photo'))],
    );
    await t.tap(find.text('Add photos').at(1));
    await t.pumpAndSettle();
    expect(repo.added.map((a) => a.$1), [2]);
    expect(find.textContaining('2 not added'), findsOneWidget);
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(repo.added, hasLength(2));
    expect(find.textContaining('1 not added'), findsOneWidget);
    await t.tap(find.text('Leave out'));
    await t.pumpAndSettle();
    expect(find.textContaining('not added'), findsNothing);
  });

  testWidgets('a photo gets a caption, stays out of sharing, or goes', (
    t,
  ) async {
    final repo = _Repo(Journal(photos: [_photo('a', 1)]));
    await _open(t, repo);
    Future<void> option(String name) async {
      await t.tap(find.byTooltip('Photo options'));
      await t.pumpAndSettle();
      await t.tap(find.text(name).last);
      await t.pumpAndSettle();
    }

    await t.tap(find.byType(PhotoTile).last);
    await t.pumpAndSettle();
    await t.tap(find.text('Add a caption'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Gold ');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    await option('Keep it out of sharing');
    expect(repo.changed.map((c) => '${c.$2}'), [
      '{caption: Gold}',
      '{shared: false}',
    ]);
    await option('Delete');
    await t.tap(find.widgetWithText(TextButton, 'Delete'));
    await t.pumpAndSettle();
    expect(repo.now.photos, isEmpty);
    expect(find.byType(PhotoViewer), findsNothing);
  });

  testWidgets('sharing says what others see, and can stop', (t) async {
    final repo = _Repo(
      Journal(
        canShare: true,
        code: 'abc',
        shared: true,
        photos: [_photo('a', 1, shared: false)],
      ),
    );
    await _open(t, repo);
    await t.tap(find.text('Share your trip'));
    await t.pumpAndSettle();
    await t.tap(find.text('A page with a link'));
    await t.pumpAndSettle();
    expect(find.textContaining('Never your bookings'), findsOneWidget);
    expect(find.text('1 photo is kept out.'), findsOneWidget);
    expect(find.textContaining('still travelling'), findsOneWidget);
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    await t.tap(find.text('Stop sharing'));
    await t.pumpAndSettle();
    expect(repo.shares, [
      {'on': true, 'withLines': false},
      {'on': false},
    ]);
    expect(find.text('Stop sharing'), findsNothing);
  });

  testWidgets('fits a small phone with large text', (t) async {
    final repo = _Repo(Journal(photos: [_photo('a', 1), _photo('b', 2)]));
    await _open(t, repo, scale: 1.6, size: const Size(320, 640));
    expect(t.takeException(), isNull);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -700));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}
