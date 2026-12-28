import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/models/people.dart';
import '../../shared/people_repository.dart';
import '../planner/planner_models.dart';
import '../planner/planner_repository.dart';
import '../planner/planner_widgets.dart';
import '../planner/saved_for_trip.dart';
import '../planner/saved_trips.dart';
import '../planner/traveler_tabs.dart' show openTemplate;
import '../reels/reel_screen.dart';
import '../reels/reels_repository.dart';
import '../reels/wishlist.dart';

final savedMarksProvider = FutureProvider.autoDispose<List<ContentMark>>((
  ref,
) async {
  final session = ref.watch(sessionProvider).value;
  if (session == null) return const [];
  final marks = await ref.watch(peopleRepositoryProvider).loadMarks();
  return marks.where((m) => m.action == 'save').toList();
});

/// Everything kept for one country.
class SavedIn {
  SavedIn(this.country);

  /// Empty: we do not know where it is.
  final String country;
  final places = <KeptPlace>[];
  final reels = <Reel>[];
  final trips = <TripCard>[];

  /// From stories: places, and itineraries.
  final finds = <ContentMark>[];
  final plans = <ContentMark>[];

  int get placeCount => places.length + finds.length;
  int get planCount => trips.length + plans.length;
  int get total => placeCount + reels.length + planCount;

  static String _some(int n, String one, String many) =>
      n == 0 ? '' : '$n ${n == 1 ? one : many}';

  String get counts => [
    _some(placeCount, 'place', 'places'),
    _some(reels.length, 'reel', 'reels'),
    _some(planCount, 'itinerary', 'itineraries'),
  ].where((e) => e.isNotEmpty).join(', ');

  /// The country's own drawing, else the cover of a trip there.
  String get cover => country == 'India'
      ? 'tea'
      : StockArt.guess(country) ??
            trips.map((t) => t.cover).where((c) => c.isNotEmpty).firstOrNull ??
            '';
}

/// Everything saved, by country: the one with most in it first. Reels that are
/// still read, or name no country, are not in here.
class SavedByCountry {
  const SavedByCountry(this.countries, this.unsorted);
  final List<SavedIn> countries;
  final List<Reel> unsorted;

  factory SavedByCountry.of({
    required List<KeptPlace> places,
    required List<Reel> reels,
    required List<TripCard> trips,
    required List<ContentMark> marks,
  }) {
    final groups = <String, SavedIn>{};
    SavedIn at(String country) => groups.putIfAbsent(
      country.trim().toLowerCase(),
      () => SavedIn(country.trim()),
    );
    for (final p in places) {
      at(p.country).places.add(p);
    }
    for (final r in reels) {
      if (r.country.isNotEmpty) at(r.country).reels.add(r);
    }
    for (final t in trips) {
      at(t.homeCountry).trips.add(t);
    }
    for (final m in marks) {
      (m.isSpot ? at(m.homeCountry).finds : at(m.homeCountry).plans).add(m);
    }
    return SavedByCountry(
      groups.values.toList()..sort(
        (a, b) => a.country.isEmpty != b.country.isEmpty
            ? (a.country.isEmpty ? 1 : -1)
            : b.total != a.total
            ? b.total.compareTo(a.total)
            : a.country.compareTo(b.country),
      ),
      [
        for (final r in reels)
          if (r.country.isEmpty) r,
      ],
    );
  }

  SavedIn? of(String country) => countries
      .where((c) => c.country.toLowerCase() == country.toLowerCase())
      .firstOrNull;
}

/// The four lists as one. A list that fails does not hide the others, unless
/// there is nothing at all to show.
final savedByCountryProvider = Provider.autoDispose<AsyncValue<SavedByCountry>>(
  (ref) {
    final places = ref.watch(keptPlacesProvider);
    final reels = ref.watch(myReelsProvider);
    final trips = ref.watch(savedTripsProvider);
    final marks = ref.watch(savedMarksProvider);
    final all = [places, reels, trips, marks];
    if (all.any((v) => !v.hasValue && !v.hasError)) return const AsyncLoading();
    final saved = SavedByCountry.of(
      places: places.value ?? const [],
      reels: reels.value ?? const [],
      trips: trips.value ?? const [],
      marks: marks.value ?? const [],
    );
    final failed = all.where((v) => !v.hasValue).firstOrNull;
    return failed != null && saved.countries.isEmpty && saved.unsorted.isEmpty
        ? AsyncError(failed.error!, failed.stackTrace ?? StackTrace.empty)
        : AsyncData(saved);
  },
);

void _again(WidgetRef ref) {
  ref.invalidate(myReelsProvider);
  ref.invalidate(keptPlacesProvider);
  ref.invalidate(savedMarksProvider);
  ref.invalidate(savedTripsProvider);
}

const _elsewhere = 'Somewhere else';

