import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../account/account_kit.dart' show HueProblem;
import 'attachments.dart' show openExternal;
import 'book_with.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'stay_day.dart' show StayRow;

/// "by 03:40", "by 22:15 the evening before", or nothing without a time.
String airportBy(AirportRide ride) => ride.beThereBy.isEmpty
    ? ''
    : ' by ${ride.beThereBy}${ride.dayBefore ? ' the evening before' : ''}';

/// The way to the airport in a few words.
String rideWords(AirportRide ride) => ride.itemId.isNotEmpty
    ? 'Your ride is on the plan'
    : ride.options.isEmpty
    ? 'Directions, or book a ride'
    : '${ride.options.first.mode}, ${ride.options.first.sub.replaceFirst(' without traffic', '')}';

/// Whether home comes right before [item]: it is the way to the first flight,
/// or that flight itself.
bool leavesHomeBefore(PlanDay d, PlanItem item) => d.items.any((f) {
  final ride = f.ride;
  if (ride == null || !ride.fromHome) return false;
  final planned = d.items.any((i) => i.id == ride.itemId);
  return item.id == (planned ? ride.itemId : f.id);
});

/// The airport a flight leaves from, as the stop before it. Null when nobody
/// goes to it: they landed there a moment ago, or we do not know it.
Widget? airportBefore(PlanItem flight, {VoidCallback? onTap}) {
  final ride = flight.ride;
  final at = flight.leaves;
  if (at?.through ?? false) return null;
  final name = at?.name ?? (ride == null ? '' : '${ride.name} airport');
  if (name.isEmpty) return null;
  return StayRow(
    icon: Icons.flight_takeoff_rounded,
    title: name,
    sub: ride == null
        ? ''
        : ride.beThereBy.isEmpty
        ? 'Be there ${ride.hoursBefore} hours before your flight'
        : 'Be there${airportBy(ride)}',
    onTap: ride == null ? null : onTap,
  );
}

/// The airport a flight lands at, as the stop after it. A landing on the next
/// day is on that day.
Widget? airportAfter(PlanDay d, PlanItem flight, {VoidCallback? onTap}) {
  final at = flight.lands;
  if (at == null || flight.landsAfter > 0) return null;
  final next = d.items
      .skipWhile((i) => i.id != flight.id)
      .skip(1)
      .where((i) => i.kind != 'Note')
      .firstOrNull;
  final change = next?.leaves?.through ?? false;
  return StayRow(
    icon: Icons.flight_land_rounded,
    title: at.name,
    sub: [
      at.time.isEmpty ? 'You land here' : 'You land at ${at.time}',
      if (change) 'change planes here',
    ].join(', '),
    onTap: onTap,
  );
}

/// Above a flight: when to be at the airport, and the way there.
class AirportRideRow extends StatelessWidget {
  const AirportRideRow({super.key, required this.ride, required this.onTap});
  final AirportRide ride;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
      decoration: BoxDecoration(
        color: Hue.sand,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.local_taxi_outlined, size: 19, color: Hue.link),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Be at ${ride.name} airport${airportBy(ride)}',
                  style: Hue.body(13.5, weight: FontWeight.w700, height: 1.3),
                ),
                Text(
                  rideWords(ride),
                  style: Hue.body(12.5, color: Hue.muted),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 20, color: Hue.muted),
        ],
      ),
    ),
  );
}

/// Getting to the airport: directions, someone to drive, and into the plan.
/// Gives back true when a ride was added.
Future<bool> showAirportRide(
  BuildContext context,
  WidgetRef ref,
  String planId,
  PlanItem flight, {
  bool justSaved = false,
}) async {
  final ride = flight.ride!;
  final hours = '${ride.hoursBefore} hours before';
  final done = await showHueSheet<bool>(
    context,
    title: 'Getting to ${ride.name} airport',
    sub: [
      if (justSaved) 'Your flight is saved.',
      ride.beThereBy.isEmpty
          ? 'Be there $hours your flight.'
          : 'Be there${airportBy(ride)}, $hours your flight.',
      if (!ride.sure) 'We guessed the airport from your trip: check your ticket.',
    ].join(' '),
    builder: (_, _) => _AirportRide(planId: planId, flight: flight),
  );
  if (done == true && context.mounted) {
    hueToast(context, 'Ride added before your flight');
  }
  return done ?? false;
}

