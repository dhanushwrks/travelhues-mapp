import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import 'book_with.dart';
import 'deal_cards.dart';
import 'plan_extras.dart' show openExternal;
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

  /// One tap into the trip, when there is one to add to.
  final String addLabel;
  final Future<void> Function(NearbyPlace)? onAdd;

  String _title(NearbyPlaces found) {
    if (title.isNotEmpty) return title;
    final where = ask.around ? 'nearby' : 'in ${ask.place}';
    if (!ask.stays) return '${ask.around ? 'More' : 'Things'} to do $where';
    if (found.similar) return 'Similar stays $where';
    return ask.around ? 'Other stays nearby' : 'Stays $where';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => ask.stays
      ? _places(ref)
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // What has a price comes first.
            DealRail(
              ask: ask,
              surface: surface,
              tripId: tripId,
              addLabel: addLabel,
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
                            stays: ask.stays,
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
    builder: (sheetContext, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (p.photo(900).isNotEmpty) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(height: 190, child: StockArt(p.photo(900))),
          ),
          if (p.photoBy.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: p.photoByUrl.isEmpty
                    ? null
                    : () => openExternal(sheetContext, p.photoByUrl),
                child: Text(
                  'Photo by ${p.photoBy}, Google Maps',
                  style: Hue.body(12, color: Hue.muted),
                ),
              ),
            ),
          const SizedBox(height: 12),
        ],
        if (p.facts.isNotEmpty) ...[
          _Facts(place: p, size: 15),
          const SizedBox(height: 14),
        ],
        BookWith(
          links: p.bookAt,
          title: ask.stays
              ? 'Check rooms and prices on'
              : 'Tours and tickets on',
          surface: surface,
          tripId: tripId,
        ),
        if (onAdd != null) ...[
          const SizedBox(height: 16),
          HueButton(
            addLabel,
            icon: Icons.add_rounded,
            onPressed: () async {
              Navigator.of(sheetContext).pop();
              await onAdd!(p);
            },
          ),
        ],
        if (p.mapsUrl.isNotEmpty) ...[
          const SizedBox(height: 10),
          HueButton(
            'See it on Google Maps',
            icon: Icons.map_outlined,
            secondary: true,
            onPressed: () => openExternal(sheetContext, p.mapsUrl),
          ),
        ],
      ],
    ),
  );
}

class _NearbyCard extends StatelessWidget {
  const _NearbyCard({
    required this.place,
    required this.stays,
    required this.art,
    required this.onTap,
  });
  final NearbyPlace place;
  final bool stays;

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
                child: StockArt(
                  place.photo(400).isEmpty ? art : place.photo(400),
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
                  _Facts(place: place, size: 13),
                  const SizedBox(height: 4),
                  Text(
                    stays ? 'See prices' : 'Tours and tickets',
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
    this.stays = false,
    this.tripId = '',
    this.addLabel,
    this.onAdd,
  });
  final String destination;
  final List<String> places;
  final String surface;
  final bool stays;
  final String tripId;
  final String Function(String place)? addLabel;
  final Future<void> Function(String place, NearbyPlace)? onAdd;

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
    NearbyAsk ask(String want) =>
        NearbyAsk(want: want, destination: widget.destination, place: place);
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
          addLabel: widget.addLabel?.call(place) ?? '',
          onAdd: widget.onAdd == null ? null : (p) => widget.onAdd!(place, p),
        ),
        if (widget.stays)
          NearbyRail(
            ask: ask('stay'),
            surface: '${widget.surface}-stay',
            tripId: widget.tripId,
          ),
      ],
    );
  }
}

/// Stays while the night of [item] has no bed. Never another hotel for someone
/// who has booked one.
class StaysNear extends StatelessWidget {
  const StaysNear({
    super.key,
    required this.plan,
    required this.item,
    required this.surface,
  });
  final PlanView plan;
  final PlanItem item;
  final String surface;

  @override
  Widget build(BuildContext context) {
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
    );
  }
}

/// More to do around one item of a trip, then stays if that night needs one.
class NearbyItem extends StatelessWidget {
  const NearbyItem({
    super.key,
    required this.plan,
    required this.item,
    required this.surface,
    this.onAdd,
  });
  final PlanView plan;
  final PlanItem item;
  final String surface;

  /// Null: only looking.
  final Future<void> Function(NearbyPlace)? onAdd;

  @override
  Widget build(BuildContext context) {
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
          addLabel: 'Add to day ${item.day}',
          onAdd: onAdd,
        ),
        // A stay shows others like it beside its own partners.
        if (!isStay) StaysNear(plan: plan, item: item, surface: surface),
      ],
    );
  }
}

/// What to save when a card is added to a day.
Map<String, dynamic> nearbyItemBody(int day, NearbyPlace p) => {
  'day': day,
  'kind': 'Activity',
  'title': p.name,
  'source': 'partner',
  if (p.lat != null && p.lng != null && p.placeId.isNotEmpty)
    'place': {
      'placeId': p.placeId,
      'lat': p.lat,
      'lng': p.lng,
      'address': p.address,
      'mapsUrl': p.mapsUrl,
      'photoName': p.photoName,
    },
};
