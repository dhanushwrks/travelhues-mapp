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

/// One row in a plan day: numbered dot, name, meta and a Book button.
class PlanItemRow extends StatelessWidget {
  const PlanItemRow({
    super.key,
    required this.item,
    required this.mark,
    required this.onBook,
    this.onRemove,
    this.onTap,
    this.divider = false,
  });
  final PlanItem item;
  final String mark;
  final VoidCallback onBook;

  /// Opens the item's details, place and booking files.
  final VoidCallback? onTap;
  final VoidCallback? onRemove;
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final note = item.kind == 'Note';
    final kind = Hue.kind(item.kind);
    final meta = [
      item.time,
      if (kind.$3 != 'SEE' || item.kind == 'Sight')
        item.kind == 'Note' ? '' : item.kind,
      item.sub,
      if (item.price > 0) formatInr(item.price),
    ].where((e) => e.isNotEmpty).join(' · ');
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      onLongPress: item.bookable ? onRemove : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: divider
              ? const Border(top: BorderSide(color: Hue.hair))
              : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: note
                    ? Hue.line
                    : (item.kind == 'Stay' ? Hue.green : Hue.ink),
                shape: BoxShape.circle,
              ),
              child: Text(
                note ? 'i' : mark,
                style: Hue.body(
                  12,
                  weight: FontWeight.w700,
                  color: note ? Hue.ink : Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: Hue.body(14, weight: FontWeight.w700, height: 1.3),
                  ),
                  if (meta.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        meta +
                            (item.files.isNotEmpty
                                ? ' · ${item.files.length} ${item.files.length == 1 ? 'file' : 'files'}'
                                : item.booking == 'attached'
                                ? ' · booking attached'
                                : '') +
                            (item.place != null ? ' · on the map' : ''),
                        style: Hue.body(12, color: Hue.muted, height: 1.4),
                      ),
                    ),
                ],
              ),
            ),
            if (item.bookable) ...[
              const SizedBox(width: 8),
              _BookButton(item: item, onTap: onBook),
            ] else if (onRemove != null)
              IconButton(
                tooltip: 'Remove ${item.title}',
                onPressed: onRemove,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: Hue.muted,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BookButton extends StatelessWidget {
  const _BookButton({required this.item, required this.onTap});
  final PlanItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final done = item.done;
    return SizedBox(
      height: 36,
      child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 36),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          backgroundColor: done ? Hue.mint : Hue.ink,
          foregroundColor: done ? Hue.green : Colors.white,
          textStyle: Hue.body(12, weight: FontWeight.w700),
        ),
        child: Text(
          done ? (item.booking == 'attached' ? 'Attached' : 'Booked') : 'Book',
        ),
      ),
    );
  }
}
