import 'package:flutter/material.dart';

import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';
import 'stay_day.dart';

/// What the + between two items of a day can put there.
enum AddHere { place, way, note, back, more }

/// Asks what to add after the item above [at]. Null: they changed their mind.
Future<AddHere?> askWhatToAdd(BuildContext context, PlanDay d, int at) {
  final next = d.items.elementAtOrNull(at);
  final hop = d.hops.where((h) => h.to == next?.id).firstOrNull;
  final to = next == null
      ? ''
      : next.back
      ? next.title.replaceFirst('Back to ', '')
      : next.kind == 'Flight'
      ? (next.leaves?.name ?? next.title)
      : next.title;
  final stay = d.stayAt(at);
  return showHueSheet<AddHere>(
    context,
    title: 'Add to day ${d.n}',
    sub: 'After ${d.items[at - 1].title}',
    builder: (sheet, _) {
      Widget row(AddHere what, IconData icon, String title, String sub) =>
          StayRow(
            icon: icon,
            title: title,
            sub: sub,
            onTap: () => Navigator.of(sheet).pop(what),
          );
      final rows = [
        row(
          AddHere.place,
          Icons.add_location_alt_outlined,
          'A place',
          'Somewhere to see, eat or do',
        ),
        // A ride that is there already needs no second one.
        if (next == null || !next.back)
          row(
            AddHere.way,
            Icons.directions_transit_outlined,
            'A way to get there',
            hop != null
                ? '${hop.options.first.mode}, ${hop.options.first.sub.replaceFirst(' without traffic', '')}'
                : to.isEmpty
                ? 'Taxi, train, bus or walk'
                : 'To $to',
          ),
        row(
          AddHere.note,
          Icons.edit_note_rounded,
          'A note',
          'Something to remember here',
        ),
        if (d.canGoBackAt(at))
          row(
            AddHere.back,
            Icons.hotel_outlined,
            'Back to $stay',
            'Freshen up, then go out again',
          ),
        row(
          AddHere.more,
          Icons.apps_rounded,
          'Something else',
          'Food, things to do, saved places, ideas',
        ),
      ];
      return HueCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
        child: Column(
          children: [
            for (final (i, r) in rows.indexed) ...[
              if (i > 0) Divider(height: 1, color: Hue.hair),
              r,
            ],
          ],
        ),
      );
    },
  );
}

/// The ways a trip gets a day longer at its end.
enum MoreDays { stay, night }

/// Asks how the trip goes on after its last day.
Future<MoreDays?> askMoreDays(
  BuildContext context, {
  required String place,
  required PlanDay last,

  /// Off: the trip is as long as a trip can be there.
  bool canStay = true,
}) => showHueSheet<MoreDays>(
  context,
  title: 'Add a day',
  builder: (sheet, _) => HueCard(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
    child: Column(
      children: [
        if (canStay) ...[
          StayRow(
            icon: Icons.hotel_rounded,
            title: 'One more day in $place',
            sub: 'With one more night there',
            onTap: () => Navigator.of(sheet).pop(MoreDays.stay),
          ),
          Divider(height: 1, color: Hue.hair),
        ],
        StayRow(
          icon: Icons.nights_stay_outlined,
          title: 'Travel home overnight',
          sub: last.date.isEmpty
              ? 'Leave late on day ${last.n}, home the next day'
              : 'Leave late on ${last.label}, home the next day',
          onTap: () => Navigator.of(sheet).pop(MoreDays.night),
        ),
      ],
    ),
  ),
);
