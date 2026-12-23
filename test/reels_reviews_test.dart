import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/account/saved_screen.dart';
import 'package:travelhues_mapp/features/auth/auth_repository.dart';
import 'package:travelhues_mapp/features/planner/creator_card.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';
import 'package:travelhues_mapp/features/planner/say_it.dart';
import 'package:travelhues_mapp/features/planner/trip_reviews.dart';
import 'package:travelhues_mapp/features/reels/reel_screen.dart';
import 'package:travelhues_mapp/features/reels/reels_repository.dart';
import 'package:travelhues_mapp/shared/hue/hue_kit.dart';
import 'package:travelhues_mapp/shared/mouth.dart';
import 'package:travelhues_mapp/shared/models/people.dart';
import 'package:travelhues_mapp/shared/models/person.dart';
import 'package:travelhues_mapp/shared/people_repository.dart';

const _link = 'https://www.instagram.com/reel/Abc123/';

Map<String, dynamic> _match(String id, String name) => {
  'placeId': id,
  'name': name,
  'address': 'Krabi, Thailand',
  'lat': 8.0,
  'lng': 98.8,
  'rating': 4.6,
  'mapsUrl': 'https://maps.google.com/?cid=1',
};

Map<String, dynamic> _reel({
  String status = 'review',
  String savedRailay = '',
}) => {
  'id': 'r1',
  'status': status,
  'url': _link,
  'platform': 'instagram',
  'authorHandle': 'ploy',
  'caption': 'Three days in Krabi',
  'destination': status == 'review' ? 'Krabi' : '',
  'error': status == 'failed' ? 'This reel is private or restricted' : '',
  'canRetry': status == 'failed',
  'progress': {'stage': 'Reading the reel', 'percent': 40},
  'found': status == 'review' ? 3 : 0,
  'kept': savedRailay.isEmpty ? 0 : 1,
  if (status == 'review')
    'days': [
      {
        'day': 1,
        'title': '',
        'places': [
          {
            'key': 'a',
            'name': 'Railay',
            'category': 'sight',
            'match': _match('g1', 'Railay Beach'),
            'options': [],
            'savedPlaceId': savedRailay,
          },
          {
            'key': 'b',
            'name': 'the noodle place',
            'category': 'food',
            'match': null,
            'options': [
              _match('g2', 'Krabi Noodles'),
              _match('g3', 'Ao Nang Noodles'),
            ],
          },
          {
            'key': 'c',
            'name': 'Secret bay',
            'category': 'sight',
            'options': [],
          },
        ],
      },
    ],
};

class _Reels extends ReelsRepository {
  _Reels(this.answers) : super(Dio());

  /// What each read gives, the last one again and again.
  final List<Map<String, dynamic>> answers;
  final shared = <String>[];
  Map<String, String>? kept;
  bool removed = false;

  Reel _next() =>
      Reel.fromJson(answers.length > 1 ? answers.removeAt(0) : answers.first);

  @override
  Future<Reel> add(String url) async {
    shared.add(url);
    return Reel.fromJson(answers.first);
  }

  @override
  Future<Reel> one(String id) async => _next();
  @override
  Future<List<Reel>> mine() async => [
    if (!removed && answers.first.isNotEmpty) Reel.fromJson(answers.first),
  ];
  @override
  Future<List<KeptPlace>> places() async => [
    if (kept != null)
      KeptPlace.fromJson({
        'id': 'k1',
        'category': 'sight',
        'googlePlaceId': 'g1',
        'name': 'Railay Beach',
        'city': 'Krabi',
        'savedReelId': 'r1',
      }),
  ];
  final wished = <Map<String, dynamic>>[];
  final dropped = <String>[];
  bool offline = false;

  @override
  Future<KeptPlace> savePlace(Map<String, dynamic> wish) async {
    if (offline) throw Exception('offline');
    wished.add(wish);
    return KeptPlace.fromJson({
      ...wish,
      'id': 'w${wished.length}',
      'googlePlaceId': wish['placeId'] ?? '',
      'city': wish['place'],
      'countryName': wish['destination'],
    });
  }

  @override
  Future<void> removePlace(String id) async => dropped.add(id);
  @override
  Future<Reel> keep(String id, Map<String, String> picks) async {
    kept = {...picks};
    answers
      ..clear()
      ..add(_reel(savedRailay: 'g1'));
    return Reel.fromJson(answers.first);
  }