/// What a person kept for later: a card for each country, and in it the
/// places, reels and itineraries there.
class SavedScreen extends ConsumerStatefulWidget {
  const SavedScreen({super.key});

  @override
  ConsumerState<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends ConsumerState<SavedScreen> {
  final _link = TextEditingController();

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  void _addLink() {
    final link = reelLink(_link.text);
    if (link.isEmpty) {
      hueToast(context, 'Paste an Instagram, YouTube, TikTok or X video link');
      return;
    }
    FocusScope.of(context).unfocus();
    _link.clear();
    context.push('/account/reels/add?url=${Uri.encodeQueryComponent(link)}');
  }

  @override
  Widget build(BuildContext context) => HuePage(
    back: true,
    onBack: () => context.canPop() ? context.pop() : context.go('/me'),
    title: 'Saved',
    sub: 'Places, reels and itineraries for later',
    onRefresh: () async => _again(ref),
    children: [
      _PasteReel(controller: _link, onAdd: _addLink),
      ...ref
          .watch(savedByCountryProvider)
          .when(
            skipLoadingOnReload: true,
            loading: () => const [HueLoading(height: 170)],
            error: (e, _) => [HueError(error: e, onRetry: () => _again(ref))],
            data: (saved) => [
              if (saved.unsorted.isNotEmpty) ...[
                HueSectionHeader(
                  saved.unsorted.any((r) => r.reading)
                      ? 'Finding the places'
                      : 'Reels without a country',
                  key: const ValueKey('unsorted'),
                ),
                for (final r in saved.unsorted)
                  _ReelRow(key: ValueKey(r.id), reel: r),
              ],
              if (saved.countries.isNotEmpty)
                _Countries(
                  key: const ValueKey('countries'),
                  list: saved.countries,
                )
              else if (saved.unsorted.isEmpty)
                const _Empty(
                  title: 'Nothing saved yet',
                  art: 'lagoon',
                  sub: 'Tap the heart on a place or an itinerary, or share a travel reel to Travelhues. It all waits here, by country.',
                ),
            ],
          ),
    ],
  );
}

/// Square cards, two beside each other.
class _Countries extends StatelessWidget {
  const _Countries({super.key, required this.list});
  final List<SavedIn> list;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < list.length; i += 2) ...[
        if (i > 0) const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _CountryCard(list[i])),
            const SizedBox(width: 12),
            Expanded(
              child: i + 1 < list.length
                  ? _CountryCard(list[i + 1])
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ],
    ],
  );
}

class _CountryCard extends StatelessWidget {
  const _CountryCard(this.saved);
  final SavedIn saved;

