import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../reels/wishlist.dart';
import 'add_to_day.dart';
import 'book_with.dart';
import 'deal_cards.dart';
import 'place_about.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_widgets.dart';

/// Real places to book around what someone is looking at: similar stays, or
/// more to do. Shows nothing when there is nothing to show.
class NearbyRail extends ConsumerWidget {
  const NearbyRail({
    super.key,
    required this.ask,
    required this.surface,
    this.title = '',
    this.tripId = '',
    this.addLabel = '',
    this.onAdd,
  });
  final NearbyAsk ask;

  /// Which screen this is on, for the click count.
  final String surface;

  /// Empty: said from what is asked and found.
  final String title;
  final String tripId;

  /// Into the trip, when there is one to add to. Empty: it asks for the day
  /// or the nights.
  final String addLabel;
  final Future<void> Function(NearbyPlace)? onAdd;

  String get _add => addLabel.isNotEmpty
      ? addLabel
      : ask.stays
      ? 'Add as my stay'
      : 'Add to a day';

  String _title(NearbyPlaces found) {
    if (title.isNotEmpty) return title;
    final where = ask.around ? 'nearby' : 'in ${ask.place}';
    if (ask.food) return 'Popular places to eat $where';
    if (!ask.stays) return '${ask.around ? 'More' : 'Things'} to do $where';
    if (found.similar) return 'Similar stays $where';
    return ask.around ? 'Other stays nearby' : 'Stays $where';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => ask.stays || ask.food
      ? _places(ref)
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // What has a price comes first.
            DealRail(
              ask: ask,
              surface: surface,
              tripId: tripId,
              addLabel: _add,
              onAdd: onAdd,
            ),
            _places(ref),
          ],
        );

  Widget _places(WidgetRef ref) => ref
      .watch(nearbyProvider(ask))
      .when(
        skipLoadingOnReload: true,
        loading: () => const Padding(
          padding: EdgeInsets.only(top: 20),
          child: HueLoading(height: 200),
        ),
        // An extra: what they came for is above it.
        error: (_, _) => const SizedBox.shrink(),
        data: (found) => found.items.isEmpty
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(top: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    HueSectionHeader(_title(found)),
                    const SizedBox(height: 10),
                    HueRail(
                      height: _cardHeight(ref.context, found.fromGoogle),
                      children: [
                        for (final p in found.items)
                          _NearbyCard(
                            place: p,
                            wish: Wish.nearby(p, ask),
                            action: ask.food
                                ? 'Hours and reviews'
                                : ask.stays
                                ? 'See prices'
                                : 'Tours and tickets',
                            // Our own idea among Google's places: a drawing, not a photo.
                            art: found.fromGoogle
                                ? StockArt.forPlace(
                                    '${ask.place} ${ask.destination}',
                                  )
                                : '',
                            onTap: () => _open(ref.context, p),
                          ),
                      ],
                    ),
                    if (found.fromGoogle)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'Photos and ratings: Google Maps',
                          style: Hue.body(12, color: Hue.muted),
                        ),
                      ),
                  ],
                ),
              ),
      );

  /// Room for the words at any text size.
  double _cardHeight(BuildContext context, bool photos) =>
      (photos ? 112 : 0) + 28 + MediaQuery.textScalerOf(context).scale(94);

  void _open(BuildContext context, NearbyPlace p) => showHueSheet<void>(
    context,
    title: p.name,
    sub: p.address,
    mark: SaveHeart(Wish.nearby(p, ask)),
    builder: (sheetContext, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (p.distanceM != null) ...[
          Text(p.distanceWords, style: Hue.body(14, color: Hue.muted)),
          const SizedBox(height: 10),
        ],
        PlaceAbout(
          ask: PlaceAsk(
            placeId: p.placeId,
            name: p.name,
            place: ask.place,
            destination: ask.destination,
            kind: ask.food
                ? 'Food'
                : ask.stays
                ? 'Stay'
                : 'Activity',
          ),
          date: DateTime.tryParse(ask.start),
        ),
        if (p.bookAt.isNotEmpty) ...[
          const SizedBox(height: 20),
          BookWith(
            links: p.bookAt,
            title: ask.stays
                ? 'Check rooms and prices on'
                : 'Tours and tickets on',
            surface: surface,
            tripId: tripId,
          ),
        ],
      ],
    ),
    footer: onAdd == null
        ? null
        : (sheetContext) => HueButton(
            _add,
            icon: Icons.add_rounded,
            onPressed: () async {
              Navigator.of(sheetContext).pop();
              await onAdd!(p);
            },
          ),
  );
}

class _NearbyCard extends StatelessWidget {
  const _NearbyCard({
    required this.place,
    required this.wish,
    required this.action,
    required this.art,
    required this.onTap,
  });
  final NearbyPlace place;
  final Wish wish;

  /// What a tap is for.
  final String action;

