import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../reels/wishlist.dart';
import 'add_to_day.dart';
import 'book_with.dart';
import 'nearby_rail.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_widgets.dart';
import 'stop_photo.dart';

/// Things to do where the next trip goes: its own places first, without what
/// is on the plan already. Each one goes onto a day, or to a partner.
class TripThings extends ConsumerWidget {
  const TripThings({super.key, required this.trip});
  final PlanSummary trip;

  static const _most = 10;

  /// The sheet of the thing they came from, so the message can be read.
  static VoidCallback _closeSheet(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).pop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final countries = trip.countries.isEmpty
        ? [trip.destination]
        : trip.countries;
    final plan = ref.watch(planProvider(trip.id)).asData?.value;
    final planned = {
      for (final d in plan?.days ?? const <PlanDay>[])
        for (final i in d.items) i.title.trim().toLowerCase(),
    };
    var loading = false;
    final all = <({ThingToDo thing, String country})>[];
    for (final c in countries.take(3)) {
      final things = ref.watch(thingsProvider(c));
      loading |= things.isLoading && !things.hasValue;
      for (final t in things.asData?.value ?? const <ThingToDo>[]) {
        if (!planned.contains(t.title.trim().toLowerCase())) {
          all.add((thing: t, country: c));
        }
      }
    }
    if (loading) return const HueLoading(height: 220);
    final here = all.where((t) => trip.places.contains(t.thing.place));
    final list = [
      ...here,
      // Enough where they go: no need to look elsewhere.
      if (here.length < 4) ...all.where((t) => !here.contains(t)),
    ].take(_most).toList();
    final canAdd = trip.share.role != 'viewer';
    // We have none of our own there: what is popular around the first stop.
    if (list.isEmpty) {
      final place = trip.places.firstOrNull;
      if (place == null) return const SizedBox.shrink();
      return NearbyRail(
        ask: NearbyAsk(want: 'do', destination: trip.destination, place: place),
        surface: 'home-do',
        title: 'Things to do in $place',
        tripId: trip.id,
        onAdd: canAdd
            ? (p) => _add(context, ref, p.name, place, card: p)
            : null,
      );
    }
    final asks = [
      for (final t in list)
        PlaceAsk(
          name: t.thing.title,
          place: t.thing.place,
          destination: t.country,
          kind: 'Activity',
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HueSectionHeader('Things to do in ${trip.where}'),
        const SizedBox(height: 4),
        Text(
          canAdd
              ? 'Put one on a day of your trip, or book it.'
              : 'For your next trip',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Hue.body(13, color: Hue.muted, height: 1.4),
        ),
        const SizedBox(height: 14),
        HueRail(
          height: 150 + 20 + MediaQuery.textScalerOf(context).scale(98),
          children: [
            for (final (i, t) in list.indexed)
              _ThingCard(
                thing: t.thing,
                ask: asks[i],
                onTap: () => _open(context, ref, t.thing, t.country, asks[i]),
              ),
          ],
        ),
      ],
    );
  }

  // From here the trip is out of sight, so the message can open it.
  Future<void> _add(
    BuildContext context,
    WidgetRef ref,
    String title,
    String place, {
    NearbyPlace? card,
  }) => addToDay(
    context,
    ref,
    trip.id,
    name: title,
    place: place,
    open: true,
    body: (day) =>
        nearbyItemBody(day, card ?? NearbyPlace(name: title, bookAt: const [])),
    onAdded: card == null ? null : _closeSheet(context),
  );

  void _open(
    BuildContext context,
    WidgetRef ref,
    ThingToDo t,
    String country,
    PlaceAsk ask,
  ) {
    final canAdd = trip.share.role != 'viewer';
    showThingSheet(
      context,
      title: t.title,
      about: ask,
      links: t.bookAt,
      surface: 'home',
      tripId: trip.id,
      action: canAdd ? 'Add to ${trip.title}' : '',
      onAction: () => _add(context, ref, t.title, t.place),
      more: [
        NearbyRail(
          ask: NearbyAsk(
            want: 'do',
            destination: country,
            place: t.place,
            name: t.title,
          ),
          surface: 'home-do',
          title: 'More to do in ${t.place}',
          tripId: trip.id,
          onAdd: canAdd
              ? (p) => _add(context, ref, p.name, t.place, card: p)
              : null,
        ),
      ],
    );
  }
}

class _ThingCard extends ConsumerWidget {
  const _ThingCard({
    required this.thing,
    required this.ask,
    required this.onTap,
  });
  final ThingToDo thing;
  final PlaceAsk ask;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photo = DayPhoto.of(ref, [ask]);
    final partner = featuredLink(thing.bookAt);
    return SizedBox(
      width: 232,
      child: HueCard(
        padding: EdgeInsets.zero,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 150,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  DayPhoto([
                    ask,
                  ], art: StockArt.forPlace('${ask.place} ${ask.destination}')),
                  Positioned(left: 10, top: 10, child: HueBadge(thing.place)),
                  Positioned(
                    right: 4,
                    top: 4,
                    child: Material(
                      type: MaterialType.transparency,
                      child: SaveHeart(Wish.ask(ask), onPhoto: true),
                    ),
                  ),
                  if (photo != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: PhotoCredit(photo),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        thing.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Hue.body(
                          15,
                          weight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                    ),
                    if (partner != null)
                      Row(
                        children: [
                          PartnerMark(partner.partner, size: 22),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              partner.partner,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Hue.body(13, color: Hue.muted),
                            ),
                          ),
                          Text(
                            'Book',
                            style: Hue.body(
                              14,
                              weight: FontWeight.w700,
                              color: Hue.link,
                            ),
                          ),
                        ],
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
}