  @override
  Widget build(BuildContext context) {
    final name = saved.country.isEmpty ? _elsewhere : saved.country;
    return AspectRatio(
      aspectRatio: 1,
      child: HueCard(
        padding: EdgeInsets.zero,
        color: Hue.slate,
        onTap: () => context.push(
          '/account/saved/in?country=${Uri.encodeQueryComponent(saved.country)}',
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (saved.cover.isEmpty)
              // No drawing of this country: a plain card, not another place.
              const Align(
                alignment: Alignment(0, -0.35),
                child: Icon(
                  Icons.public_rounded,
                  size: 54,
                  color: Color(0x66FFFFFF),
                ),
              )
            else
              ExcludeSemantics(child: StockArt(saved.cover)),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x0012232A), Color(0xE612232A)],
                  stops: [0.3, 0.85],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.display(20, color: Colors.white),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    saved.counts,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.body(12, color: Colors.white, height: 1.35),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One country: the trips that go there, then what was saved for it.
class SavedCountryScreen extends ConsumerStatefulWidget {
  const SavedCountryScreen({super.key, required this.country});

  /// Empty: what we could not place.
  final String country;

  @override
  ConsumerState<SavedCountryScreen> createState() => _SavedCountryState();
}

class _SavedCountryState extends ConsumerState<SavedCountryScreen> {
  String _tab = '';

  /// Which kind of place. Empty: all.
  String _group = '';

  /// By town, so what is near each other is together.
  List<Widget> _places(List<KeptPlace> all, List<ContentMark> finds) {
    // A group can go empty after a removal.
    final group = all.any((k) => keptGroup(k) == _group) ? _group : '';
    final towns = <String, List<KeptPlace>>{};
    for (final k in all) {
      if (group.isNotEmpty && keptGroup(k) != group) continue;
      (towns[k.city.isEmpty ? 'Other places' : k.city] ??= []).add(k);
    }
    return [
      if (all.map(keptGroup).toSet().length > 1)
        KeptChips(
          places: all,
          value: group,
          onChanged: (g) => setState(() => _group = g),
        ),
      for (final MapEntry(key: town, value: list) in towns.entries)
        Column(
          key: ValueKey(town),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(town, style: Hue.display(20)),
            const SizedBox(height: 10),
            HueCard(
              padding: EdgeInsets.zero,
              child: HueRows(
                children: [
                  for (final (i, k) in list.indexed)
                    Column(
                      key: ValueKey(k.id),
                      children: [
                        if (i > 0) Divider(height: 1, color: Hue.hair),
                        _row(k),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      if (finds.isNotEmpty) Text('From stories', style: Hue.display(20)),
      for (final m in finds) _Mark(mark: m),
    ];
  }

  Widget _row(KeptPlace k) {
    void add() => showAddToTrip(
      context,
      [(category: k.category, place: k.place)],
      kept: k,
      country: widget.country,
    );
    return KeptRow(
      key: ValueKey(k.id),
      kept: k,
      onTap: () => showKept(
        context,
        k,
        action: 'Add to a trip',
        onAction: add,
        onReel: k.reelId.isEmpty
            ? null
            : () => context.push('/account/reels/${k.reelId}'),
      ),
      trailing: [
        SaveHeart(Wish.kept(k)),
        IconButton(
          tooltip: 'Add ${k.place.name} to a trip',
          icon: Icon(Icons.add_circle_outline_rounded, color: Hue.link),
          onPressed: add,
        ),
      ],
    );
  }

  /// The places kept from it go on a trip at once. Without any, they are
  /// picked on the reel's own page.
  void _addReel(Reel reel, List<KeptPlace> all) {
    final from = [
      for (final k in all)
        if (k.reelId == reel.id) (category: k.category, place: k.place),
    ];
    if (from.isEmpty) {
      context.push('/account/reels/${reel.id}');
    } else {
      showAddToTrip(context, from, country: widget.country);
    }
  }

  @override
  Widget build(BuildContext context) {
    final country = widget.country;
    final name = country.isEmpty ? _elsewhere : country;
    void back() =>
        context.canPop() ? context.pop() : context.go('/account/saved');
    return ref
        .watch(savedByCountryProvider)
        .when(
          skipLoadingOnReload: true,
          loading: () => HuePage(
            back: true,
            onBack: back,
            title: name,
            children: const [HueLoading(height: 90), HueLoading(height: 170)],
          ),
          error: (e, _) => HuePage(
            back: true,
            onBack: back,
            title: name,
            children: [HueError(error: e, onRetry: () => _again(ref))],
          ),
          data: (all) {
            final saved = all.of(country) ?? SavedIn(country);
            final tabs = {
              if (saved.placeCount > 0)
                'places': 'Places (${saved.placeCount})',
              if (saved.reels.isNotEmpty)
                'reels': 'Reels (${saved.reels.length})',
              if (saved.planCount > 0)
                'plans': 'Itineraries (${saved.planCount})',
            };
            // The last one of a kind may just have been removed.
            final tab = tabs.containsKey(_tab)
                ? _tab
                : tabs.keys.firstOrNull ?? '';
            return HuePage(
              back: true,
              onBack: back,
              title: name,
              sub: saved.counts,
              tab: tab,
              onRefresh: () async {
                _again(ref);
                ref.invalidate(myPlansProvider);
              },
              children: [
                if (country.isNotEmpty) _TripsThere(country: country),
                if (tabs.length > 1)
                  HueSegment(
                    options: tabs.values.toList(),
                    value: tabs[tab]!,
                    onChanged: (v) => setState(
                      () => _tab = tabs.entries
                          .firstWhere((e) => e.value == v)
                          .key,
                    ),
                  ),
                ...switch (tab) {
                  'places' => _places(saved.places, saved.finds),
                  'reels' => [
                    for (final r in saved.reels)
                      _ReelRow(
                        key: ValueKey(r.id),
                        reel: r,
                        onAdd: () => _addReel(r, saved.places),
                      ),
                  ],
                  'plans' => [
                    for (final t in saved.trips)
                      TripListCard(
                        key: ValueKey(t.id),
                        trip: t,
                        onTap: () => openTemplate(context, t),
                      ),
                    for (final m in saved.plans) _Mark(mark: m),
                  ],
                  _ => [
                    _Empty(
                      title: 'Nothing saved here now',
                      art: saved.cover.isEmpty ? 'lagoon' : saved.cover,
                      sub: 'Tap the heart on a place or an itinerary to keep it for later.',
                    ),
                  ],
                },
              ],
            );
          },
        );
  }
}

/// Their trips to this country, to open or to add to; or the way to a new one.
class _TripsThere extends ConsumerWidget {
  const _TripsThere({required this.country});
  final String country;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(myPlansProvider);
    // It is a help on top of the page: without it the page still works.
    if (!plans.hasValue) {
      return plans.hasError
          ? const SizedBox.shrink()
          : const HueLoading(height: 90);
    }
    final trips = [
      for (final p in plans.requireValue)
        if (p.buildsTrip.isEmpty && p.isCurrent() && p.goesTo(country)) p,
    ];
    void plan() =>
        context.push('/trips/new?to=${Uri.encodeQueryComponent(country)}');
    if (trips.isEmpty) {
      return HueCard(
        color: Hue.mint,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('No trip to $country yet', style: Hue.display(19)),
            const SizedBox(height: 4),
            Text(
              'Plan one, then add what you saved to its days.',
              style: Hue.body(14, color: Hue.ink2, height: 1.4),
            ),
            const SizedBox(height: 14),
            HueButton(
              'Plan a trip to $country',
              icon: Icons.add_rounded,
              onPressed: plan,
            ),
          ],
        ),
      );
    }
    return HueCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final p in trips) ...[
            InkWell(
              onTap: () => context.push('/trips/plan/${p.id}'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(
                        width: 52,
                        height: 52,
                        child: StockArt(p.cover),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Hue.body(15, weight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Your trip, ${p.dateRange}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Hue.body(13, color: Hue.muted),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: Hue.muted),
                  ],
                ),
              ),
            ),
            Divider(height: 1, color: Hue.hair),
          ],
          TextButton.icon(
            onPressed: plan,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: const RoundedRectangleBorder(),
            ),
            icon: Icon(Icons.add_rounded, size: 20, color: Hue.link),
            label: Text(
              'New trip to $country',
              style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
            ),
          ),
        ],
      ),
    );
  }
}

