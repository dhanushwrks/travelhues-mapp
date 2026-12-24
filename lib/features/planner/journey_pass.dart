import 'package:flutter/material.dart';

import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';

/// Where a flight, train or ferry starts and ends: from the booking, or from a
/// title like "BLR to HAN". Null when it does not say.
({String from, String to})? journeyEnds(PlanItem item) {
  if (!const {'Flight', 'Train', 'Ferry'}.contains(item.kind)) return null;
  if (item.from.isNotEmpty && item.to.isNotEmpty) {
    return (from: item.from, to: item.to);
  }
  final m = RegExp(r'^(.+?) to ([^,]+)').firstMatch(item.title.trim());
  if (m == null) return null;
  final from = m[1]!.trim();
  // "Flight to Hanoi" and "Return to Delhi" do not say where from.
  final word = from.split(' ').first.toLowerCase();
  const notPlaces = {
    'flight', 'flights', 'fly', 'train', 'ferry', 'boat', 'return', 'back',
    'going', 'way', 'transfer', 'overnight', //
  };
  return notPlaces.contains(word) ? null : (from: from, to: m[2]!.trim());
}

/// A booked journey as the ticket it is: both ends, the times, and the code
/// and the file on the part you tear off.
class JourneyPass extends StatelessWidget {
  const JourneyPass({
    super.key,
    required this.item,
    required this.actions,
    this.when = '',
    this.onTap,
  });
  final PlanItem item;
  final String when;

  /// The code to copy and the ticket to open.
  final Widget actions;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ends = journeyEnds(item)!;
    final nextDay =
        item.landsAfter > 0 ||
        (item.time.isNotEmpty &&
            item.arrive.isNotEmpty &&
            item.arrive.compareTo(item.time) < 0);
    final booked = item.number.startsWith(item.carrier)
        ? item.number
        : '${item.carrier} ${item.number}'.trim();
    // Typed in by hand it is in the title: "Bengaluru to Bangkok, 6E 1055".
    final comma = item.title.indexOf(',');
    final number = booked.isNotEmpty || comma < 0
        ? booked
        : item.title.substring(comma + 1).trim();
    // Both the same size, also when only one is a code.
    final codes = ends.from.length <= 4 && ends.to.length <= 4;
    Widget end(String place, String time, {bool right = false}) => Expanded(
      child: Column(
        crossAxisAlignment: right
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Text(
            place,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: right ? TextAlign.end : TextAlign.start,
            style: Hue.display(codes ? 30 : 19, height: 1.2),
          ),
          if (time.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                time,
                style: Hue.body(14, weight: FontWeight.w700, color: Hue.ink2),
              ),
            ),
        ],
      ),
    );
    return HueTicket(
      onTap: onTap,
      top: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  number.isEmpty ? item.kind : '${item.kind} $number',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.body(13, weight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  when,
                  textAlign: TextAlign.end,
                  style: Hue.body(13, color: Hue.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              end(ends.from, item.time),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _Dash(),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: RotatedBox(
                        // The plane points up in its drawing.
                        quarterTurns: item.kind == 'Flight' ? 1 : 0,
                        child: Icon(
                          Hue.kindIcon(item.kind),
                          size: 20,
                          color: Hue.green,
                          semanticLabel: 'to',
                        ),
                      ),
                    ),
                    const _Dash(),
                  ],
                ),
              ),
              end(
                ends.to,
                nextDay && item.arrive.isNotEmpty
                    ? '${item.arrive}, next day'
                    : item.arrive,
                right: true,
              ),
            ],
          ),
        ],
      ),
      stub: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(
          children: [
            Expanded(
              child: Text(
                item.confirmation.isNotEmpty
                    ? 'Booking code'
                    : item.files.isNotEmpty
                    ? 'Ticket saved'
                    : 'Booked',
                style: Hue.body(13, color: Hue.muted),
              ),
            ),
            actions,
          ],
        ),
      ),
    );
  }
}

class _Dash extends StatelessWidget {
  const _Dash();

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: 18, height: 1, child: ColoredBox(color: Hue.line));
}