  /// Shown when there is no photo. Empty: words only.
  final String art;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 200,
    child: HueCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (place.photo(400).isNotEmpty || art.isNotEmpty)
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(22),
              ),
              child: SizedBox(
                height: 112,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    StockArt(place.photo(400).isEmpty ? art : place.photo(400)),
                    Positioned(
                      right: 2,
                      top: 2,
                      child: SaveHeart(wish, onPhoto: true),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            place.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Hue.body(
                              15,
                              weight: FontWeight.w700,
                              height: 1.25,
                            ),
                          ),
                        ),
                        if (place.photo(400).isEmpty && art.isEmpty)
                          SaveHeart(wish),
                      ],
                    ),
                  ),
                  _Facts(place: place, size: 13),
                  const SizedBox(height: 4),
                  Text(
                    action,
                    style: Hue.body(
                      14,
                      weight: FontWeight.w700,
                      color: Hue.link,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Rating and distance, as Google gave them.
class _Facts extends StatelessWidget {
  const _Facts({required this.place, required this.size});
  final NearbyPlace place;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (place.rating != null) ...[
        Icon(Icons.star_rounded, size: size + 3, color: Hue.rust),
        const SizedBox(width: 3),
      ],
      Expanded(
        child: Text(
          place.facts,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Hue.body(size, color: Hue.ink2),
        ),
      ),
    ],
  );
}

/// Things to do, and stays when [stays] is on, for one place of several.
class PlacesToBook extends StatefulWidget {
  const PlacesToBook({
    super.key,
    required this.destination,
    required this.places,
    required this.surface,
    this.stays,
    this.tripId = '',
    this.onAdd,
    this.onStay,
    this.countryOf,
  });
  final String destination;

  /// For a trip to several countries.
  final String Function(String place)? countryOf;
  final List<String> places;
  final String surface;

  /// Where to show stays too. Never where someone has booked one.
  final bool Function(String place)? stays;
  final String tripId;
  final Future<void> Function(String place, NearbyPlace)? onAdd;
  final Future<void> Function(String place, NearbyPlace)? onStay;

  @override
  State<PlacesToBook> createState() => _PlacesToBookState();
}

class _PlacesToBookState extends State<PlacesToBook> {
  int _at = 0;

  @override
  Widget build(BuildContext context) {
    final places = widget.places.toSet().toList();
    if (places.isEmpty) return const SizedBox.shrink();
    final place = places[_at.clamp(0, places.length - 1)];
    NearbyAsk ask(String want) => NearbyAsk(
      want: want,
      destination: widget.countryOf?.call(place) ?? widget.destination,
      place: place,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (places.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (i, p) in places.indexed) ...[
                  HueChip(
                    p,
                    selected: p == place,
                    onTap: () => setState(() => _at = i),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        NearbyRail(
          ask: ask('do'),
          surface: '${widget.surface}-do',
          tripId: widget.tripId,
          onAdd: widget.onAdd == null ? null : (p) => widget.onAdd!(place, p),
        ),
        if (widget.stays?.call(place) ?? false)
          NearbyRail(
            ask: ask('stay'),
            surface: '${widget.surface}-stay',
            tripId: widget.tripId,
            onAdd: widget.onStay == null
                ? null
                : (p) => widget.onStay!(place, p),
          ),
      ],
    );
  }
}

/// Stays while the night of [item] has no bed. Never another hotel for someone
/// who has booked one.
class StaysNear extends ConsumerWidget {
  const StaysNear({
    super.key,
    required this.plan,
    required this.item,
    required this.surface,
    this.onAdded,
  });
  final PlanView plan;
  final PlanItem item;
  final String surface;

  /// One of them is on the trip now.
  final VoidCallback? onAdded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = plan.days.where((d) => d.n == item.day).firstOrNull;
    if (day == null) return const SizedBox.shrink();
    final isStay = item.kind == 'Stay';
    final gap = plan.todo
        .where(
          (t) =>
              t.kind == 'Stay' &&
              t.day <= item.day &&
              item.day < t.day + t.nights,
        )
        .firstOrNull;
    if (isStay ? item.done : gap == null) return const SizedBox.shrink();
    return NearbyRail(
      ask: NearbyAsk.of(
        plan,
        'stay',
        day.place,
        item: item,
        day: isStay ? item.day : gap!.day,
        // Older saved stays do not say how many nights.
        nights: isStay ? math.max(1, item.nights) : gap!.nights,
      ),
      surface: '$surface-stay',
      title: isStay ? '' : 'You still need a stay in ${day.place}',
      tripId: plan.summary.id,
      onAdd: !plan.canEdit
          ? null
          : (p) => addStay(
              context,
              ref,
              plan.summary.id,
              p,
              place: day.place,
              day: item.day,
              onAdded: onAdded,
            ),
    );
  }
}

/// More to do around one item of a trip, then stays if that night needs one.
class NearbyItem extends ConsumerWidget {
  const NearbyItem({
    super.key,
    required this.plan,
    required this.item,
    required this.surface,
    this.onAdded,
  });
  final PlanView plan;
  final PlanItem item;
  final String surface;
  final VoidCallback? onAdded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const kinds = {'Stay', 'Activity', 'Sight', 'Food'};
    final day = plan.days.where((d) => d.n == item.day).firstOrNull;
    if (!kinds.contains(item.kind) || day == null) {
      return const SizedBox.shrink();
    }
    final isStay = item.kind == 'Stay';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NearbyRail(
          ask: NearbyAsk.of(plan, 'do', day.place, item: item),
          surface: '$surface-do',
          title: isStay && item.place != null
              ? 'Things to do near your stay'
              : '',
          tripId: plan.summary.id,
          onAdd: !plan.canEdit
              ? null
              : (p) => addToDay(
                  context,
                  ref,
                  plan.summary.id,
                  name: p.name,
                  place: day.place,
                  suggest: item.day,
                  body: (n) => nearbyItemBody(n, p),
                  onAdded: onAdded,
                ),
        ),
        // A stay shows others like it beside its own partners.
        if (!isStay)
          StaysNear(plan: plan, item: item, surface: surface, onAdded: onAdded),
      ],
    );
  }
}