class _PasteReel extends StatelessWidget {
  const _PasteReel({required this.controller, required this.onAdd});
  final TextEditingController controller;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    keyboardType: TextInputType.url,
    textInputAction: TextInputAction.done,
    autocorrect: false,
    style: Hue.body(14),
    onSubmitted: (_) => onAdd(),
    decoration: InputDecoration(
      hintText: 'Paste a reel link',
      hintStyle: Hue.body(14, color: Hue.muted),
      prefixIcon: Icon(Icons.link_rounded, color: Hue.muted),
      suffixIcon: IconButton(
        tooltip: 'Save this reel',
        icon: Icon(Icons.add_circle_rounded, color: Hue.link),
        onPressed: onAdd,
      ),
      filled: true,
      fillColor: Hue.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Hue.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Hue.line),
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.title, required this.sub, required this.art});
  final String title;
  final String sub;
  final String art;

  @override
  Widget build(BuildContext context) => HueEmpty(
    title: title,
    sub: sub,
    art: art,
    action: 'Look around',
    onAction: () => context.go('/discover'),
  );
}

class _ReelRow extends StatelessWidget {
  const _ReelRow({super.key, required this.reel, this.onAdd});
  final Reel reel;

  /// Puts its places on a trip.
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.all(12),
    onTap: () => context.push('/account/reels/${reel.id}'),
    child: Row(
      children: [
        ReelThumb(reel: reel),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                reel.destination.isNotEmpty
                    ? reel.destination
                    : reel.caption.isNotEmpty
                    ? reel.caption.replaceAll(RegExp(r'\s+'), ' ')
                    : '${reel.where} reel',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(15, weight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                [
                  reel.author.isEmpty
                      ? reel.where
                      : '@${reel.author.replaceFirst('@', '')}',
                  switch (reel.status) {
                    'processing' => 'Finding the places',
                    'failed' => 'Places not found',
                    _ when reel.kept > 0 =>
                      '${reel.kept} of ${reel.found} places saved',
                    _ when reel.found > 0 =>
                      '${reel.found} ${reel.found == 1 ? 'place' : 'places'} to look at',
                    _ => 'Saved',
                  },
                ].join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(13, color: Hue.muted),
              ),
            ],
          ),
        ),
        if (onAdd case final add?)
          IconButton(
            tooltip: 'Add this reel to a trip',
            icon: Icon(Icons.add_circle_outline_rounded, color: Hue.link),
            onPressed: add,
          )
        else
          Icon(Icons.chevron_right_rounded, color: Hue.muted),
      ],
    ),
  );
}

class _Mark extends StatelessWidget {
  const _Mark({required this.mark});
  final ContentMark mark;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.all(14),
    onTap: () => context.push(
      mark.isSpot
          ? '/stories/_/${mark.storySlug}'
          : '/stories/_/${mark.storySlug}/itineraries/${mark.itinerarySlug}',
    ),
    child: Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Hue.mint,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            mark.isSpot ? Icons.place_outlined : Icons.route_outlined,
            color: Hue.green,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mark.title.isEmpty ? mark.storyTitle : mark.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(15, weight: FontWeight.w700),
              ),
              if (mark.storyTitle.isNotEmpty && mark.title.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  mark.storyTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.body(13, color: Hue.muted),
                ),
              ],
            ],
          ),
        ),
        Icon(Icons.chevron_right_rounded, color: Hue.muted),
      ],
    ),
  );
}
