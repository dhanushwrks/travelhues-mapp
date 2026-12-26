import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/private_box.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/planner/creator_picks.dart';
import 'package:travelhues_mapp/features/planner/instagram_stage.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/pro.dart';
import 'package:travelhues_mapp/features/planner/watch_screen.dart';
import 'package:travelhues_mapp/shared/content_repository.dart';
import 'package:travelhues_mapp/shared/hue/hue_kit.dart';
import 'package:travelhues_mapp/shared/models/short_ad.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// Stands in for the phone's player: remembers what plays.
class _Player extends VideoPlayerPlatform {
  final urls = <int, String>{};
  final playing = <String>{};
  final volume = <String, double>{};
  var _next = 0;

  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    urls[_next] = Uri.parse(options.dataSource.uri!).pathSegments.last;
    return _next++;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int id) => Stream.value(
    VideoEvent(
      eventType: VideoEventType.initialized,
      duration: const Duration(seconds: 8),
      size: const Size(540, 960),
    ),
  );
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

Map<String, dynamic> _trip(String id) => {
  'id': 'trip-$id',
  'title': 'Trip $id',
  'country': 'Thailand',
  'places': ['Krabi', 'Bangkok'],
  'cover': 'krabi',
  'days': 5,
  'creator': {'displayName': 'Ploy Suwan', 'username': 'ploy'},
};

class _Planner extends PlannerRepository {
  _Planner({this.pro0 = false, this.gram = false}) : super(Dio());
  final bool pro0;

  /// The first video is a reel on Instagram.
  final bool gram;
  bool waiting = false;
  final seen = <String>[];
  final asked = <String>[];

  @override
  Future<List<TripReel>> reels([String country = '']) async {
    asked.add(country);
    if (country == 'Nepal') return const [];
    return [
      for (final id in ['a', 'b', 'c', 'd'])
        TripReel.fromJson({
          'id': id,
          'source': gram && id == 'a' ? 'instagram' : 'upload',
          'url': gram && id == 'a'
              ? 'https://www.instagram.com/reel/$id/'
              : '/media/$id.mp4',
          'caption': 'Caption $id',
          'trip': _trip(id),
        }),
    ];
  }

  @override
  Future<List<TripCard>> catalog(CatalogQuery q) async => q.country == 'Nepal'
      ? const []
      : [
          for (final id in ['a', 'z']) TripCard.fromJson(_trip(id)),
        ];
  @override
  Future<void> reelSeen(String id, String what) async => seen.add('$id $what');
  @override
  Future<List<ThingToDo>> thingsToDo(String country) async => [
    ThingToDo.fromJson({
      'place': 'Krabi',
      'title': 'Four islands by longtail',
      'bookAt': [
        {
          'partner': 'Klook',
          'note': 'n',
          'go': {'partner': 'klook'},
        },
        {
          'partner': 'GetYourGuide',
          'note': 'n',
          'affiliate': true,
          'go': {'partner': 'getyourguide', 'vertical': 'activity'},
        },
      ],
    }),
  ];

  ProView get _pro => ProView.fromJson({
    'active': pro0,
    'waiting': waiting,
    'features': [
      {'key': 'noAds', 'allowed': pro0},
    ],
  });
  @override
  Future<ProView> pro() async => _pro;
  @override
  Future<ProView> waitForPro() async {
    waiting = true;
    return _pro;
  }
}

class _Content extends ContentRepository {
  _Content(this.ads) : super(Dio());
  final List<ShortAd> ads;
  @override
  Future<List<ShortAd>> publishedAds() async => ads;
}

class _SignedIn extends SessionController {
  @override
  Future<Session?> build() async => const Session(
    token: 't',
    role: SessionRole.traveler,
    username: 'dev',
    displayName: 'Dev',
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

Future<_Planner> _open(
  WidgetTester tester,
  Widget child, {
  _Planner? planner,
  List<ShortAd> ads = const [],
  MemoryBox? box,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = planner ?? _Planner();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        plannerRepositoryProvider.overrideWithValue(repo),
        contentRepositoryProvider.overrideWithValue(_Content(ads)),
        sessionProvider.overrideWith(_SignedIn.new),
        privateBoxProvider.overrideWithValue(box ?? MemoryBox()),
        instagramStageProvider.overrideWithValue(
          (url, onBroken) =>
              TextButton(onPressed: onBroken, child: Text('EMBED $url')),
        ),
      ],
      child: MaterialApp.router(
        routerConfig: GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => child),
            GoRoute(
              path: '/watch',
              builder: (_, s) => WatchScreen(
                country: s.uri.queryParameters['country'] ?? '',
                start: s.uri.queryParameters['start'] ?? '',
              ),
            ),
            GoRoute(
              path: '/:rest(.*)',
              builder: (_, s) => Scaffold(body: Text('OPEN ${s.uri}')),
            ),
          ],
        ),
      ),
    ),
  );
  await _settle(tester);
  return repo;
}

Future<void> _up(WidgetTester tester) async {
  await tester.drag(find.byType(PageView), const Offset(0, -600));
  await _settle(tester);
}