  @override
  Future<void> remove(String id) async => removed = true;
}

class _NoAuth extends Fake implements AuthRepository {}

class _People extends PeopleRepository {
  _People() : super(Dio(), _NoAuth());
  @override
  Future<List<ContentMark>> loadMarks() async => const [];
}

final _plan = {
  'id': 'p1',
  'title': 'Thailand',
  'destination': 'Thailand',
  'cover': 'bangkok',
  'places': ['Krabi'],
  'dateRange': '6 to 8 Mar',
  'daysToGo': 20,
  'nights': 2,
  'travellers': 2,
  'share': {'role': 'owner', 'people': []},
  'days': [
    for (final n in [1, 2])
      {'n': n, 'place': 'Krabi', 'label': 'Day $n', 'items': []},
  ],
};

class _Planner extends PlannerRepository {
  _Planner({this.canReview = false}) : super(Dio());
  final bool canReview;
  final added = <Map<String, dynamic>>[];
  Map<String, dynamic>? mine;

  @override
  Future<List<PlanSummary>> myPlans() async => [PlanSummary.fromJson(_plan)];
  @override
  Future<PlanView> plan(String id) async => PlanView.fromJson(_plan);
  @override
  Future<PlanView> addItem(String id, Map<String, dynamic> body) {
    added.add(body);
    return plan(id);
  }

  @override
  Future<TripReviewList> tripReviews(String id) async =>
      TripReviewList.fromJson({
        'rating': mine?['rating'],
        'reviews': mine == null ? 0 : 1,
        'items': [?mine],
        'mine': mine,
        'canReview': canReview,
      });

  @override
  Future<TripReviewList> reviewTrip(String id, int rating, String text) {
    mine = {
      'by': 'Asha Rao',
      'rating': rating,
      'text': text,
      'createdAt': '2026-12-20T10:00:00.000Z',
    };
    return tripReviews(id);
  }

  @override
  Future<TripReviewList> removeTripReview(String id) {
    mine = null;
    return tripReviews(id);
  }
}

class _SignedIn extends SessionController {
  @override
  Future<Session?> build() async => const Session(
    token: 't',
    refreshToken: 'r',
    role: SessionRole.traveler,
    username: 'asha',
    displayName: 'Asha Rao',
  );
}

class _Mouth extends Mouth {
  final said = <String>[];
  ValueChanged<String>? _onOver;

  void over(String problem) {
    final done = _onOver;
    _onOver = null;
    done?.call(problem);
  }

  @override
  Future<void> say(
    String words, {
    required String language,
    required List<String> tags,
    required ValueChanged<String> onOver,
  }) async {
    over('');
    _onOver = onOver;
    said.add('$words ${tags.first}');
  }

  @override
  Future<void> stop() async => over('');
}

class _Choice extends SayItChoice {
  @override
  Future<({String country, String language})?> build() async => null;
  @override
  Future<void> pick(String country, String language) async =>
      state = AsyncData((country: country, language: language));
}

