import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:travelhues_mapp/features/creator_studio/studio_api.dart';
import 'package:travelhues_mapp/features/creator_studio/studio_videos.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/season_cards.dart';
import 'package:travelhues_mapp/features/planner/trip_reels.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// Stands in for the phone's player: remembers what plays, and how loud.
class _Player extends VideoPlayerPlatform {
  final events = <int, StreamController<VideoEvent>>{};
  final urls = <int, String>{};
  final playing = <String>{};
  final volume = <String, double>{};
  String bad = '';
  var _next = 0;

  void end(String url) =>
      events[urls.entries.lastWhere((e) => e.value == url).key]!.add(
        VideoEvent(eventType: VideoEventType.completed),
      );

  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final id = _next++;
    final url = urls[id] = Uri.parse(options.dataSource.uri!).pathSegments.last;
    final stream = events[id] = StreamController<VideoEvent>();
    if (url == bad) {
      stream.addError(PlatformException(code: 'gone', message: 'gone'));
    } else {
      stream.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(seconds: 8),
          size: const Size(540, 960),
        ),
      );
    }
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int id) => events[id]!.stream;
  @override
  Future<void> play(int id) async => playing.add(urls[id]!);
  @override
  Future<void> pause(int id) async => playing.remove(urls[id]);
  @override
  Future<void> dispose(int id) async => playing.remove(urls[id]);
  @override
  Future<void> setVolume(int id, double v) async => volume[urls[id]!] = v;
  @override
  Future<void> setLooping(int id, bool looping) async {}
  @override
  Future<void> setPlaybackSpeed(int id, double speed) async {}
  @override
  Future<void> seekTo(int id, Duration position) async {}
  @override
  Future<Duration> getPosition(int id) async => const Duration(seconds: 1);
  @override
  Future<void> setMixWithOthers(bool mix) async {}
  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();
}

class _Planner extends PlannerRepository {
  _Planner() : super(Dio());
  final seen = <String>[];
  @override
  Future<void> reelSeen(String id, String what) async => seen.add('$id $what');
}

class _Studio extends StudioApi {
  _Studio({this.list = const []}) : super(Dio());
  List<Json> list;
  final calls = <Object>[];

  @override
  Future<List<Json>> videos() async => list;
  @override
  Future<List<Json>> trips() async => [
    {'id': 't1', 'title': 'Slow Krabi', 'status': 'live', 'cover': 'krabi'},
    {'id': 't2', 'title': 'Pai loop', 'status': 'draft', 'cover': 'hills'},
  ];
  @override
  Future<String> sendVideo(
    XFile file, {
    void Function(double done)? onProgress,
  }) async {
    calls.add('video ${await file.length()}');
    return '/media/aaaaaaaaaaaaaaaa.mp4';
  }

  @override
  Future<String> sendPoster(Uint8List jpeg) async =>
      '/media/bbbbbbbbbbbbbbbb.jpg';
  @override
  Future<Json> addVideo(Json body) async {
    calls.add(body);
    return {};
  }

  @override
  Future<void> removeVideo(String id) async => calls.add('remove $id');
}

class _Prep extends VideoPrep {
  const _Prep();
  static final _file = XFile.fromData(Uint8List(900), name: 'clip.mp4');
  @override
  Future<XFile?> pick() async => _file;
  @override
  Future<ReadyVideo> prepare(XFile picked, void Function(double) on) async =>
      (file: XFile.fromData(Uint8List(300)), poster: Uint8List(3));
  @override
  Future<void> tidy() async {}
}

TripReel _reel(String id, {String source = 'upload', bool sample = false}) =>
    TripReel.fromJson({
      'id': id,
      'source': source,
      'url': source == 'upload'
          ? '/media/$id.mp4'
          : 'https://www.instagram.com/reel/$id/',
      'caption': 'Caption $id',
      'sample': sample,
      'trip': {
        'id': 'trip-$id',
        'title': 'Trip $id',
        'cover': 'krabi',
        'days': 5,
        'creator': {'displayName': 'Ploy Suwan'},
      },
    });

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  _Planner? planner,
  _Studio? studio,
  bool still = false,
}) async {
  tester.view.physicalSize = const Size(400, 860);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => child),
      GoRoute(
        path: '/t/:id',
        builder: (_, s) =>
            Scaffold(body: Text('OPEN ${s.pathParameters['id']}')),
      ),
      GoRoute(
        path: '/trips/new',
        builder: (_, s) => Scaffold(body: Text('NEW ${s.uri.query}')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        plannerRepositoryProvider.overrideWithValue(planner ?? _Planner()),
        if (studio != null) studioApiProvider.overrideWithValue(studio),
        videoPrepProvider.overrideWithValue(const _Prep()),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, page) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: page!,
        ),
      ),
    ),
  );
  await _settle(tester);
}

Widget _home(List<TripReel> reels) => Scaffold(
  body: ListView(
    children: [
      TripReels(reels: reels),
      const SizedBox(height: 1500),
    ],
  ),
);

