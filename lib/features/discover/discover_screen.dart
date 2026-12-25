import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/content_repository.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/models/person.dart';
import '../../shared/where.dart';
import '../account/account_kit.dart';
import '../india/india_models.dart';
import '../india/india_parts.dart';
import '../india/india_shapes.dart';
import '../places/place_page_models.dart';
import '../places/place_parts.dart';
import '../planner/creator_card.dart';
import '../planner/month_guides_rail.dart';
import '../planner/planner_models.dart';
import '../planner/planner_repository.dart';
import '../planner/planner_widgets.dart';
import '../planner/traveler_tabs.dart' show openTemplate;
import '../planner/trip_reels.dart' show tripReelsProvider;
import 'smart_search.dart';
import 'watch_block.dart';

/// Every country and place with a page.
final guideListProvider = FutureProvider<GuideList>(
  (ref) => ref.watch(plannerRepositoryProvider).guideList(),
);

/// Creators, all of them or by a word.
final discoverCreatorsProvider = FutureProvider.autoDispose
    .family<List<CreatorListItem>, String>(
      (ref, q) async =>
          (await ref
                  .watch(contentRepositoryProvider)
                  .loadCreators(q: q, limit: 24))
              .items,
    );

const _tabs = ['Places', 'Trips', 'Creators'];
const _regions = [
  'North', 'West', 'Central', 'South', 'East', 'Northeast', 'Islands', //
];

