import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/env.dart';
import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/where.dart';
import '../../shared/widgets/route_map.dart';
import '../india/india_shapes.dart';
import '../planner/ask_sheet.dart' show NiyaMark;
import '../planner/guide_parts.dart';
import '../planner/month_guide_models.dart' show GuideLine;
import '../planner/nearby_rail.dart';
import '../planner/planner_models.dart';
import '../planner/planner_repository.dart';
import '../reels/wishlist.dart';
import '../planner/add_to_day.dart';
import 'ask_place_sheet.dart';
import 'place_for_trip.dart';
import 'place_page_models.dart';
import 'place_parts.dart';
import 'spot_map.dart';

final guidePageProvider = FutureProvider.autoDispose
    .family<GuidePage, ({String id, GuideKind kind})>(
      (ref, page) => ref
          .watch(plannerRepositoryProvider)
          .guidePage(page.id, kind: page.kind),
    );

/// Countries with a page, by name. Empty while the server knows none.
final guideCountriesProvider = FutureProvider<Map<String, String>>(
  (ref) => ref.watch(plannerRepositoryProvider).guideCountries(),
);

typedef _Tab = ({String id, String label, IconData icon});

/// Everything about a place, a country or a state of India: the map on top, and
/// a sheet over it that takes the whole screen when it is pulled up. Pulled
/// down, the map takes over, with a card for each dot.
class PlacePageScreen extends ConsumerStatefulWidget {
  const PlacePageScreen({
    super.key,
    required this.id,
    this.kind = GuideKind.place,
    this.month = 0,
  });
  final String id;
  final GuideKind kind;

  /// The month someone came for, 1 is January. 0: none.
  final int month;

  @override
  ConsumerState<PlacePageScreen> createState() => _PlacePageScreenState();
}

class _PlacePageScreenState extends ConsumerState<PlacePageScreen> {
  static const _bar = 60.0;
  static const _titleRow = 68.0;
  static const _mapHeight = 230.0;

  final _sheet = DraggableScrollableController();

  /// 0: the map is in view. 1: the sheet covers it.
  final _pulled = ValueNotifier<double>(0);
  ScrollController? _scroll;
  var _tab = 'overview';
  var _start = 0.6;
  var _low = 0.22;

  /// The sheet is down: the map can be used, with the cards of its dots.
  var _explore = false;

  /// The dot whose card is in view, and the only kind shown when not empty.
  var _dot = '';
  var _group = '';
  late int _month = widget.month;

  @override
  void dispose() {
    _sheet.dispose();
    _pulled.dispose();
    super.dispose();
  }

  bool _onSheet(DraggableScrollableNotification n) {
    _pulled.value = ((n.extent - _start) / (1 - _start)).clamp(0.0, 1.0);
    final down = n.extent < (_low + _start) / 2;
    if (down != _explore) {
      setState(() {
        _explore = down;
        if (!down) _dot = '';
      });
    }
    return false;
  }

  Future<void> _slide(double to) async {
    if (!_sheet.isAttached) return;
    HueMotion.still(context)
        ? _sheet.jumpTo(to)
        : await _sheet.animateTo(
            to,
            duration: HueMotion.soft,
            curve: HueMotion.curve,
          );
  }

  /// A dot on the map: its card comes up, and the sheet makes room for it.
  void _pick(String id) {
    HapticFeedback.selectionClick();
    setState(() => _dot = id);
    if (!_explore) _slide(_low);
  }

  List<MapSpot> _spots(GuidePage p) {
    if (p.isCountry) {
      return [
        for (final c in p.places)
          if (c.lat != null && c.lng != null)
            MapSpot(
              spot: PlaceSpot(
                name: c.name,
                text: c.tagline,
                area: c.best.isEmpty ? '' : 'Best ${c.best}',
                lat: c.lat,
                lng: c.lng,
              ),
              group: 'Places',
              color: sightColor,
              photo: PagePhoto(_askOf(c), art: p.cover, credit: false),
              onOpen: () => _to(c),
            ),
      ];
    }
    return [
      for (final (kind, group, spots) in [
        ('Sight', 'Sights', p.sights),
        ('Activity', 'Activities', p.activities),
        ('Food', 'Food', p.eatAt),
      ])
        for (final s in spots)
          if (s.lat != null && s.lng != null)
            MapSpot(
              spot: s,
              group: switch (s.type) {
                'Town' => 'Towns',
                '' => group,
                final type => type,
              },
              color: spotColor(s, kind),
              photo: PagePhoto(
                spotAsk(p, s, kind),
                photo: s.photo,
                art: p.cover,
                credit: false,
              ),
              wish: spotWish(p, s, kind),
              onOpen: () => openSpot(context, p, s, kind),
            ),
    ];
  }

