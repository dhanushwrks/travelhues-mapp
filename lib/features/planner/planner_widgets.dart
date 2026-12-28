import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import 'creator_extras.dart' show SmallPhotos;
import 'day_parts.dart';
import 'planner_models.dart';
import 'saved_trips.dart';

String priceText(double price) => price > 0 ? formatInr(price) : 'Free';

String dayCount(int n) => n == 1 ? '1 day' : '$n days';

String tripMeta(TripCard t) {
  final tail = t.byCreator
      ? (t.rating != null
            ? ' · ★ ${t.rating!.toStringAsFixed(1)} (${t.reviews})'
            : ' · New')
      : (t.saves > 0 ? ' · ${_compact(t.saves)} saves' : '');
  return '${dayCount(t.days)} · ${t.where}$tail';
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
  const TripListCard({
    super.key,
    required this.trip,
    required this.onTap,
    this.titleLines,
    this.mark = '',
  });
  final TripCard trip;

  /// In place of whose trip it is, where everybody knows.
  final String mark;

  /// Set where cards sit side by side at one height.
  final int? titleLines;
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
                  child: mark.isNotEmpty
                      ? HueBadge(mark)
                      : c != null
                      ? HueBadge('By ${c.first}', bg: Hue.blush, fg: Hue.rust)
                      : HueBadge(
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
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: SaveTripHeart(trip, onPhoto: true),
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
                  maxLines: titleLines,
                  overflow: titleLines == null ? null : TextOverflow.ellipsis,
                  style: Hue.body(16, weight: FontWeight.w700, height: 1.3),
                ),
                const SizedBox(height: 4),
                Text(
                  tripMeta(trip),
                  maxLines: titleLines == null ? null : 1,
                  overflow: titleLines == null ? null : TextOverflow.ellipsis,
                  style: Hue.body(12, color: Hue.muted),
                ),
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

/// What became of something on the plan, in a word.
String visitName(PlanItem item) => item.visit == 'skipped'
    ? 'Skipped'
    : item.isPlace
    ? 'Visited'
    : 'Done';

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
      if (item.visit.isNotEmpty) visitName(item),
      if (pin > 0) kindName(item.kind),
      if (item.kind == 'Stay')
        ['Check-in', item.time].where((e) => e.isNotEmpty).join(' ')
      else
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
              ? Border(top: BorderSide(color: Hue.hair))
              : null,
        ),
        child: Row(
          children: [
            // As on the day's map, or what kind of thing it is.
            SizedBox(
              width: 38,
              child: Center(
                child: pin > 0
                    ? NumberDisc('$pin')
                    : KindMark(item.kind, size: 38),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shownTitle(item.title),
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
                  if (!item.done && (item.guide?.brief.isNotEmpty ?? false))
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        item.guide!.brief,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Hue.body(12, color: Hue.ink2, height: 1.4),
                      ),
                    ),
                  if (item.photos.isNotEmpty) SmallPhotos(item.photos),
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
              Icon(
                Icons.check_circle_rounded,
                color: Hue.green,
                size: 22,
                semanticLabel: 'Booked',
              ),
            ] else if ((item.bookable ||
                    (item.kind == 'Activity' && item.bookAt.isNotEmpty)) &&
                onBook != null) ...[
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
