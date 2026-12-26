import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../planner/add_to_day.dart';
import '../planner/planner_models.dart';
import '../planner/planner_repository.dart';
import '../reels/wishlist.dart' show sayFailed;
import 'place_page_models.dart';
import 'place_page_screen.dart' show guidePageProvider;
import 'place_parts.dart';

/// The trip someone came from to a page about a place. What they find there
/// goes straight onto a day. Without it the page plans a new trip.
class ForTrip extends InheritedWidget {
  const ForTrip({
    super.key,
    required this.planId,
    required this.day,
    required this.town,
    required super.child,
  });
  final String planId;

  /// The day they were looking at.
  final int day;

  /// The place as the trip calls it: Ubud, on the page about Bali.
  final String town;

  static ForTrip? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ForTrip>();

  static String link(
    StopPage page, {
    required String planId,
    required int day,
    required String town,
    int month = 0,
  }) => Uri(
    pathSegments: ['', page.kind, page.id],
    queryParameters: {
      'trip': planId,
      'day': '$day',
      'town': town,
      if (month > 0) 'month': '$month',
    },
  ).toString();

  /// [path] with the trip still in hand.
  static String keep(BuildContext context, String path) {
    final trip = of(context);
    if (trip == null) return path;
    return Uri.parse(path)
        .replace(
          queryParameters: {
            'trip': trip.planId,
            'day': '${trip.day}',
            'town': trip.town,
          },
        )
        .toString();
  }

  @override
  bool updateShouldNotify(ForTrip old) => false;
}

/// What to save when something of a page goes onto a day.
Map<String, dynamic> spotItemBody(
  int day,
  PlaceSpot s,
  String kind, [
  PlaceResult? pin,
]) => {
  'day': day,
  'kind': kind,
  'title': s.name,
  if (s.area.isNotEmpty) 'sub': s.area,
  'source': 'search',
  if (pin != null)
    'place': {
      'placeId': pin.placeId,
      'lat': pin.lat,
      'lng': pin.lng,
      'address': pin.address,
      'mapsUrl': pin.mapsUrl,
      'photoName': pin.photoName,
    },
};

String _plain(String text) =>
    text.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');

/// Where Google has [s], so the day can show it on the map. Null when it is not
/// surely the same one: it goes on the day without a pin then.
PlaceResult? sameSpot(PlaceSpot s, List<PlaceResult> found) {
  final name = _plain(s.name);
  for (final r in found) {
    if (r.placeId.isEmpty || r.lat == null || r.lng == null) continue;
    final other = _plain(r.name);
    if (other.isEmpty || !(other.contains(name) || name.contains(other))) {
      continue;
    }
    // A few kilometres, for a beach or a mountain.
    if (s.lat != null &&
        s.lng != null &&
        ((r.lat! - s.lat!).abs() > 0.1 || (r.lng! - s.lng!).abs() > 0.1)) {
      continue;
    }
    return r;
  }
  return null;
}

/// The day of [plan] that has [name] already, or 0.
int dayWith(PlanView? plan, String name) {
  final wanted = _plain(name);
  if (plan == null || wanted.isEmpty) return 0;
  for (final d in plan.days) {
    if (d.items.any((i) => _plain(i.title) == wanted)) return d.n;
  }
  return 0;
}

/// Where Google has it, to pin on the map of the day. A tour starts at a hotel
/// or a harbour: nothing to pin.
Future<PlaceResult?> _pinOf(
  WidgetRef ref,
  GuidePage page,
  PlaceSpot spot,
  String kind,
) async {
  if (kind == 'Activity') return null;
  try {
    final found = await ref
        .read(plannerRepositoryProvider)
        .searchAround(page.country, page.name, spot.name);
    return sameSpot(spot, found.results);
  } catch (_) {
    return null;
  }
}

/// Puts what a sheet shows onto a day of the trip. With [onDay] that day was
/// picked before; without it the day is asked.
class AddSpot extends ConsumerStatefulWidget {
  const AddSpot({
    super.key,
    required this.planId,
    required this.page,
    required this.spot,
    required this.kind,
    this.town = '',
    this.suggest = 0,
    this.onDay = 0,
  });
  final String planId;
  final GuidePage page;
  final PlaceSpot spot;
  final String kind;
  final String town;
  final int suggest;
  final int onDay;

  @override
  ConsumerState<AddSpot> createState() => _AddSpotState();
}

class _AddSpotState extends ConsumerState<AddSpot> {
  bool _busy = false;

  Future<void> _add() async {
    final pin = _pinOf(ref, widget.page, widget.spot, widget.kind);
    if (widget.onDay == 0) {
      return addToDay(
        context,
        ref,
        widget.planId,
        name: widget.spot.name,
        place: widget.town,
        suggest: widget.suggest,
        body: (day) async =>
            spotItemBody(day, widget.spot, widget.kind, await pin),
        onAdded: () => Navigator.of(context).pop(),
      );
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(planProvider(widget.planId).notifier)
          .addItem(
            spotItemBody(widget.onDay, widget.spot, widget.kind, await pin),
          );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      sayFailed(context, hueError(e), inSheet: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(planProvider(widget.planId)).asData?.value;
    final on = dayWith(plan, widget.spot.name);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (on > 0 && !_busy) ...[
          Text(
            'Already on day $on of your trip',
            textAlign: TextAlign.center,
            style: Hue.body(14, weight: FontWeight.w600, color: Hue.green),
          ),
          const SizedBox(height: 10),
        ],
        HueButton(
          on > 0 && on == widget.onDay
              ? 'Add it once more'
              : widget.onDay > 0
              ? 'Add to day ${widget.onDay}'
              : on > 0
              ? 'Add to another day'
              : 'Add to a day',
          icon: Icons.add_rounded,
          secondary: on > 0 && !_busy,
          busy: _busy,
          onPressed: _add,
        ),
      ],
    );
  }
}

