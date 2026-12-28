import 'package:flutter/material.dart';

import '../../shared/hue/hue_kit.dart';
import '../reels/wishlist.dart';
import 'attachments.dart' show openExternal;
import 'between_items.dart' show wayIcon;
import 'creator_extras.dart';
import 'planner_models.dart';
import 'stop_photo.dart';

/// The parts a day is made of, the same wherever a trip is read or changed.

/// A day in a few words: its first two things to do, or where it is.
String dayTitle(PlanDay d, {bool over = false}) {
  if (d.title.isNotEmpty) return d.title;
  if (d.homeward || d.onlyLeaves) return 'Back home';
  if (d.home) return 'Overnight to ${d.overnight}';
  final names = [
    for (final i in d.items)
      if (const {'Activity', 'Sight', 'Food'}.contains(i.kind)) i.title,
  ].take(2);
  return names.isEmpty
      ? (d.place.isEmpty
            ? 'Day ${d.n}'
            : d.items.isEmpty && d.trips.isNotEmpty
            ? 'Day trip to ${joinNames([for (final t in d.trips) t.place])}'
            // Nothing is free any more on a trip they made.
            : d.items.isEmpty && !over
            ? 'Free day in ${d.place}'
            : d.place)
      : names.join(' and ');
}

/// The number of each item's pin on the day's map.
Map<String, int> pinNumbers(PlanDay d) {
  final pins = <String, int>{};
  for (final i in d.items) {
    if (i.place?.hasPoint ?? false) pins[i.id] = pins.length + 1;
  }
  return pins;
}

String kindName(String kind) => switch (kind) {
  'Sight' || 'Place' => 'To see',
  'Food' => 'To eat',
  'Activity' => 'To do',
  'Commute' => 'Getting around',
  'Reel' => 'To watch',
  'Buy' => 'Worth packing',
  _ => kind,
};

/// The dark disc of a day or a stop, as on the map. Red when picked.
class NumberDisc extends StatelessWidget {
  const NumberDisc(this.text, {super.key, this.picked = false});
  final String text;
  final bool picked;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: HueMotion.of(context),
    width: 32,
    height: 32,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: picked ? Hue.brand : Hue.panel,
      shape: BoxShape.circle,
    ),
    child: Text(
      text,
      textScaler: TextScaler.noScaling,
      style: Hue.body(14, weight: FontWeight.w700, color: Colors.white),
    ),
  );
}

/// For an item that is not on the map.
class KindDisc extends StatelessWidget {
  const KindDisc(this.kind, {super.key});
  final String kind;

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 32,
    decoration: BoxDecoration(color: Hue.sand, shape: BoxShape.circle),
    child: Icon(Hue.kindIcon(kind), size: 17, color: Hue.ink2),
  );
}

/// "Day 2 of 6, Tokyo" over what the day is about.
class DayHead extends StatelessWidget {
  const DayHead({
    super.key,
    required this.over,
    required this.title,
    this.weather,
  });

  /// Under the day and its date.
  final Widget? weather;
  final String over;
  final String title;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(over, style: Hue.body(14, color: Hue.muted)),
      ?weather,
      const SizedBox(height: 4),
      Text(title, style: Hue.display(26, height: 1.2)),
    ],
  );
}

/// A day in the overview: its picture, its number and what it is about. A tap
/// opens it.
class DayRow extends StatelessWidget {
  const DayRow({
    super.key,
    required this.n,
    required this.title,
    required this.sub,
    this.text = '',
    this.asks = const [],
    required this.art,
    this.locked = false,
    required this.onTap,
  });
  final int n;
  final String title;
  final String sub;
  final String text;

  /// The places of the day, to find a photo of one.
  final List<PlaceAsk> asks;