Future<List<String>> _open(
  WidgetTester tester,
  Widget child, {
  _Reels? reels,
  _Planner? planner,
  Mouth? mouth,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final went = <String>[];
  final router = GoRouter(
    routes: [GoRoute(path: '/', builder: (_, _) => child)],
    errorBuilder: (_, state) {
      went.add('${state.uri}');
      return const Scaffold(body: Text('elsewhere'));
    },
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWith(_SignedIn.new),
        reelsRepositoryProvider.overrideWithValue(
          reels ?? _Reels([const <String, dynamic>{}]),
        ),
        plannerRepositoryProvider.overrideWithValue(planner ?? _Planner()),
        peopleRepositoryProvider.overrideWithValue(_People()),
        if (mouth != null) mouthProvider.overrideWithValue(mouth),
        sayItProvider.overrideWith(_Choice.new),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await _settle(tester);
  return went;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('finds the reel link in what an app shares', () {
    expect(reelLink('$_link?igsh=x'), '$_link?igsh=x');
    expect(
      reelLink('Look at this! https://vm.tiktok.com/ZMabc/ on TikTok'),
      'https://vm.tiktok.com/ZMabc/',
    );
    expect(reelLink('https://youtu.be/dQw4w9WgXcQ'), isNotEmpty);
    expect(reelLink('https://youtube.com/shorts/abcdef1'), isNotEmpty);
    expect(reelLink('https://www.booking.com/hotel/th/x.html'), isEmpty);
    expect(reelLink('https://www.instagram.com/ploy/'), isEmpty);
    // A booking email that ends with the airline's Instagram post.
    expect(reelLink('${'Your booking is confirmed. ' * 20}$_link'), isEmpty);
  });

  testWidgets('a shared reel is kept, read, then its places are saved', (
    tester,
  ) async {
    final reels = _Reels([_reel(status: 'processing'), _reel()]);
    await _open(tester, const ReelScreen(link: _link), reels: reels);
    expect(reels.shared, [_link]);
    expect(find.text('Saved. Now finding the places'), findsOneWidget);
    reels.answers.removeAt(0);
    await tester.pump(const Duration(seconds: 3));
    await _settle(tester);
    expect(find.text('Railay Beach'), findsOneWidget);
    expect(find.text('Not on Google Maps'), findsOneWidget);
    expect(find.text('Save 1 place'), findsOneWidget);

    // Not sure which one: the person picks.
    await tester.tap(find.text('the noodle place'));
    await _settle(tester);
    await tester.tap(find.text('Ao Nang Noodles'));
    await _settle(tester);
    await tester.tap(find.text('Save 2 places'));
    await _settle(tester);
    expect(reels.kept, {'a': 'g1', 'b': 'g3'});
    expect(find.text('Saved'), findsWidgets);
  });

  testWidgets('a reel nothing could be read from is still kept', (
    tester,
  ) async {
    final reels = _Reels([_reel(status: 'failed')]);
    await _open(tester, const ReelScreen(id: 'r1'), reels: reels);
    expect(find.text('The reel is saved'), findsOneWidget);
    expect(find.textContaining('private or restricted'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await _settle(tester);
    expect(reels.shared, [_link]);
  });

  testWidgets('places of a reel go on a day of a trip', (tester) async {
    final planner = _Planner();
    await _open(
      tester,
      const ReelScreen(id: 'r1'),
      reels: _Reels([_reel()]),
      planner: planner,
    );
    await tester.tap(find.text('Add to a trip'));
    await _settle(tester);
    await tester.tap(find.text('Add to day 1'));
    await _settle(tester);
    final body = planner.added.single;
    expect(body['title'], 'Railay Beach');
    expect(body['kind'], 'Sight');
    expect((body['place'] as Map)['placeId'], 'g1');
    expect(find.text('Added to day 1'), findsOneWidget);
  });

  testWidgets('saved: reels, their places, and a pasted link', (tester) async {
    final reels = _Reels([_reel()])..kept = {'a': 'g1'};
    final went = await _open(tester, const SavedScreen(), reels: reels);
    expect(find.text('Railay Beach'), findsOneWidget);
    expect(find.text('Sights 1'), findsOneWidget);
    await tester.tap(find.text('Reels (1)'));
    await _settle(tester);
    expect(find.text('Krabi'), findsOneWidget);
    expect(find.textContaining('3 places to look at'), findsOneWidget);
    await tester.tap(find.text('Itineraries'));
    await _settle(tester);
    expect(find.text('No saved itineraries yet'), findsOneWidget);

    await tester.tap(find.text('Reels (1)'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField), 'nothing here');
    await tester.tap(find.byTooltip('Save this reel'));
    await _settle(tester);
    expect(went, isEmpty);
    await tester.enterText(find.byType(TextField), _link);
    await tester.tap(find.byTooltip('Save this reel'));
    await _settle(tester);
    expect(went.last, startsWith('/account/reels/add?url='));
  });

  testWidgets('saved starts empty and says how to fill it', (tester) async {
    await _open(tester, const SavedScreen(), reels: _Reels([{}]));
    expect(find.text('No places yet'), findsOneWidget);
    await tester.tap(find.text('Reels'));
    await _settle(tester);
    expect(find.text('No reels yet'), findsOneWidget);
  });

  testWidgets('the language follows the trip, and can be changed', (
    tester,
  ) async {
    await _open(
      tester,
      const Scaffold(
        body: SingleChildScrollView(child: SayIt(country: 'Japan')),
      ),
    );
    expect(find.text('Japanese'), findsOneWidget);
    await tester.tap(find.text('Thank you'));
    await _settle(tester);
    expect(find.text('ありがとうございます'), findsOneWidget);
    await tester.tap(find.text('Japanese'));
    await _settle(tester);
    await tester.tap(find.text('Korean'));
    await _settle(tester);
    expect(find.text('Japanese'), findsNothing);
    await tester.tap(find.text('Thank you'));
    await _settle(tester);
    expect(find.text('감사합니다'), findsOneWidget);
  });

  testWidgets('a phrase can be heard, one at a time', (tester) async {
    final mouth = _Mouth();
    await _open(
      tester,
      const Scaffold(
        body: SingleChildScrollView(child: SayIt(country: 'Japan')),
      ),
      mouth: mouth,
    );
    await tester.tap(find.text('Listen').first);
    await _settle(tester);
    expect(mouth.said, ['こんにちは ja-JP']);
    // The card turns, to read along.
    expect(find.text('こんにちは'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);
    await tester.tap(find.text('Listen').first);
    await _settle(tester);
    expect(mouth.said.last, 'ありがとうございます ja-JP');
    expect(find.text('Stop'), findsOneWidget);
    mouth.over('Your phone has no Japanese voice.');
    await _settle(tester);
    expect(find.text('Stop'), findsNothing);
    expect(find.text('Your phone has no Japanese voice.'), findsOneWidget);
  });

  test('every language has every phrase, and a voice', () {
    for (final book in phrasebook.values) {
      expect(book.words, hasLength(6));
    }
    expect(voices.keys, phrasebook.keys);
  });

  testWidgets('a creator card shows only what is known', (tester) async {
    await _open(
      tester,
      Scaffold(
        body: Row(
          children: [
            CreatorCard(
              width: 180,
              creator: CreatorListItem.fromJson(const {
                'username': 'ploy',
                'displayName': 'Ploy',
                'countries': 4,
                'trips': 2,
                'rating': 4.5,
                'reviews': 2,
                'instagram': 'ploy.goes',
              }),
              onTap: () {},
            ),
            CreatorCard(
              width: 180,
              creator: CreatorListItem.fromJson(const {
                'username': 'new',
                'displayName': 'New one',
                'trips': 1,
              }),
              onTap: () {},
            ),
          ],
        ),
      ),
    );
    expect(find.text('2 trips · 4 countries'), findsOneWidget);
    expect(find.text('4.5 · 2 reviews'), findsOneWidget);
    expect(find.text('@ploy.goes'), findsOneWidget);
    expect(find.text('1 trip'), findsOneWidget);
    expect(find.text('No reviews yet'), findsOneWidget);
  });

  testWidgets('who planned with a trip can review it, change it, remove it', (
    tester,
  ) async {
    final planner = _Planner(canReview: true);
    await _open(
      tester,
      const Scaffold(body: TripReviews(id: 't1')),
      planner: planner,
    );
    expect(find.text('No reviews yet'), findsOneWidget);
    await tester.tap(find.text('Write a review'));
    await _settle(tester);
    // Nothing to save before a star is picked.
    expect(
      tester
          .widget<HueButton>(find.widgetWithText(HueButton, 'Save review'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('4 stars'));
    await tester.enterText(find.byType(TextField), 'Good food stops');
    await tester.pump();
    await tester.tap(find.text('Save review'));
    await _settle(tester);
    expect(planner.mine!['rating'], 4);
    expect(find.text('4.0 · 1 review'), findsOneWidget);
    expect(find.text('Good food stops'), findsOneWidget);
    expect(find.text('Dec 2026'), findsOneWidget);

    await tester.tap(find.text('Change your review'));
    await _settle(tester);
    await tester.tap(find.text('Remove my review'));
    await _settle(tester);
    expect(planner.mine, isNull);
    expect(find.text('No reviews yet'), findsOneWidget);
  });

  testWidgets('others read reviews but cannot write one', (tester) async {
    await _open(tester, const Scaffold(body: TripReviews(id: 't1')));
    expect(find.text('Write a review'), findsNothing);
    expect(find.textContaining('can review it'), findsOneWidget);
  });
}