void main() {
  late _Player player;
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => VideoPlayerPlatform.instance = player = _Player());

  testWidgets('videos play one by one, silent, only while on the screen', (
    tester,
  ) async {
    final planner = _Planner();
    await _pump(
      tester,
      _home([_reel('a', sample: true), _reel('b'), _reel('c')]),
      planner: planner,
    );
    expect(player.playing, {'a.mp4'});
    expect(player.volume['a.mp4'], 0);
    // The next one is ready but waits.
    expect(player.urls.values, containsAll(['a.mp4', 'b.mp4']));
    expect(find.text('Sample'), findsOneWidget);

    player.end('a.mp4');
    await _settle(tester);
    expect(player.playing, {'b.mp4'});
    expect(planner.seen, ['a play']);

    await tester.tap(find.byTooltip('Turn sound on').hitTestable().first);
    await _settle(tester);
    expect(player.volume['b.mp4'], 1);

    // After the last comes the first again.
    player.end('b.mp4');
    await _settle(tester);
    player.end('c.mp4');
    await _settle(tester);
    expect(player.playing, {'a.mp4'});

    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await _settle(tester);
    expect(player.playing, isEmpty);
  });

  testWidgets('the line under it opens the trip, and nothing plays behind', (
    tester,
  ) async {
    final planner = _Planner();
    await _pump(tester, _home([_reel('a'), _reel('b')]), planner: planner);
    await tester.tap(find.text('Trip a').first);
    await _settle(tester);
    expect(find.text('OPEN trip-a'), findsOneWidget);
    expect(planner.seen, contains('a open'));
    expect(player.playing, isEmpty);
  });

  testWidgets('Instagram and broken videos show a picture, then move on', (
    tester,
  ) async {
    player.bad = 'b.mp4';
    await _pump(tester, _home([_reel('i', source: 'instagram'), _reel('b')]));
    expect(find.text('Watch on Instagram'), findsWidgets);
    expect(player.playing, isEmpty);
    await tester.pump(const Duration(seconds: 6));
    await _settle(tester);
    expect(find.text('Trip b').hitTestable(), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    await _settle(tester);
    expect(find.text('Watch on Instagram').hitTestable(), findsOneWidget);
    // Leave nothing waiting.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a phone set to less motion plays only when asked', (
    tester,
  ) async {
    await _pump(tester, _home([_reel('a'), _reel('b')]), still: true);
    expect(player.playing, isEmpty);
    await tester.tap(find.byTooltip('Play').hitTestable().first);
    await _settle(tester);
    expect(player.playing, {'a.mp4'});
  });

  testWidgets('a season card says when and how much, and fills in the trip', (
    tester,
  ) async {
    final card = SeasonCard.fromJson({
      'id': 'sakura',
      'country': 'Japan',
      'title': 'Plan your trip to Japan to see the cherry blossoms',
      'when': 'Late March to early April',
      'cover': 'sakura',
      'start': '2027-03-28',
      'end': '2027-04-04',
      'days': 8,
      'from': 58000,
    });
    await _pump(
      tester,
      Scaffold(
        body: ListView(
          children: [
            SeasonDeck(cards: [card, card]),
          ],
        ),
      ),
    );
    expect(find.textContaining('₹58,000', findRichText: true), findsWidgets);
    expect(
      find.textContaining('flights extra', findRichText: true),
      findsWidgets,
    );
    await tester.tap(find.text(card.title).first);
    await _settle(tester);
    expect(
      find.text('NEW to=Japan&from=2027-03-28&until=2027-04-04&budget=Budget'),
      findsOneWidget,
    );
  });

  testWidgets('a creator uploads a video for a trip', (tester) async {
    final studio = _Studio();
    await _pump(tester, const StudioVideosScreen(add: true), studio: studio);
    await tester.tap(find.text('Upload a video'));
    await _settle(tester);
    expect(find.text('Video chosen'), findsOneWidget);
    expect(find.byKey(const ValueKey('video-link')), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('video-instagram')),
      'instagram.com/reel/abc',
    );
    await tester.tap(find.text('Pai loop'));
    await _settle(tester);
    expect(find.textContaining('This trip is a draft'), findsOneWidget);
    await tester.tap(find.text('Slow Krabi'));
    await tester.enterText(
      find.byKey(const ValueKey('video-caption')),
      'Low tide',
    );
    await _settle(tester);
    await tester.ensureVisible(find.text('Add video'));
    await tester.tap(find.text('Add video'));
    await _settle(tester);
    expect(studio.calls, [
      'video 300',
      {
        'tripId': 't1',
        'url': '/media/aaaaaaaaaaaaaaaa.mp4',
        'caption': 'Low tide',
        'poster': '/media/bbbbbbbbbbbbbbbb.jpg',
        'instagram': 'instagram.com/reel/abc',
      },
    ]);
    expect(find.text('Your video is added'), findsOneWidget);
  });

  testWidgets('a creator sees how videos do, and why one does not show', (
    tester,
  ) async {
    final studio = _Studio(
      list: [
        for (final (id, showing, hidden) in [
          ('v1', true, false),
          ('v2', false, false),
          ('v3', false, true),
        ])
          {
            'id': id,
            'caption': 'Clip $id',
            'showing': showing,
            'hidden': hidden,
            'plays': 1,
            'opens': 4,
            'templateId': 't1',
            'trip': {'title': 'Slow Krabi', 'cover': 'krabi'},
          },
      ],
    );
    await _pump(tester, const StudioVideosScreen(), studio: studio);
    expect(find.text('1 play, 4 trip opens'), findsNWidgets(3));
    expect(find.text('On Home'), findsOneWidget);
    expect(find.text('Publish the trip to show it.'), findsOneWidget);
    expect(find.text('TravelHues took this one off Home.'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove').first);
    await _settle(tester);
    expect(studio.calls, isEmpty);
    await tester.tap(find.text('Remove it'));
    await _settle(tester);
    expect(studio.calls, ['remove v1']);

    // A link that cannot play here says so before it is added.
    await tester.tap(find.text('Add a video'));
    await _settle(tester);
    await tester.enterText(
      find.byKey(const ValueKey('video-link')),
      'https://www.instagram.com/reel/abc/',
    );
    await _settle(tester);
    expect(find.textContaining('does not let reels play'), findsOneWidget);
  });
}
