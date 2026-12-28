import 'package:flutter/material.dart';

import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';
import 'plan_extras.dart' show openExternal, plannerItemKinds;

IconData wayIcon(CommuteOption way) => switch (way.mode.toLowerCase()) {
  'walk' => Icons.directions_walk_rounded,
  'drive' => Icons.directions_car_rounded,
  'tuk tuk' => Icons.electric_rickshaw_rounded,
  'train' => Icons.train_rounded,
  'metro or train' => Icons.subway_rounded,
  final m when m.contains('taxi') || m.contains('car') =>
    Icons.local_taxi_rounded,
  final m when m.contains('public') || m.contains('bus') =>
    Icons.directions_transit_rounded,
  _ => Hue.kindIcon(way.kind),
};

/// The space between two items of a day: how to get from one to the other, and
/// a button to put something in between.
class BetweenItems extends StatelessWidget {
  const BetweenItems({
    super.key,
    required this.after,
    this.hop,
    this.label = '',
    this.onWay,
    this.onAdd,
  });

  /// Said instead of a [hop], such as the way to an airport.
  final String label;

  /// The name of the item above, for screen readers.
  final String after;
  final Hop? hop;
  final VoidCallback? onWay;

  /// Null: only looking.
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final way = hop?.options.first;
    final text = way == null
        ? label
        // One line here; the sheet says the rest.
        : '${way.mode}, ${way.sub.replaceFirst(' without traffic', '')}';
    return SizedBox(
      height: 36,
      child: Row(
        children: [
          Semantics(
            button: onAdd != null,
            label: onAdd == null ? null : 'Add after $after',
            excludeSemantics: true,
            onTap: onAdd,
            child: InkResponse(
              onTap: onAdd,
              radius: 22,
              child: SizedBox(
                width: 38,
                height: 36,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(width: 2, color: Hue.hair),
                    if (onAdd != null)
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: Hue.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: Hue.line),
                        ),
                        child: Icon(
                          Icons.add_rounded,
                          size: 15,
                          color: Hue.link,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          if (text.isEmpty)
            // The empty part adds too: nothing else is there to tap.
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: onAdd,
              ),
            )
          else
            Expanded(
              child: InkWell(
                onTap: onWay,
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 36,
                  child: Row(
                    children: [
                      Icon(
                        way == null ? Icons.local_taxi_rounded : wayIcon(way),
                        size: 17,
                        color: Hue.muted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Hue.body(12.5, color: Hue.muted),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: Hue.faint,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One way to get somewhere: directions, and into the day.
class WayCard extends StatelessWidget {
  const WayCard({super.key, required this.way, this.onAdd});
  final CommuteOption way;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: HueCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Hue.hair,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(wayIcon(way), size: 19, color: Hue.ink),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(way.mode, style: Hue.body(14, weight: FontWeight.w700)),
                Text(way.sub, style: Hue.body(12, color: Hue.muted)),
                if (way.cost.isNotEmpty)
                  Text(
                    'About ${way.cost}',
                    style: Hue.body(12.5, weight: FontWeight.w700),
                  )
                else if (way.tip.isNotEmpty)
                  Text(way.tip, style: Hue.body(12, color: Hue.muted)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Directions for ${way.title}',
            icon: Icon(Icons.directions_outlined, color: Hue.ink2),
            onPressed: () => openExternal(context, way.url),
          ),
          if (onAdd != null)
            IconButton(
              tooltip: 'Add ${way.title}',
              icon: Icon(Icons.add_circle_outline_rounded, color: Hue.link),
              onPressed: onAdd,
            ),
        ],
      ),
    ),
  );
}

/// What to save when a way is added to a day.
Map<String, dynamic> wayBody(int day, CommuteOption way) => {
  'day': day,
  'kind': plannerItemKinds.contains(way.kind) ? way.kind : 'Commute',
  'title': way.title,
  'sub': way.cost.isEmpty ? way.sub : '${way.sub}, about ${way.cost}',
  'source': 'search',
};

/// Where the costs come from, said once under the ways. Empty: there are none.
String costWords(Iterable<CommuteOption> ways) {
  final from = {
    for (final way in ways)
      if (way.costFrom.isNotEmpty) way.costFrom,
  };
  if (from.isEmpty) return '';
  return 'Costs are estimates for the whole car, from ${from.join(' and ')}. '
      'Nights, tolls and ride apps can cost more.';
}

/// Every way from one item to the next. Returns the one to add, or null.
Future<CommuteOption?> showWays(
  BuildContext context, {
  required String from,
  required String to,
  required Hop hop,
  required bool canAdd,
}) => showHueSheet<CommuteOption>(
  context,
  title: 'Getting there',
  sub: '$from to $to',
  builder: (sheet, _) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final way in hop.options)
        WayCard(
          way: way,
          onAdd: canAdd ? () => Navigator.of(sheet).pop(way) : null,
        ),
      const SizedBox(height: 4),
      if (costWords(hop.options) case final words when words.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            words,
            style: Hue.body(12, color: Hue.muted, height: 1.4),
          ),
        ),
      Text(
        canAdd
            ? 'Tap + to put it in your day. Times are typical: check the live ones on Google Maps.'
            : 'Times are typical. Check the live ones on Google Maps.',
        style: Hue.body(12, color: Hue.muted, height: 1.4),
      ),
    ],
  ),
);
