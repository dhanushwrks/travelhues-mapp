import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';

String priceText(double price) => price > 0 ? formatInr(price) : 'Free';

String tripMeta(TripCard t) {
  final tail = t.byCreator
      ? (t.rating != null
            ? ' · ★ ${t.rating!.toStringAsFixed(1)} (${t.buyers})'
            : ' · New')
      : (t.saves > 0 ? ' · ${_compact(t.saves)} saves' : '');
  return '${t.days} days · ${t.where}$tail';
}

String _compact(int n) =>
    n >= 1000 ? '${(n / 1000).toStringAsFixed(1).replaceAll('.0', '')}k' : '$n';

/// Narrow rail card: picture with a price badge, then who made it and the name.
class TripRailCard extends StatelessWidget {
  const TripRailCard({
    super.key,
    required this.trip,
    required this.onTap,
    this.width = 220,
  });
  final TripCard trip;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final c = trip.creator;
    return SizedBox(
      width: width,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(
                height: 150,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    StockArt(trip.cover),
                    Positioned(
                      left: 10,
                      top: 10,
                      child: HueBadge(priceText(trip.price)),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (c != null)
                  HueAvatar(name: c.displayName, image: c.avatarUrl, size: 26)
                else
                  const HueLogo(size: 26),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    c != null
                        ? '${c.displayName}${trip.rating != null ? ' · ★ ${trip.rating!.toStringAsFixed(1)}' : ''}'
                        : 'TravelHues · ${_compact(trip.saves)} saves',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.body(
                      12,
                      weight: FontWeight.w600,
                      color: Hue.ink2,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              trip.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Hue.body(15, weight: FontWeight.w700, height: 1.3),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-width card used in Discover and browse lists.
class TripListCard extends StatelessWidget {
  const TripListCard({super.key, required this.trip, required this.onTap});
  final TripCard trip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = trip.creator;
    return HueCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 170,
            child: Stack(
              fit: StackFit.expand,
              children: [
                StockArt(trip.cover),
                Positioned(
                  left: 12,
                  top: 12,
                  child: c != null
                      ? HueBadge('By ${c.first}', bg: Hue.blush, fg: Hue.rust)
                      : const HueBadge(
                          'By TravelHues',
                          bg: Hue.mint,
                          fg: Hue.green,
                        ),
                ),
                Positioned(
                  right: 12,
                  top: 12,
                  child: HueBadge(priceText(trip.price)),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  trip.title,
                  style: Hue.body(16, weight: FontWeight.w700, height: 1.3),
                ),
                const SizedBox(height: 4),
                Text(tripMeta(trip), style: Hue.body(12, color: Hue.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class HueRail extends StatelessWidget {
  const HueRail({super.key, required this.children, this.height = 236});
  final List<Widget> children;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: ListView.separated(
      clipBehavior: Clip.none,
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.zero,
      itemCount: children.length,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (_, i) => children[i],
    ),
  );
}

/// Sample partner deals for Home. Labelled as sample offers on screen.
const sampleDeals = [
  (
    kind: 'Stays',
    title: 'Beach stays from ₹1,850 a night',
    sub: 'Up to 30% below walk-in rates with Stay partner B',
    bg: Hue.blush,
    ink: Hue.rust,
    label: Hue.clay,
  ),
  (
    kind: 'Flights',
    title: 'Compare 3 flight partners',
    sub: 'Return fares for your dates in one tap',
    bg: Hue.mint,
    ink: Hue.green,
    label: Hue.green,
  ),
  (
    kind: 'Insurance',
    title: 'Trip cover from ₹49 a day',
    sub: 'Medical and delay cover for every traveller',
    bg: Hue.ink,
    ink: Colors.white,
    label: Hue.peach,
  ),
];

class DealCard extends StatelessWidget {
  const DealCard({
    super.key,
    required this.kind,
    required this.title,
    required this.sub,
    required this.bg,
    required this.ink,
    required this.label,
    required this.onTap,
  });
  final String kind;
  final String title;
  final String sub;
  final Color bg;
  final Color ink;
  final Color label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 200,
    child: Material(
      color: bg,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(kind.toUpperCase(), style: Hue.label(color: label)),
              const SizedBox(height: 4),
              Text(title, style: Hue.display(18, color: ink, height: 1.15)),
              const SizedBox(height: 4),
              Text(
                sub,
                style: Hue.body(
                  12,
                  color: ink.withValues(alpha: 0.85),
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// One row in a plan day or in Bookings: what it is, when, and whether it is
/// booked. A tap opens everything else.
class PlanItemRow extends StatelessWidget {
  const PlanItemRow({
    super.key,
    required this.item,
    this.when = '',
    this.pin = 0,
    this.onBook,
    this.onTap,
    this.trailing,
    this.divider = false,
  });
  final PlanItem item;

  /// The day, where rows of several days are listed together.
  final String when;

  /// The number of its pin on the day's map. 0: not on the map.
  final int pin;

  /// Null: no Book button (viewers).
  final VoidCallback? onBook;

  /// Opens the item's details, place and booking files.
  final VoidCallback? onTap;

  /// Shown in place of the booked mark.
  final Widget? trailing;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final note = item.kind == 'Note';
    final meta = [
      when,
      item.time,
      if (item.kind == 'Stay' && item.nights > 0)
        '${item.nights} ${item.nights == 1 ? 'night' : 'nights'}'
      else
        item.sub,
      if (item.price > 0) formatInr(item.price),
      if (item.files.isNotEmpty)
        '${item.files.length} ${item.files.length == 1 ? 'ticket' : 'tickets'}',
    ].where((e) => e.isNotEmpty).join(' · ');
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          border: divider
              ? const Border(top: BorderSide(color: Hue.hair))
              : null,
        ),
        child: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                KindMark(item.kind, size: 38),
                if (pin > 0)
                  Positioned(
                    right: -4,
                    bottom: -4,
                    child: Container(
                      width: 18,
                      height: 18,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Hue.ink,
                        shape: BoxShape.circle,
                        border: Border.all(color: Hue.white, width: 1.5),
                      ),
                      child: Text(
                        '$pin',
                        textScaler: TextScaler.noScaling,
                        style: Hue.body(
                          9,
                          weight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: note ? 4 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.body(
                      14,
                      weight: note ? FontWeight.w500 : FontWeight.w700,
                      height: 1.3,
                    ),
                  ),
                  if (meta.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        meta,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Hue.body(12, color: Hue.muted, height: 1.4),
                      ),
                    ),
                  if (item.addedBy.isNotEmpty && item.addedBy != 'You')
                    Text(
                      'Added by ${item.addedBy}',
                      style: Hue.body(12, color: Hue.muted, height: 1.4),
                    ),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing!,
            ] else if (item.done) ...[
              const SizedBox(width: 8),
              const Icon(
                Icons.check_circle_rounded,
                color: Hue.green,
                size: 22,
                semanticLabel: 'Booked',
              ),
            ] else if (item.bookable && onBook != null) ...[
              const SizedBox(width: 8),
              FilledButton(
                onPressed: onBook,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(60, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  backgroundColor: Hue.blush,
                  foregroundColor: Hue.rust,
                  textStyle: Hue.body(12, weight: FontWeight.w700),
                ),
                child: const Text('Book'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