/// Where to go, whose trip to take, and who to ask. One search for all three.
class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({
    super.key,
    this.tab = '',
    this.source = '',
    this.country = '',
    this.query = '',
  });

  /// Places, Trips or Creators.
  final String tab;

  /// Opens the trips: `Creators` or `TravelHues`.
  final String source;

  /// Opens the trips to a country.
  final String country;
  final String query;

  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  late var _tab = _asked;
  late var _source = _askedSource;
  late var _country = widget.country;
  late var _q = widget.query.trim();
  late final _search = TextEditingController(text: _q);
  var _mood = 'All';
  Timer? _typing;

  String get _asked => _tabs.contains(widget.tab)
      ? widget.tab
      : _askedSource != 'All' || widget.country.isNotEmpty
      ? 'Trips'
      : 'Places';

  String get _askedSource =>
      const ['TravelHues', 'Creators'].contains(widget.source)
      ? widget.source
      : 'All';

  /// The tab stays alive, so a link into it comes in here.
  @override
  void didUpdateWidget(covariant DiscoverScreen old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query && widget.query.trim().isNotEmpty) {
      _q = _search.text = widget.query.trim();
    }
    if (old.tab == widget.tab &&
        old.source == widget.source &&
        old.country == widget.country) {
      return;
    }
    // Only what the link says: back on the plain page, their choice stays.
    if (widget.tab.isEmpty && widget.source.isEmpty && widget.country.isEmpty) {
      return;
    }
    _tab = _asked;
    _source = _askedSource;
    _country = widget.country;
    if (widget.query.trim().isEmpty) {
      _q = '';
      _search.clear();
    }
  }

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _find(String text) {
    _typing?.cancel();
    if (text.trim() != _q) setState(() => _q = text.trim());
  }

  @override
  Widget build(BuildContext context) => HuePage(
    title: 'Discover',
    gap: 28,
    onRefresh: () async {
      ref.invalidate(tripReelsProvider);
      ref.invalidate(guideListProvider);
      ref.invalidate(indiaStatesProvider);
      ref.invalidate(monthGuidesProvider);
      ref.invalidate(catalogProvider);
      ref.invalidate(discoverCreatorsProvider);
    },
    tab: _q.isEmpty ? _tab : 'search',
    children: [
      // One look, then what they came to do.
      Column(
        key: const ValueKey('top'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onChanged: (v) {
              _typing?.cancel();
              _typing = Timer(
                const Duration(milliseconds: 350),
                () => _find(v),
              );
            },
            onSubmitted: _find,
            style: Hue.body(15),
            decoration: InputDecoration(
              hintText: 'Try \u201Cquiet beaches\u201D or a name',
              hintStyle: Hue.body(15, color: Hue.muted),
              prefixIcon: Icon(Icons.search_rounded, color: Hue.link),
              suffixIcon: _q.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _search.clear();
                        _find('');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
              filled: true,
              fillColor: Hue.white,
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              border: _round(Hue.line),
              enabledBorder: _round(Hue.line),
              focusedBorder: _round(Hue.brand),
            ),
          ),
          if (_q.isEmpty) ...[
            const SizedBox(height: 14),
            HueSegment(
              options: _tabs,
              value: _tab,
              onChanged: (v) => setState(() => _tab = v),
            ),
          ],
        ],
      ),
      if (_q.isNotEmpty)
        _Found(key: ValueKey('found $_q'), q: _q)
      else
        ...switch (_tab) {
          'Trips' => _trips(),
          'Creators' => _creators(),
          _ => [..._watch(), ..._places()],
        },
    ],
  );

  OutlineInputBorder _round(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(999),
    borderSide: BorderSide(color: color),
  );

  /// Creators' videos, of [country] once they chose one.
  List<Widget> _watch([String country = '']) {
    final reels =
        ref.watch(tripReelsProvider(country)).asData?.value ?? const [];
    return [
      if (reels.isNotEmpty)
        WatchBlock(
          key: ValueKey('watch $country'),
          reels: reels,
          country: country,
        ),
    ];
  }

  // ── Places ──

  List<Widget> _places() {
    final states = ref.watch(indiaStatesProvider);
    final guides = ref.watch(guideListProvider);
    final month = ref.watch(monthGuidesProvider).asData?.value;
    final list = guides.asData?.value ?? const GuideList();
    final india = states.asData?.value ?? const [];
    if (india.isEmpty && list.towns.isEmpty) {
      if (states.isLoading || guides.isLoading) {
        return const [HueLoading(height: 300), HueLoading(height: 220)];
      }
      if (states.hasError || guides.hasError) {
        return [
          HueError(
            error: states.error ?? guides.error!,
            onRetry: () {
              ref.invalidate(indiaStatesProvider);
              ref.invalidate(guideListProvider);
            },
          ),
        ];
      }
    }
    return [
      if (india.isNotEmpty) _India(key: const ValueKey('india'), states: india),
      if (month != null && month.guides.isNotEmpty)
        MonthGuidesRail(key: const ValueKey('month'), month: month),
      if (list.countries.isNotEmpty)
        _Countries(key: const ValueKey('countries'), list.countries),
      if (list.towns.isNotEmpty)
        _Towns(key: const ValueKey('towns'), list.towns),
    ];
  }

  // ── Trips ──

  List<Widget> _trips() {
    final trips = ref.watch(
      catalogProvider((
        country: _country,
        source: _source,
        mood: _mood == 'All' ? '' : _mood,
        q: '',
      )),
    );
    return [
      Column(
        key: const ValueKey('which'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Chips(
            const ['All', 'Beaches', 'Food', 'Culture', 'Mountains'],
            value: _mood,
            onPick: (m) => setState(() => _mood = m),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (value, name) in const [
                ('All', 'By anyone'),
                ('Creators', 'By creators'),
                ('TravelHues', 'By TravelHues'),
              ])
                _Small(
                  name,
                  on: _source == value,
                  onTap: () => setState(() => _source = value),
                ),
              if (_country.isNotEmpty)
                _Small(
                  'Only $_country',
                  on: true,
                  icon: Icons.close_rounded,
                  onTap: () => setState(() => _country = ''),
                ),
            ],
          ),
        ],
      ),
      if (_country.isNotEmpty) ..._watch(_country),
      ...trips.when(
        skipLoadingOnReload: true,
        loading: () => const [HueLoading(height: 250), HueLoading(height: 250)],
        error: (e, _) => [
          HueError(error: e, onRetry: () => ref.invalidate(catalogProvider)),
        ],
        data: (list) => list.isEmpty
            ? [
                _Nothing(
                  title: 'No trips like that yet',
                  sub: 'Try another mood, or plan your own.',
                  onPlan: () => context.push('/trips/new'),
                ),
              ]
            : [
                for (final t in list)
                  TripListCard(
                    key: ValueKey(t.id),
                    trip: t,
                    onTap: () => openTemplate(context, t),
                  ),
              ],
      ),
      HueGroup(
        children: [
          HueRow(
            icon: Icons.play_circle_outline_rounded,
            title: 'Short videos',
            sub: 'See places through creators\u2019 eyes',
            onTap: () => context.push('/hues'),
          ),
        ],
      ),
    ];
  }

  // ── Creators ──

  List<Widget> _creators() => [
    Text(
      'They have been there. Take one of their trips, ask them a question, or have them plan yours.',
      style: Hue.body(14, color: Hue.ink2, height: 1.45),
    ),
    ...ref
        .watch(discoverCreatorsProvider(''))
        .when(
          loading: () => const [
            HueLoading(height: 270),
            HueLoading(height: 270),
          ],
          error: (e, _) => [
            HueError(
              error: e,
              onRetry: () => ref.invalidate(discoverCreatorsProvider),
            ),
          ],
          data: (list) => [
            if (list.isEmpty)
              Text('No creators yet.', style: Hue.body(15, color: Hue.muted)),
            for (final c in list)
              CreatorCard(
                key: ValueKey(c.username),
                creator: c,
                width: null,
                onTap: () => context.push('/u/${c.username}'),
              ),
          ],
        ),
  ];
}