void main() {
  late _Player player;
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => VideoPlayerPlatform.instance = player = _Player());

  test('one ad after every three videos, and none for Pro', () {
    final reels = [
      for (var i = 0; i < 7; i++)
        TripReel.fromJson({'id': '$i', 'trip': _trip('$i')}),
    ];
    final feed = watchFeed(reels, const [ProAd()]);
    expect(
      [for (final f in feed) f is WatchAd ? 'ad' : 'v'].join(' '),
      'v v v ad v v v ad v',
    );
    expect(watchFeed(reels, const []), reels);
  });

  testWidgets('three videos, an ad that says so, then a video again', (
    tester,
  ) async {
    final planner = await _open(
      tester,
      const WatchScreen(country: 'Thailand', start: 'b'),
    );
    expect(planner.asked, ['Thailand']);
    // The one that was tapped, with sound.
    expect(player.playing, {'b.mp4'});
    expect(player.volume['b.mp4'], 1);
    await tester.tapAt(const Offset(195, 300));
    await _settle(tester);
    expect(player.playing, isEmpty);

    await _up(tester);
    expect(player.playing, {'c.mp4'});
    await _up(tester);
    expect(player.playing, {'d.mp4'});
    await _up(tester);
    // Only a partner that pays us is an ad, never one that does not.
    expect(find.text('Ad · GetYourGuide'), findsOneWidget);
    expect(find.text('Four islands by longtail'), findsOneWidget);
    expect(find.textContaining('may earn a commission'), findsOneWidget);
    expect(player.playing, isEmpty);
    await _up(tester);
    expect(player.playing, {'a.mp4'});

    await tester.tap(find.text('Itinerary').hitTestable());
    await _settle(tester);
    expect(find.text('OPEN /t/trip-a'), findsOneWidget);
    expect(player.playing, isEmpty);
    expect(planner.seen, contains('a open'));
  });

  testWidgets('a reel plays in Instagram\'s own player, only in sight', (
    tester,
  ) async {
    final planner = await _open(
      tester,
      const WatchScreen(country: 'Thailand', start: 'a'),
      planner: _Planner(gram: true),
    );
    final embed = find.text('EMBED https://www.instagram.com/reel/a/');
    expect(embed, findsOneWidget);
    expect(find.text('Trip a'), findsOneWidget);
    // Meta forbids reading anything out of it, so no play is counted.
    expect(planner.seen, isEmpty);
    await _up(tester);
    expect(embed, findsNothing);
    expect(player.playing, {'b.mp4'});
    await tester.drag(find.byType(PageView), const Offset(0, 600));
    await _settle(tester);
    expect(embed, findsOneWidget);
    // When it does not load, the way to Instagram is still there.
    await tester.tap(embed);
    await _settle(tester);
    expect(embed, findsNothing);
    expect(find.text('Watch on Instagram').hitTestable(), findsOneWidget);
  });

  test('the embed is Instagram\'s own, with a safe address', () {
    final page = instagramPage('https://www.instagram.com/reel/a/"><b>');
    expect(page, contains('https://www.instagram.com/embed.js'));
    expect(page, isNot(contains('"><b>')));
  });

  testWidgets('Pro watches without ads', (tester) async {
    await _open(
      tester,
      const WatchScreen(country: 'Thailand'),
      planner: _Planner(pro0: true),
    );
    for (var i = 0; i < 3; i++) {
      await _up(tester);
    }
    expect(player.playing, {'d.mp4'});
  });

  Widget planning({String country = 'Thailand'}) => Consumer(
    builder: (context, ref, _) => Scaffold(
      body: Column(
        children: [
          const SizedBox(height: 60),
          TextButton(
            onPressed: () => offerCreatorPicks(context, ref, country),
            child: const Text('dates'),
          ),
          CreatorPicksRow(country: country),
        ],
      ),
    ),
  );

  testWidgets('creators\' trips come up once, and come back after a video', (
    tester,
  ) async {
    await _open(tester, planning());
    await tester.tap(find.text('dates'));
    await _settle(tester);
    expect(find.text('Thailand, by creators'), findsOneWidget);
    // The first plays without a sound.
    expect(player.playing, {'a.mp4'});
    expect(player.volume['a.mp4'], 0);
    await tester.tap(find.text('Trip b'));
    await _settle(tester);
    expect(find.byType(WatchScreen), findsOneWidget);
    expect(player.playing, {'b.mp4'});

    await tester.tap(find.byTooltip('Back').hitTestable());
    await _settle(tester);
    expect(find.text('Thailand, by creators'), findsOneWidget);
    await tester.tap(find.text('Plan my own'));
    await _settle(tester);
    await tester.tap(find.text('dates'));
    await _settle(tester);
    expect(find.text('Thailand, by creators'), findsNothing);

    // Four videos, and one itinerary without.
    expect(find.text('4 videos · 5 itineraries to take'), findsOneWidget);
    await tester.tap(find.byType(CreatorPicksRow));
    await _settle(tester);
    expect(find.text('Thailand, by creators'), findsOneWidget);
  });

  testWidgets('nothing comes up where no creator has been', (tester) async {
    await _open(tester, planning(country: 'Nepal'));
    await tester.tap(find.text('dates'));
    await _settle(tester);
    expect(find.text('Plan my own'), findsNothing);
    expect(find.textContaining('trips to Nepal'), findsNothing);
  });

  testWidgets('Pro is offered once a week, and can wait', (tester) async {
    final planner = await _open(
      tester,
      Consumer(
        builder: (context, ref, _) => Scaffold(
          body: TextButton(
            onPressed: () => offerPro(context, ref, why: 'For the next plan'),
            child: const Text('done'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('done'));
    await _settle(tester);
    expect(find.text('Travelhues Pro'), findsOneWidget);
    expect(find.textContaining('cannot be charged'), findsOneWidget);
    await tester.tap(find.text('Tell me when it opens'));
    await _settle(tester);
    expect(planner.waiting, true);
    expect(find.text('You are on the list'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await _settle(tester);
    await tester.tap(find.text('done'));
    await _settle(tester);
    expect(find.byType(ProBenefits), findsNothing);
  });

  testWidgets('the Pro page says what stays free', (tester) async {
    await _open(tester, const ProScreen());
    expect(find.byType(HuePage), findsOneWidget);
    expect(find.text('Always free', skipOffstage: false), findsOneWidget);
    expect(find.text('Tell me when it opens'), findsOneWidget);
  });
}