  void _open(String tab) {
    HapticFeedback.selectionClick();
    // Each tab starts at its top.
    if (_scroll case final s? when s.hasClients && s.offset > 0) s.jumpTo(0);
    setState(() => _tab = tab);
  }

  List<_Tab> _tabs(GuidePage p) => [
    (id: 'overview', label: 'Overview', icon: Icons.article_outlined),
    if (p.isState) ...[
      (id: 'see', label: 'Places', icon: Icons.photo_camera_outlined),
      (id: 'food', label: 'Food', icon: Icons.restaurant_rounded),
      (
        id: 'culture',
        label: 'Festivals and arts',
        icon: Icons.celebration_outlined,
      ),
      (id: 'history', label: 'History', icon: Icons.account_balance_outlined),
    ] else if (p.isCountry) ...[
      (id: 'places', label: 'Places', icon: Icons.location_city_rounded),
      (id: 'around', label: 'Get around', icon: Icons.directions_rounded),
      (id: 'food', label: 'Food', icon: Icons.restaurant_rounded),
    ] else ...[
      (id: 'see', label: 'See and do', icon: Icons.photo_camera_outlined),
      (id: 'food', label: 'Food', icon: Icons.restaurant_rounded),
      (id: 'stay', label: 'Stay', icon: Icons.bed_outlined),
      (id: 'around', label: 'Get around', icon: Icons.directions_rounded),
    ],
    if (!p.isState)
      (id: 'tips', label: 'Tips', icon: Icons.lightbulb_outline_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final key = (id: widget.id, kind: widget.kind);
    final async = ref.watch(guidePageProvider(key));
    final page = async.asData?.value;
    if (page == null) {
      return HuePage(
        title: '',
        back: true,
        children: [
          if (async.hasError)
            HueError(
              error: async.error!,
              onRetry: () => ref.invalidate(guidePageProvider(key)),
            )
          else ...const [HueLoading(height: 260), HueLoading()],
        ],
      );
    }
    final top = MediaQuery.paddingOf(context).top;
    final below = MediaQuery.paddingOf(context).bottom;
    final all = _spots(page);
    final spots = _group.isEmpty
        ? all
        : [
            for (final s in all)
              if (s.group == _group) s,
          ];
    final deck = SpotDeck.height(context);
    final kinds = all.map((s) => s.group).toSet().length > 1 ? 52.0 : 0.0;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Hue.bars,
      child: Scaffold(
        backgroundColor: Hue.ground,
        body: LayoutBuilder(
          builder: (context, box) {
            final room = box.maxHeight - top - _bar;
            // On a small phone the map gives way, never the page.
            _start = (1 - (_titleRow + _mapHeight) / room).clamp(0.42, 0.75);
            // Its tabs, clear of Niya below.
            _low = math.min((154 + below) / room, _start);
            return Stack(
              children: [
                Positioned.fill(
                  top: top + _bar,
                  child: _PageMap(
                    page: page,
                    spots: spots,
                    active: _dot,
                    onPick: _pick,
                    padding: _explore
                        ? EdgeInsets.only(
                            top: _titleRow + kinds,
                            bottom: room * _low + deck,
                          )
                        : EdgeInsets.only(
                            top: _titleRow,
                            bottom: room * _start,
                          ),
                  ),
                ),
                if (all.isNotEmpty && !_explore)
                  Positioned(
                    key: const ValueKey('explore'),
                    right: 14,
                    bottom: room * _start + 12,
                    child: HueRoundButton(
                      icon: Icons.open_in_full_rounded,
                      label: 'Explore the map',
                      onTap: () => _slide(_low),
                    ),
                  ),
                if (_explore) ...[
                  Positioned(
                    left: 0,
                    right: 0,
                    top: top + _bar + _titleRow + 10,
                    child: SpotKinds(
                      spots: all,
                      group: _group,
                      onGroup: (group) => setState(() {
                        _group = group;
                        _dot = '';
                      }),
                    ),
                  ),
                  if (spots.isNotEmpty)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: room * _low,
                      child: SpotDeck(
                        key: ValueKey(_group),
                        spots: spots,
                        active: _dot,
                        onActive: (id) => setState(() => _dot = id),
                      ),
                    ),
                ],
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: _header(page, top),
                ),
                Positioned.fill(
                  top: top + _bar,
                  child: NotificationListener<DraggableScrollableNotification>(
                    key: const ValueKey('sheet'),
                    onNotification: _onSheet,
                    child: DraggableScrollableSheet(
                      controller: _sheet,
                      initialChildSize: _start,
                      minChildSize: _low,
                      snap: true,
                      snapSizes: [_start],
                      builder: (context, scroll) =>
                          _body(page, scroll, 150 + below),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: below + 12,
                  child: _Bottom(
                    page: page,
                    pulled: _pulled,
                    onMap: () => _slide(_start),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// The name stands large under the bar while the map shows, and inside it
  /// once the sheet is up.
  Widget _header(GuidePage page, double top) => ValueListenableBuilder(
    valueListenable: _pulled,
    builder: (context, pulled, _) {
      final flag = flagOf(page.country);
      return Container(
        height: top + _bar + _titleRow * (1 - pulled),
        padding: EdgeInsets.fromLTRB(16, top, 16, 0),
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: Hue.blush,
          borderRadius: BorderRadius.vertical(
            bottom: Radius.circular(28 * (1 - pulled)),
          ),
          boxShadow: Hue.cardShadow,
        ),
        child: OverflowBox(
          alignment: Alignment.topCenter,
          maxHeight: _bar + _titleRow,
          child: Column(
            children: [
              SizedBox(
                height: _bar,
                child: Row(
                  children: [
                    HueRoundButton(
                      icon: Icons.arrow_back_rounded,
                      label: 'Back',
                      onTap: () =>
                          context.canPop() ? context.pop() : context.go('/'),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: pulled > 0.5
                          ? Text(
                              page.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Hue.display(18),
                            )
                          : page.isCountry
                          ? const SizedBox.shrink()
                          : _CountryPill(page: page, flag: flag),
                    ),
                    const SizedBox(width: 8),
                    if (page.kind == GuideKind.place)
                      Material(
                        color: Hue.white,
                        shape: const CircleBorder(),
                        elevation: 0.5,
                        shadowColor: const Color(0x2212232A),
                        child: SizedBox.square(
                          dimension: 44,
                          child: SaveHeart(
                            Wish(
                              name: page.name,
                              category: 'sightseeing',
                              town: page.name,
                              country: page.country,
                              lat: page.lat,
                              lng: page.lng,
                            ),
                          ),
                        ),
                      ),
                    // They have one already.
                    if (ForTrip.of(context) == null) ...[
                      const SizedBox(width: 8),
                      HueRoundButton(
                        icon: Icons.add_rounded,
                        label: 'Plan a trip here',
                        onTap: () => _plan(page),
                      ),
                    ],
                    const SizedBox(width: 8),
                    HueRoundButton(
                      icon: Icons.ios_share_rounded,
                      label: 'Share',
                      onTap: () => _share(page),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Opacity(
                  opacity: (1 - pulled * 2).clamp(0.0, 1.0),
                  child: Row(
                    children: [
                      if (page.isState) ...[
                        StateShape(page.id, size: 40),
                        const SizedBox(width: 10),
                      ] else if (flag.isNotEmpty) ...[
                        ExcludeSemantics(
                          child: Text(
                            flag,
                            textScaler: TextScaler.noScaling,
                            style: const TextStyle(fontSize: 26),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(page.name, style: Hue.display(28)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      _Stack(page),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  void _plan(GuidePage page) => context.push(
    page.isCountry
        ? '/trips/new?to=${Uri.encodeQueryComponent(page.name)}'
        : '/trips/new?wish=${Uri.encodeQueryComponent('A trip to ${page.fullName}${_month > 0 ? ' in ${monthsOfYear[_month - 1]}' : ''}')}',
  );

  void _share(GuidePage page) {
    final line = [
      '${page.fullName}${page.tagline.isEmpty ? '' : ': ${page.tagline}'}.',
      if (page.best.isNotEmpty) 'Best months: ${page.best}.',
      'Found on Travelhues, ${AppEnv.webBaseUrl}',
    ].join(' ');
    SharePlus.instance.share(ShareParams(text: line)).ignore();
  }

  Widget _body(GuidePage page, ScrollController scroll, double end) {
    _scroll = scroll;
    final tabs = _tabs(page);
    final parts = switch (page.kind) {
      GuideKind.country => _country(page),
      GuideKind.state => _state(page),
      GuideKind.place => _place(page),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Hue.ground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [BoxShadow(color: Color(0x1A12232A), blurRadius: 18)],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: CustomScrollView(
          controller: scroll,
          slivers: [
            SliverPersistentHeader(
              pinned: true,
              delegate: _TabBar(tabs: tabs, at: _tab, onTap: _open),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(20, 14, 20, end),
              sliver: SliverList.separated(
                // A new list for each tab, so nothing of the last one stays.
                key: ValueKey(_tab),
                itemCount: parts.length + 1,
                separatorBuilder: (_, _) => const SizedBox(height: 30),
                itemBuilder: (_, i) => i < parts.length
                    ? parts[i]
                    : page.sources.isEmpty
                    ? const SizedBox.shrink()
                    : GuideSources(page.sources, at: page.checkedOn),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- A place ----

  Widget _near(GuidePage p, String want) {
    final trip = ForTrip.of(context);
    if (want == 'stay' && trip != null) {
      // No other hotels for someone who has booked theirs.
      final plan = ref.watch(planProvider(trip.planId)).asData?.value;
      if (plan != null && openNights(plan, place: trip.town).isEmpty) {
        return const SizedBox.shrink();
      }
    }
    return NearbyRail(
      ask: NearbyAsk(want: want, destination: p.country, place: p.name),
      surface: 'place-page-$want',
      tripId: trip?.planId ?? '',
      onAdd: trip == null
          ? null
          : (found) => want == 'stay'
                ? addStay(
                    context,
                    ref,
                    trip.planId,
                    found,
                    place: trip.town,
                    day: trip.day,
                  )
                : addToDay(
                    context,
                    ref,
                    trip.planId,
                    name: found.name,
                    place: trip.town,
                    suggest: trip.day,
                    body: (day) => {
                      ...nearbyItemBody(day, found),
                      if (want == 'eat') 'kind': 'Food',
                    },
                  ),
    );
  }

  List<Widget> _place(GuidePage p) => switch (_tab) {
    'see' => [
      if (p.sights.isNotEmpty)
        _sights(p, 'What to see', 'Tap one for photos, hours and reviews'),
      if (p.activities.isNotEmpty) _activities(p, big: true),
      if (p.trending.isNotEmpty) TrendingRail(p),
      _near(p, 'do'),
    ],
    'food' => [
      if (p.food.isNotEmpty) _food(p, big: true),
      if (p.eatAt.isNotEmpty)
        CardRail(
          big: true,
          head: const PageHead(
            icon: Icons.storefront_outlined,
            title: 'Where to eat',
          ),
          children: spotCards(context, p, p.eatAt, 'Food', big: true),
        ),
      _near(p, 'eat'),
    ],
    'stay' => [if (p.areas.isNotEmpty) _areas(p, big: true), _near(p, 'stay')],
    'around' => [
      if (p.ease.isNotEmpty)
        GuideEase(level: p.ease, text: p.easeText, source: p.easeSource),
      ...linesPart('In ${p.whereOf('around')}', p.around),
      ...linesPart('Getting there', p.arriving),
      if (p.ease.isEmpty && p.around.isEmpty && p.arriving.isEmpty)
        const _Nothing(),
    ],
    'tips' => _tips(p),
    _ => _placeOverview(p),
  };

  // Each part as cards to swipe: a few on the overview, all of them, larger,
  // in the tab.

  CardRail _sights(GuidePage p, String title, String sub, {bool few = false}) =>
      CardRail(
        big: !few,
        head: PageHead(
          icon: Icons.photo_camera_outlined,
          warm: true,
          title: title,
          sub: sub,
          all: 'All ${p.sights.length}',
          onAll: few ? () => _open('see') : null,
        ),
        children: spotCards(
          context,
          p,
          few ? p.sights.take(8) : p.sights,
          'Sight',
          big: !few,
        ),
      );

  CardRail _activities(GuidePage p, {bool big = false}) => CardRail(
    big: big,
    head: PageHead(
      icon: Icons.confirmation_number_outlined,
      warm: true,
      title: big ? 'Things to do' : 'Worth booking',
      sub: 'Tours and tickets with our partners',
      all: 'All ${p.activities.length}',
      onAll: big ? null : () => _open('see'),
    ),
    children: spotCards(
      context,
      p,
      big ? p.activities : p.activities.take(8),
      'Activity',
      big: big,
    ),
  );

  CardRail _food(GuidePage p, {bool big = false}) => CardRail(
    big: big,
    head: PageHead(
      icon: Icons.restaurant_rounded,
      title: 'Food to try',
      sub: 'What ${p.whereOf('food')} is known for',
      all: 'All ${p.food.length}',
      onAll: big ? null : () => _open('food'),
    ),
    children: dishCards(
      context,
      p,
      big ? p.food : p.food.take(8).toList(),
      big: big,
    ),
  );

  CardRail _areas(GuidePage p, {bool big = false}) => CardRail(
    big: big,
    head: PageHead(
      icon: Icons.map_outlined,
      title: big ? 'Where to stay' : 'Where to be',
      sub: 'Parts of town, and who they suit',
      all: 'All ${p.areas.length}',
      onAll: big ? null : () => _open('stay'),
    ),
    children: [
      for (final a in p.areas)
        PhotoCard(
          ask: spotAsk(p, a, 'Sight'),
          art: p.cover,
          name: a.name,
          over: a.goodFor,
          text: a.text,
          big: big,
          onTap: () => openLine(
            context,
            p,
            GuideLine(
              title: a.name,
              when: a.goodFor,
              text: a.text,
              source: a.source,
            ),
          ),
        ),
    ],
  );

  CardRail _lines(
    GuidePage p,
    List<GuideLine> lines, {
    required IconData icon,
    required String title,
    String sub = '',
    String tab = '',
    bool warm = false,
  }) => CardRail(
    big: tab.isEmpty,
    head: PageHead(
      icon: icon,
      warm: warm,
      title: title,
      sub: sub,
      all: 'All ${lines.length}',
      onAll: tab.isEmpty ? null : () => _open(tab),
    ),
    children: lineCards(context, p, lines, icon: icon, big: tab.isEmpty),
  );

  Widget _best(GuidePage p) => GuidePart('Best months', [
    HueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MonthBar(levels: p.months, best: p.best),
          if (p.bestText.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(p.bestText, style: Hue.body(14, height: 1.5)),
            GuideFrom(p.bestSource),
          ],
        ],
      ),
    ),
  ]);

  // ---- A state of India ----

  List<Widget> _state(GuidePage p) => switch (_tab) {
    'see' => [
      _sights(p, 'Places to visit', 'Tap one for photos, hours and reviews'),
      _near(p, 'do'),
      _near(p, 'stay'),
    ],
    'food' => [_food(p, big: true), _near(p, 'eat')],
    'culture' => [
      if (p.festivals.isNotEmpty)
        _lines(
          p,
          p.festivals,
          icon: Icons.celebration_outlined,
          title: 'Festivals',
          sub: 'Dates move each year. Check before you book',
          warm: true,
        ),
      if (p.arts.isNotEmpty)
        _lines(
          p,
          p.arts,
          icon: Icons.palette_outlined,
          title: 'Dance, music and crafts',
        ),
    ],
    'history' => [
      if (p.history.isNotEmpty) GuidePart('History in short', [_Past(page: p)]),
    ],
    _ => [
      _Intro(page: p),
      if (p.permit case final permit?)
        GuidePart('Before you go', [
          GuideLines([permit], icon: Icons.badge_outlined),
        ]),
      _sights(
        p,
        'Places to visit',
        '${p.sights.length} to start with',
        few: true,
      ),
      _food(p),
      if (p.festivals.isNotEmpty)
        _lines(
          p,
          p.festivals,
          icon: Icons.celebration_outlined,
          title: 'Festivals',
          sub: 'Worth planning a trip around',
          tab: 'culture',
          warm: true,
        ),
      if (p.arts.isNotEmpty)
        _lines(
          p,
          p.arts,
          icon: Icons.palette_outlined,
          title: 'Dance, music and crafts',
          sub: 'What ${p.name} makes and performs',
          tab: 'culture',
        ),
      if (p.months.isNotEmpty) _best(p),
      if (p.history.isNotEmpty)
        PageHead(
          icon: Icons.account_balance_outlined,
          title: 'History in short',
          sub: p.history.first.title,
          all: 'Read',
          onAll: () => _open('history'),
        ),
    ],
  };

  List<Widget> _placeOverview(GuidePage p) => [
    if (!p.full) NotWritten(p),
    if (p.sights.isNotEmpty)
      _sights(
        p,
        'The best of ${p.name}',
        'What most people come to see',
        few: true,
      ),
    _Intro(page: p),
    if (p.trending.isNotEmpty) TrendingRail(p),
    if (p.food.isNotEmpty) _food(p),
    if (p.months.isNotEmpty) ...[
      _best(p),
      Text(
        'From the usual rain and warmth of each month, not from prices or crowds.',
        style: Hue.body(12, color: Hue.muted, height: 1.5),
      ),
    ],
    if (p.seasons.isNotEmpty) _season(p),
    if (p.areas.isNotEmpty) _areas(p),
    if (p.activities.isNotEmpty) _activities(p) else _near(p, 'do'),
    if (p.sights.isEmpty) _near(p, 'eat'),
  ];

  /// What a month there is like, one at a time.
  Widget _season(GuidePage p) {
    final shown =
        p.seasons.where((s) => s.month == _month).firstOrNull ??
        p.seasons.first;
    final name = monthsOfYear[shown.month - 1];
    return GuidePart('Going in $name?', [
      if (p.seasons.length > 1)
        Wrap(
          spacing: 8,
          children: [
            for (final s in p.seasons)
              HueChip(
                monthsOfYear[s.month - 1],
                selected: s == shown,
                onTap: () => setState(() => _month = s.month),
              ),
          ],
        ),
      if (shown.why.isNotEmpty) GuideLines(shown.why),
      if (shown.festivals.isNotEmpty)
        CardRail(
          head: PageHead(
            icon: Icons.celebration_outlined,
            warm: true,
            title: 'What is on in $name',
          ),
          children: lineCards(
            context,
            p,
            shown.festivals,
            icon: Icons.celebration_outlined,
          ),
        ),
    ]);
  }

  String _wide(String title, GuidePage p, String part) =>
      p.wideParts.contains(part) ? '$title in ${p.wide}' : title;

  List<Widget> _tips(GuidePage p) {
    final parts = [
      ...linesPart(_wide('Good to know', p, 'know'), p.know),
      ...linesPart(_wide('Tips from travellers', p, 'tips'), p.tips),
      ...linesPart(
        'Scam alerts',
        p.scams,
        icon: Icons.report_gmailerrorred_rounded,
      ),
      ...linesPart('Stay safe', p.safety, icon: Icons.shield_outlined),
    ];
    return parts.isEmpty ? const [_Nothing()] : parts;
  }

  // ---- A country ----

  void _to(PlaceCard c) => context.push(
    ForTrip.keep(context, '/place/${Uri.encodeComponent(c.id)}'),
  );

  PlaceAsk _askOf(PlaceCard c) =>
      PlaceAsk(name: c.name, place: c.name, destination: c.country);

  PhotoCard _placeCard(GuidePage p, PlaceCard c, {bool big = false}) =>
      PhotoCard(
        big: big,
        ask: _askOf(c),
        art: p.cover,
        name: c.name,
        over: c.best.isEmpty ? '' : 'Best ${c.best}',
        text: c.tagline,
        dot: sightColor,
        onTap: () => _to(c),
      );

  List<Widget> _country(GuidePage p) => switch (_tab) {
    'places' => [
      CardRail(
        big: true,
        head: PageHead(
          icon: Icons.location_city_rounded,
          title: 'Places in ${p.name}',
          sub: 'Each has its own page',
        ),
        children: [for (final c in p.places) _placeCard(p, c, big: true)],
      ),
      if (p.areas.isNotEmpty) _regions(p),
    ],
    'around' => linesPart('Getting around ${p.name}', p.around),
    'food' => [if (p.food.isNotEmpty) _food(p, big: true)],
    'tips' => _tips(p),
    _ => [
      if (p.places.isNotEmpty)
        CardRail(
          head: PageHead(
            icon: Icons.photo_camera_outlined,
            warm: true,
            title: 'The best of ${p.name}',
            sub: 'Where most trips go',
            all: 'All ${p.places.length}',
            onAll: () => _open('places'),
          ),
          children: [for (final c in p.places.take(8)) _placeCard(p, c)],
        ),
      if (p.months.isNotEmpty)
        GuidePart('When to go', [
          HueCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MonthBar(levels: p.months, best: p.best),
                if (p.bestText.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(p.bestText, style: Hue.body(14, height: 1.5)),
                  GuideFrom(p.bestSource),
                ],
              ],
            ),
          ),
        ]),
      _Intro(page: p),
      if (p.areas.isNotEmpty) _regions(p),
      if (p.food.isNotEmpty) _food(p),
    ],
  };

  CardRail _regions(GuidePage p) => CardRail(
    head: const PageHead(
      icon: Icons.map_outlined,
      title: 'Where you want to go',
      sub: 'Regions, and who they suit',
    ),
    children: [
      for (final a in p.areas)
        PhotoCard(
          ask: PlaceAsk(name: a.name, place: '', destination: p.country),
          art: p.cover,
          name: a.name,
          over: a.goodFor,
          text: a.text,
          onTap: () => openLine(
            context,
            p,
            GuideLine(
              title: a.name,
              when: a.goodFor,
              text: a.text,
              source: a.source,
            ),
          ),
        ),
    ],
  );
}

/// What happened, one after the other.
class _Past extends StatelessWidget {
  const _Past({required this.page});
  final GuidePage page;

  @override
  Widget build(BuildContext context) => HueCard(
    child: Column(
      children: [
        for (final (i, h) in page.history.indexed)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 14,
                  child: Column(
                    children: [
                      const SizedBox(height: 5),
                      const KindDot(Hue.brand, size: 10),
                      if (i < page.history.length - 1)
                        Expanded(
                          child: Container(
                            width: 2,
                            margin: const EdgeInsets.only(top: 5),
                            color: Hue.line,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (h.when.isNotEmpty)
                          Text(
                            h.when,
                            style: Hue.body(
                              12,
                              weight: FontWeight.w700,
                              color: Hue.green,
                            ),
                          ),
                        Text(
                          h.title,
                          style: Hue.body(
                            15,
                            weight: FontWeight.w700,
                            height: 1.4,
                          ),
                        ),
                        if (h.photo != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: SizedBox(
                                height: 150,
                                child: PagePhoto(null, photo: h.photo),
                              ),
                            ),
                          ),
                        Text(
                          h.text,
                          style: Hue.body(14, color: Hue.ink2, height: 1.5),
                        ),
                        GuideFrom(h.source),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Back to the page of the country.
class _CountryPill extends StatelessWidget {
  const _CountryPill({required this.page, required this.flag});
  final GuidePage page;
  final String flag;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Material(
      color: Hue.white,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: page.isState
            ? () => context.push('/india')
            : page.countryId.isEmpty
            ? null
            : () => context.push(
                page.countryId.startsWith('state:')
                    ? '/state/${page.countryId.substring(6)}'
                    : '/country/${page.countryId}',
              ),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              page.country,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Hue.body(14, weight: FontWeight.w700),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Three small photos, a little askew.
class _Stack extends StatelessWidget {
  const _Stack(this.page);
  final GuidePage page;

  @override
  Widget build(BuildContext context) {
    final asks = <(PlaceAsk, PlacePhoto?)>[
      if (page.isCountry)
        for (final c in page.places.take(3))
          (PlaceAsk(name: c.name, place: c.name, destination: c.country), null)
      else
        for (final s in page.sights.take(3))
          (spotAsk(page, s, 'Sight'), s.photo),
    ];
    if (asks.length < 3) return const SizedBox.shrink();
    return ExcludeSemantics(
      child: SizedBox(
        width: 116,
        height: 54,
        child: Stack(
          children: [
            for (final (i, (ask, photo)) in asks.indexed)
              Positioned(
                left: 32.0 * i,
                child: Transform.rotate(
                  angle: const [-0.09, 0.06, -0.03][i],
                  child: Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: Hue.sand,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white, width: 2.5),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: PagePhoto(
                      ask,
                      art: page.cover,
                      photo: photo,
                      credit: false,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The map behind, with a dot for everything we know the spot of.
class _PageMap extends ConsumerWidget {
  const _PageMap({
    required this.page,
    required this.spots,
    required this.active,
    required this.onPick,
    required this.padding,
  });
  final GuidePage page;
  final List<MapSpot> spots;
  final String active;
  final ValueChanged<String> onPick;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) => RouteMap(
    connected: false,
    live: true,
    globe: 'place ${page.kind.name} ${page.id}',
    you: ref.watch(whereProvider) != null,
    padding: padding,
    active: active,
    points: spots.isNotEmpty
        ? [for (final s in spots) s.point]
        : [
            if (page.lat != null && page.lng != null)
              RouteMapPoint(
                id: '',
                lat: page.lat!,
                lng: page.lng!,
                label: page.name,
                area: true,
              ),
          ],
    onSelect: (id) {
      if (id.isNotEmpty) onPick(id);
    },
  );
}

/// What it is in a sentence or two, with the days and the money it takes.
class _Intro extends StatelessWidget {
  const _Intro({required this.page});
  final GuidePage page;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (page.intro.isNotEmpty)
        Text(page.intro, style: Hue.body(16, height: 1.55)),
      if (page.days.isNotEmpty || page.perDay > 0 || page.isState) ...[
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (page.days.isNotEmpty)
              GuideFact(Icons.calendar_today_outlined, page.days),
            if (page.capital.isNotEmpty)
              GuideFact(Icons.location_city_rounded, page.capital),
            if (page.languages.isNotEmpty)
              GuideFact(Icons.translate_rounded, page.languages),
            if (page.perDay > 0)
              GuideFact(
                Icons.payments_outlined,
                'From about ${formatInr(page.perDay)} a day',
              ),
          ],
        ),
      ],
      if (page.daysText.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text(page.daysText, style: Hue.body(14, color: Hue.ink2, height: 1.5)),
      ],
      if (page.perDay > 0) ...[
        const SizedBox(height: 6),
        Text(
          'Our rough guide${page.isCountry ? '' : ' for ${page.country}'}: one person on a budget sharing a room, without flights and visas.',
          style: Hue.body(12, color: Hue.muted, height: 1.5),
        ),
      ],
    ],
  );
}

class _Nothing extends StatelessWidget {
  const _Nothing();

  @override
  Widget build(BuildContext context) => Text(
    'We have not looked into this yet. Ask Niya below, she knows a fair bit.',
    style: Hue.body(14, color: Hue.muted, height: 1.5),
  );
}

/// The way back to the map, and Niya.
class _Bottom extends StatelessWidget {
  const _Bottom({
    required this.page,
    required this.pulled,
    required this.onMap,
  });
  final GuidePage page;
  final ValueNotifier<double> pulled;
  final VoidCallback onMap;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      ValueListenableBuilder(
        valueListenable: pulled,
        builder: (context, up, child) => IgnorePointer(
          ignoring: up < 0.5,
          child: AnimatedOpacity(
            opacity: up < 0.5 ? 0 : 1,
            duration: HueMotion.of(context),
            child: child,
          ),
        ),
        child: Material(
          color: Hue.panel,
          shape: const StadiumBorder(
            side: BorderSide(color: Colors.white, width: 2),
          ),
          elevation: 3,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onMap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.map_outlined, size: 20, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(
                    'Map',
                    style: Hue.body(
                      14,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Material(
          color: Hue.white,
          shape: StadiumBorder(side: BorderSide(color: Hue.line)),
          elevation: 3,
          shadowColor: const Color(0x5512232A),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => showAskPlace(context, page),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
              child: Row(
                children: [
                  const NiyaMark(size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: 'Ask Niya',
                        style: Hue.body(15, weight: FontWeight.w700),
                        children: [
                          TextSpan(
                            text: ' about ${page.name}',
                            style: Hue.body(15, color: Hue.muted),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Hue.mint,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.arrow_upward_rounded,
                      size: 20,
                      color: Hue.green,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

/// Pictures for the parts of a page; the open one says its name.
class _TabBar extends SliverPersistentHeaderDelegate {
  const _TabBar({required this.tabs, required this.at, required this.onTap});
  final List<_Tab> tabs;
  final String at;
  final ValueChanged<String> onTap;

  static const _height = 82.0;

  @override
  double get minExtent => _height;
  @override
  double get maxExtent => _height;
  @override
  bool shouldRebuild(_TabBar old) =>
      old.at != at || old.tabs.length != tabs.length;

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) => Container(
    color: Hue.ground,
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: Column(
      children: [
        Container(
          width: 40,
          height: 4,
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: Hue.line,
            borderRadius: BorderRadius.circular(9),
          ),
        ),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Hue.hair,
              borderRadius: BorderRadius.circular(20),
            ),
            child: LayoutBuilder(
              builder: (context, box) => Row(
                children: [
                  for (final t in tabs)
                    if (t.id == at)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          // The others keep room for a finger.
                          maxWidth: box.maxWidth - 34 * (tabs.length - 1),
                        ),
                        child: _button(context, t, true),
                      )
                    else
                      Expanded(child: _button(context, t, false)),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _button(BuildContext context, _Tab t, bool on) => Semantics(
    button: true,
    selected: on,
    label: t.label,
    excludeSemantics: true,
    onTap: () => onTap(t.id),
    child: Tooltip(
      message: t.label,
      excludeFromSemantics: true,
      child: Material(
        color: on ? Hue.lifted : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => onTap(t.id),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: on ? 12 : 0),
            child: Row(
              mainAxisSize: on ? MainAxisSize.min : MainAxisSize.max,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(t.icon, size: 22, color: on ? (Hue.dark ? Hue.ink : Hue.link) : Hue.muted),
                if (on) ...[
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      t.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textScaler: MediaQuery.textScalerOf(context)
                          .clamp(maxScaleFactor: 1.15),
                      style: Hue.body(13, weight: FontWeight.w700),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