/// Chips in one row to swipe.
class _Chips extends StatelessWidget {
  const _Chips(this.options, {required this.value, required this.onPick});
  final List<String> options;
  final String value;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    clipBehavior: Clip.none,
    child: Row(
      children: [
        for (final (i, o) in options.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          HueChip(o, selected: value == o, onTap: () => onPick(o)),
        ],
      ],
    ),
  );
}

/// The second, quieter choice of a page: words with a line under the one that
/// is on.
class _Small extends StatelessWidget {
  const _Small(this.name, {required this.on, required this.onTap, this.icon});
  final String name;
  final bool on;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              name,
              style: Hue.body(
                14,
                weight: on ? FontWeight.w700 : FontWeight.w500,
                color: on ? Hue.link : Hue.muted,
              ),
            ),
            if (icon != null) ...[
              const SizedBox(width: 4),
              Icon(icon, size: 16, color: Hue.link),
            ],
          ],
        ),
      ),
    ),
  );
}

/// The states of India: the ones for now or close by, or a region.
class _India extends ConsumerStatefulWidget {
  const _India({super.key, required this.states});
  final List<IndiaState> states;

  @override
  ConsumerState<_India> createState() => _IndiaState();
}

class _IndiaState extends ConsumerState<_India> {
  var _region = '';

  @override
  Widget build(BuildContext context) {
    final where = ref.watch(whereProvider);
    final mine = ref.watch(myStateProvider)?.id;
    final first = where == null ? 'For now' : 'Near you';
    final region = _region.isEmpty ? first : _region;
    final shown = _region.isEmpty
        ? statesFirst(widget.states, where, mine).take(12).toList()
        : [
            for (final s in widget.states)
              if (s.region == _region) s,
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HueSectionHeader(
          'Explore India',
          action: 'On the map',
          onAction: () => context.push('/india'),
        ),
        const SizedBox(height: 12),
        _Chips(
          [
            first,
            for (final r in _regions)
              if (widget.states.any((s) => s.region == r)) r,
          ],
          value: region,
          onPick: (r) => setState(() => _region = r == first ? '' : r),
        ),
        const SizedBox(height: 14),
        HueRail(
          // From the start again for another region.
          key: ValueKey(region),
          height: stateCardHeight(context),
          children: [for (final s in shown) StateCard(s, here: s.id == mine)],
        ),
        const SizedBox(height: 16),
        if (where == null) const NearMeCard() else const NearMeRail(),
      ],
    );
  }
}

class _Countries extends StatelessWidget {
  const _Countries(this.countries, {super.key});
  final List<GuideCountry> countries;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const HueSectionHeader('Countries'),
      const SizedBox(height: 12),
      HueRail(
        height: photoCardHeight(context),
        children: [
          for (final c in countries)
            PhotoCard(
              name: c.name,
              text: c.tagline,
              art: c.cover,
              onTap: () => context.push('/country/${c.id}'),
            ),
        ],
      ),
    ],
  );
}

class _Towns extends StatefulWidget {
  const _Towns(this.towns, {super.key});
  final List<GuideTown> towns;

  @override
  State<_Towns> createState() => _TownsState();
}

class _TownsState extends State<_Towns> {
  var _pick = 'All';

  @override
  Widget build(BuildContext context) {
    final lands = {
      if (widget.towns.any((t) => t.land == 'India')) 'India',
      for (final t in widget.towns) t.land,
    };
    final shown = [
      for (final t in widget.towns)
        if (_pick == 'All' || (_pick == 'Beaches' ? t.beach : t.land == _pick))
          t,
    ];
    // The ones we wrote about in full first; the order stays otherwise.
    final sorted = [
      ...shown.where((t) => t.full),
      ...shown.where((t) => !t.full),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const HueSectionHeader('Cities, islands and hills'),
        const SizedBox(height: 12),
        _Chips(
          ['All', 'Beaches', ...lands],
          value: _pick,
          onPick: (v) => setState(() => _pick = v),
        ),
        const SizedBox(height: 14),
        HueRail(
          key: ValueKey(_pick),
          height: photoCardHeight(context),
          children: [for (final t in sorted) TownCard(t)],
        ),
      ],
    );
  }
}

class _Nothing extends StatelessWidget {
  const _Nothing({
    required this.title,
    required this.sub,
    required this.onPlan,
  });
  final String title;
  final String sub;
  final VoidCallback onPlan;

  @override
  Widget build(BuildContext context) => HueCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Hue.body(16, weight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(sub, style: Hue.body(14, color: Hue.muted)),
        const SizedBox(height: 14),
        HueButton(
          'Plan my own trip',
          secondary: true,
          expand: false,
          onPressed: onPlan,
        ),
      ],
    ),
  );
}