/// The name over the days of a stop, and the way to all about it. [trailing]
/// is its nights.
class StopHead extends StatelessWidget {
  const StopHead({
    super.key,
    required this.stop,
    required this.trailing,
    this.country = '',
    this.onExplore,
  });
  final PlanStop stop;

  /// Beside the name, on a trip through several countries.
  final String country;
  final Widget trailing;

  /// Null: we have nothing written about it.
  final VoidCallback? onExplore;

  @override
  Widget build(BuildContext context) {
    final page = stop.page;
    final name = Text.rich(
      TextSpan(
        text: stop.place,
        style: Hue.body(18, weight: FontWeight.w700, height: 1.25),
        children: [
          if (country.isNotEmpty)
            TextSpan(
              text: '  $country',
              style: Hue.body(13, color: Hue.muted),
            ),
        ],
      ),
    );
    if (page == null || onExplore == null) {
      return Row(
        children: [
          Icon(Icons.place_outlined, size: 20, color: Hue.link),
          const SizedBox(width: 6),
          Expanded(child: name),
          trailing,
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: Semantics(
            button: true,
            label: 'Explore ${page.name}',
            excludeSemantics: true,
            onTap: onExplore,
            child: InkWell(
              onTap: onExplore,
              borderRadius: BorderRadius.circular(16),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox.square(
                      dimension: 52,
                      child: PagePhoto(
                        PlaceAsk(
                          name: stop.place,
                          place: stop.place,
                          destination: stop.country,
                        ),
                        art: StockArt.forPlace('${stop.place} ${stop.country}'),
                        credit: false,
                      ),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        name,
                        const SizedBox(height: 2),
                        Text.rich(
                          TextSpan(
                            // The name is right above it, unless the page is
                            // about the island or the country.
                            text: page.name == stop.place
                                ? 'Explore'
                                : 'Explore ${page.name}',
                            children: [
                              WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: Hue.link,
                                ),
                              ),
                            ],
                          ),
                          style: Hue.body(
                            14,
                            weight: FontWeight.w700,
                            color: Hue.link,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        trailing,
      ],
    );
  }
}

/// The best of a place, where someone adds to a day: sights, or places to eat.
/// Takes no room when we have none.
class BestHere extends ConsumerWidget {
  const BestHere({
    super.key,
    required this.planId,
    required this.day,
    required this.stop,
    this.food = false,
  });
  final String planId;
  final int day;
  final PlanStop? stop;
  final bool food;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final link = stop?.page;
    if (link == null || link.kind != 'place') return const SizedBox.shrink();
    final page = ref
        .watch(guidePageProvider((id: link.id, kind: GuideKind.place)))
        .asData
        ?.value;
    final spots = page == null ? const <PlaceSpot>[] : _near(page);
    if (page == null || spots.isEmpty) return const SizedBox.shrink();
    final plan = ref.watch(planProvider(planId)).asData?.value;
    final kind = food ? 'Food' : 'Sight';
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: CardRail(
        head: Text(
          (food ? 'Good places to eat' : 'The best of ${page.name}')
              .toUpperCase(),
          style: Hue.label(),
        ),
        children: [
          for (final s in spots)
            PhotoCard(
              ask: spotAsk(page, s, kind),
              art: page.cover,
              photo: s.photo,
              icon: food ? Icons.restaurant_rounded : null,
              name: s.name,
              over: s.area.isEmpty ? s.takes : s.area,
              text: s.text,
              dot: spotColor(s, kind),
              pill: switch (dayWith(plan, s.name)) {
                0 => '',
                final n => 'On day $n',
              },
              onTap: () => openSpot(
                context,
                page,
                s,
                kind,
                add: AddSpot(
                  planId: planId,
                  page: page,
                  spot: s,
                  kind: kind,
                  onDay: day,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// On an island, what is near the stop comes first.
  List<PlaceSpot> _near(GuidePage page) {
    final all = food ? page.eatAt : page.sights;
    final at = stop!;
    if (page.name == at.place || at.lat == null || at.lng == null) return all;
    double far(PlaceSpot s) => s.lat == null || s.lng == null
        ? double.infinity
        : (s.lat! - at.lat!).abs() + (s.lng! - at.lng!).abs();
    return [...all]..sort((a, b) => far(a).compareTo(far(b)));
  }
}

/// On a page we have not written in full: whose notes these are, and the page
/// of the island when there is one.
class NotWritten extends StatelessWidget {
  const NotWritten(this.page, {super.key});
  final GuidePage page;

  @override
  Widget build(BuildContext context) {
    final within = page.within;
    return HueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            page.wideParts.isEmpty
                ? 'We are still writing about ${page.name}. What to do, eat and book below is live.'
                : 'We are still writing about ${page.name}. What to do and book below is live, and some of the notes are for all of ${page.wide}.',
            style: Hue.body(14, color: Hue.ink2, height: 1.5),
          ),
          if (within != null) ...[
            const SizedBox(height: 12),
            HueButton(
              'Explore all of ${within.name}',
              secondary: true,
              onPressed: () =>
                  context.push(ForTrip.keep(context, '/place/${within.id}')),
            ),
          ],
        ],
      ),
    );
  }
}