  /// Our drawing of the town, for when there is no photo.
  final String art;
  final bool locked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: HueCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 108),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 104,
                child: DayPhoto(asks, art: art),
              ),
              Positioned(left: 10, top: 10, child: NumberDisc('$n')),
              Padding(
                padding: const EdgeInsets.fromLTRB(118, 12, 10, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Hue.body(
                              16,
                              weight: FontWeight.w700,
                              height: 1.3,
                            ),
                          ),
                          if (sub.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              sub,
                              style: Hue.body(
                                13,
                                color: Hue.muted,
                                height: 1.4,
                              ),
                            ),
                          ],
                          if (text.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              text,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Hue.body(14, color: Hue.ink2, height: 1.4),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      locked
                          ? Icons.lock_outline_rounded
                          : Icons.chevron_right_rounded,
                      size: locked ? 20 : 24,
                      color: Hue.muted,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// One stop of a day: a card with its photo, on a line that runs from the
/// first to the last, with how to get there above it.
class TripStop extends StatelessWidget {
  const TripStop({
    super.key,
    required this.kind,
    required this.title,
    this.time = '',
    this.text = '',
    this.photo,
    this.wish,
    this.number = 0,
    this.picked = false,
    this.hop,
    required this.last,
    this.booked = false,
    this.onPick,
    this.onHop,
    this.onDetails,
    this.onBook,
    this.link,
  });

  /// The creator's own booking link.
  final CreatorLink? link;
  final String kind;
  final String title;
  final String time;
  final String text;

  /// What to look for. Null: nothing to show, such as a flight.
  final PlaceAsk? photo;

  /// Saved for later with a heart. Null: no heart, as on their own trip.
  final Wish? wish;

  /// As on the map. 0: it has no pin.
  final int number;
  final bool picked;
  final CommuteOption? hop;
  final bool last;
  final bool booked;

  /// Shows it on the map.
  final VoidCallback? onPick;
  final VoidCallback? onHop;
  final VoidCallback? onDetails;
  final VoidCallback? onBook;

  @override
  Widget build(BuildContext context) {
    final way = hop;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (way != null)
          IntrinsicHeight(
            child: Row(
              children: [
                SizedBox(
                  width: 32,
                  child: Center(child: VerticalDivider(color: Hue.line)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    onTap: onHop,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 2, 0, 14),
                      child: Row(
                        children: [
                          Icon(wayIcon(way), size: 18, color: Hue.muted),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${way.mode}, ${way.sub}',
                              style: Hue.body(13, color: Hue.muted),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        // Not an IntrinsicHeight: the photo comes later and grows the card.
        Stack(
          children: [
            if (!last)
              Positioned(
                left: 15.5,
                top: 44,
                bottom: 0,
                width: 1,
                child: ColoredBox(color: Hue.line),
              ),
            Positioned(
              left: 0,
              top: 10,
              child: number > 0
                  ? NumberDisc('$number', picked: picked)
                  : KindDisc(kind),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(42, 0, 0, 14),
              child: _card(context),
            ),
          ],
        ),
      ],
    );
  }

  Widget _card(BuildContext context) {
    final note = kind == 'Note';
    final shown = shownTitle(title);
    final link = shown != title;
    return AnimatedContainer(
      duration: HueMotion.of(context),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: note ? Hue.sand : Hue.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: note ? null : Hue.cardShadow,
      ),
      // Over the photo, or its corners would hide the line.
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: picked
              ? Hue.brand
              : note
              ? Hue.sand
              : Hue.line,
          width: picked ? 2 : 1,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (photo case final ask?) StopPhoto(ask, onTap: onDetails),
            InkWell(
              onTap: link ? () => openExternal(context, title) : onPick,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [
                        kindName(kind),
                        time,
                      ].where((e) => e.isNotEmpty).join(', '),
                      style: Hue.body(13, color: Hue.muted),
                    ),
                    const SizedBox(height: 1),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            shown,
                            style: note && !link
                                ? Hue.body(15, height: 1.45)
                                : Hue.body(
                                    16,
                                    weight: FontWeight.w700,
                                    height: 1.3,
                                  ),
                          ),
                        ),
                        if (link)
                          Icon(
                            Icons.open_in_new_rounded,
                            size: 20,
                            color: Hue.link,
                          ),
                        if (wish case final wish?) SaveHeart(wish),
                      ],
                    ),
                    if (text.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        text,
                        style: Hue.body(14, color: Hue.ink2, height: 1.45),
                      ),
                    ],
                    if (!note &&
                        (onDetails != null || onBook != null || booked)) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (onDetails != null)
                            HueButton(
                              'See details',
                              expand: false,
                              secondary: true,
                              onPressed: onDetails,
                            ),
                          if (onBook != null)
                            SizedBox(
                              height: 44,
                              child: HueButton(
                                'Book now',
                                expand: false,
                                onPressed: onBook,
                              ),
                            ),
                          if (booked)
                            HueBadge(
                              'Booked',
                              bg: Hue.mint,
                              fg: Hue.green,
                            ),
                        ],
                      ),
                    ],
                    if (this.link case final mine?) ...[
                      const SizedBox(height: 12),
                      CreatorLinkButton(mine),
                    ],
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

/// Where the day ends.
class TonightCard extends StatelessWidget {
  const TonightCard({
    super.key,
    required this.stay,
    this.way = '',
    this.action = '',
    this.onTap,
  });

  /// How to get back there from the last place.
  final String way;

  /// Empty: nothing yet.
  final String stay;

  /// What the tap does. Empty with a tap: it only opens the stay.
  final String action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => HueCard(
    color: Hue.sand,
    padding: const EdgeInsets.all(14),
    onTap: onTap,
    child: Row(
      children: [
        const KindMark('Stay', size: 38),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tonight', style: Hue.body(13, color: Hue.muted)),
              Text(
                stay.isEmpty ? 'No stay yet' : stay,
                style: Hue.body(15, weight: FontWeight.w700),
              ),
              if (way.isNotEmpty)
                Text(way, style: Hue.body(13, color: Hue.muted)),
            ],
          ),
        ),
        if (action.isNotEmpty)
          Text(
            action,
            style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
          )
        else if (onTap != null)
          Icon(Icons.chevron_right_rounded, color: Hue.muted),
      ],
    ),
  );
}

/// The way on at the end of a day.
class NextDay extends StatelessWidget {
  const NextDay({
    super.key,
    required this.n,
    required this.title,
    required this.onTap,
  });
  final int n;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
    onTap: onTap,
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Next, day $n', style: Hue.body(13, color: Hue.muted)),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(15, weight: FontWeight.w700, height: 1.3),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Icon(Icons.arrow_forward_rounded, color: Hue.link),
      ],
    ),
  );
}