/// Names that start with [q] first, then names with it anywhere.
List<T> _named<T>(Iterable<T> all, String q, String Function(T) name) {
  final word = q.toLowerCase();
  final hits = all.where((x) => name(x).toLowerCase().contains(word)).toList();
  bool first(T x) => name(x).toLowerCase().startsWith(word);
  return [...hits.where(first), ...hits.where((x) => !first(x))];
}

/// What their words find: names first, then places and trips that fit.
class _Found extends ConsumerWidget {
  const _Found({super.key, required this.q});
  final String q;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final states = ref.watch(indiaStatesProvider);
    final guides = ref.watch(guideListProvider);
    final sights = ref.watch(indiaPlacesProvider);
    final trips = ref.watch(
      catalogProvider((country: '', source: 'All', mood: '', q: q)),
    );
    final creators = ref.watch(discoverCreatorsProvider(q));
    final smart = ref.watch(smartSearchProvider(q));
    final list = guides.asData?.value ?? const GuideList();
    final places = [
      for (final s in _named(
        states.asData?.value ?? const <IndiaState>[],
        q,
        (s) => s.name,
      ))
        HueRow(
          icon: Icons.map_outlined,
          title: s.name,
          sub: s.culture,
          onTap: () => context.push('/state/${s.id}'),
        ),
      for (final c in _named(list.countries, q, (c) => c.name))
        HueRow(
          icon: Icons.public_rounded,
          title: c.name,
          sub: c.tagline,
          onTap: () => context.push('/country/${c.id}'),
        ),
      for (final t in _named(list.towns, q, (t) => t.name))
        HueRow(
          icon: Icons.location_city_rounded,
          title: t.name,
          sub: t.country,
          onTap: () => context.push('/place/${t.id}'),
        ),
      for (final p in _named(
        sights.asData?.value ?? const <IndiaPlace>[],
        q,
        (p) => p.spot.name,
      ))
        HueRow(
          icon: Icons.place_outlined,
          title: p.spot.name,
          sub: p.state,
          onTap: () => openIndiaPlace(context, p),
        ),
    ].take(8).toList();
    final finds = smart.asData?.value ?? const SmartFinds();
    // Not a second time: those are already listed by name.
    final named = {for (final row in places) row.title};
    final fits = [
      for (final p in finds.places)
        if (!named.contains(p.name)) p,
    ];
    final byName = trips.asData?.value ?? const <TripCard>[];
    final trip = [
      ...byName,
      for (final t in finds.trips)
        if (byName.every((x) => x.id != t.id)) t,
    ];
    final people = creators.asData?.value ?? const [];
    final busy = [
      states,
      guides,
      sights,
      trips,
      creators,
      smart,
    ].any((a) => a.isLoading);
    final nothing =
        places.isEmpty && fits.isEmpty && trip.isEmpty && people.isEmpty;
    if (nothing && !busy) {
      final failed = trips.error ?? creators.error;
      if (failed != null) {
        return HueError(
          error: failed,
          onRetry: () {
            ref.invalidate(catalogProvider);
            ref.invalidate(discoverCreatorsProvider);
            ref.invalidate(guideListProvider);
          },
        );
      }
      return _Nothing(
        title: 'Nothing for \u201C$q\u201D yet',
        sub: 'Check the spelling, or plan a trip there yourself.',
        onPlan: () =>
            context.push('/trips/new?to=${Uri.encodeQueryComponent(q)}'),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (places.isNotEmpty) ...[
          HueGroup(title: 'Places', children: places),
          const SizedBox(height: 24),
        ],
        if (fits.isNotEmpty) ...[
          HueSectionHeader(places.isEmpty ? 'Places that fit' : 'Also fits'),
          const SizedBox(height: 12),
          HueRail(
            height: photoCardHeight(context),
            children: [for (final p in fits) SmartPlaceCard(p)],
          ),
          const SizedBox(height: 24),
        ],
        if (trip.isNotEmpty) ...[
          const HueSectionHeader('Trips'),
          const SizedBox(height: 12),
          HueRail(
            height: 170 + 26 + MediaQuery.textScalerOf(context).scale(72),
            children: [
              for (final t in trip)
                SizedBox(
                  width: 270,
                  child: TripListCard(
                    trip: t,
                    titleLines: 2,
                    onTap: () => openTemplate(context, t),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
        ],
        if (people.isNotEmpty) ...[
          const HueSectionHeader('Creators'),
          const SizedBox(height: 12),
          HueRail(
            height: CreatorCard.height,
            children: [
              for (final c in people)
                CreatorCard(
                  creator: c,
                  onTap: () => context.push('/u/${c.username}'),
                ),
            ],
          ),
          const SizedBox(height: 24),
        ],
        if (busy) const HueLoading(height: 120),
      ],
    );
  }
}