class _AirportRide extends ConsumerStatefulWidget {
  const _AirportRide({required this.planId, required this.flight});
  final String planId;
  final PlanItem flight;

  @override
  ConsumerState<_AirportRide> createState() => _AirportRideState();
}

class _AirportRideState extends ConsumerState<_AirportRide> {
  /// Which button is at work: none, plan or booked.
  String _busy = '';
  String _error = '';

  Future<void> _add({required bool booked}) async {
    final ride = widget.flight.ride!;
    final navigator = Navigator.of(context);
    setState(() {
      _busy = booked ? 'booked' : 'plan';
      _error = '';
    });
    try {
      final plan = ref.read(planProvider(widget.planId).notifier);
      if (ride.itemId.isNotEmpty) {
        await plan.setBooking(ride.itemId, 'attached');
      } else {
        final day = ref
            .read(planProvider(widget.planId))
            .value
            ?.days
            .where((d) => d.n == widget.flight.day)
            .firstOrNull;
        final at =
            day?.items.indexWhere((i) => i.id == widget.flight.id) ?? -1;
        // A flight after midnight: they go on the evening before.
        final evening = ride.dayBefore && widget.flight.day > 1;
        await plan.addItem({
          'day': widget.flight.day - (evening ? 1 : 0),
          'kind': 'Commute',
          'title': 'Ride to ${ride.name} airport',
          'sub': 'Be there ${ride.hoursBefore} hours before your flight',
          'booking': booked ? 'attached' : 'to_book',
          'details': {'to': ride.code},
          if (at >= 0 && !evening) 'at': at,
        });
      }
      navigator.pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = '';
        _error = hueError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ride = widget.flight.ride!;
    final planned = ride.itemId.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HueCard(
          padding: const EdgeInsets.all(12),
          onTap: () => openExternal(context, ride.url),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Hue.mint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.directions_rounded,
                  size: 22,
                  color: Hue.green,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ride.fromHome
                          ? 'From home'
                          : ride.startTitle.isEmpty
                          ? 'How long it takes'
                          : 'From ${ride.startTitle}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(16, weight: FontWeight.w700),
                    ),
                    Text(
                      ride.options.isEmpty
                          ? 'See how long it takes on Google Maps'
                          : [
                              '${ride.options.first.mode}, ${ride.options.first.sub}',
                              if (ride.options.first.cost.isNotEmpty)
                                'about ${ride.options.first.cost}',
                            ].join(', '),
                      style: Hue.body(13, color: Hue.muted),
                    ),
                  ],
                ),
              ),
              Icon(Icons.open_in_new_rounded, size: 20, color: Hue.ink2),
            ],
          ),
        ),
        if (ride.bookAt.isNotEmpty) ...[
          const SizedBox(height: 18),
          BookWith(
            links: ride.bookAt,
            title: 'Book a ride',
            surface: 'airport-ride',
            tripId: widget.planId,
            itemId: widget.flight.id,
            after: 'Tap "I booked a ride" below and keep the code with your trip.',
          ),
        ],
        const SizedBox(height: 18),
        HueProblem(_error),
        if (!planned) ...[
          HueButton(
            'Add the ride to my plan',
            icon: Icons.add_rounded,
            busy: _busy == 'plan',
            onPressed: _busy.isEmpty ? () => _add(booked: false) : null,
          ),
          const SizedBox(height: 8),
        ],
        if (!planned || ride.bookAt.isNotEmpty)
          HueButton(
            'I booked a ride',
            secondary: true,
            icon: Icons.check_rounded,
            busy: _busy == 'booked',
            onPressed: _busy.isEmpty ? () => _add(booked: true) : null,
          )
        else
          Text(
            'Your ride is booked and on the plan.',
            textAlign: TextAlign.center,
            style: Hue.body(14, weight: FontWeight.w600, color: Hue.green),
          ),
      ],
    );
  }
}
