import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../reels/wishlist.dart';
import 'planner_models.dart';
import 'planner_repository.dart';

/// What to save when a card is added to a day.
Map<String, dynamic> nearbyItemBody(int day, NearbyPlace p) => {
  'day': day,
  'kind': 'Activity',
  'title': p.name,
  'source': 'partner',
  ..._pin(p),
};

/// The same for a stay: some nights from a day, not booked yet.
Map<String, dynamic> nearbyStayBody(OpenNights at, int nights, NearbyPlace p) =>
    {
      'day': at.day,
      'kind': 'Stay',
      'title': p.name,
      'source': 'partner',
      'booking': 'to_book',
      'details': {'nights': nights},
      if (at.insteadOf != null) 'replaces': at.insteadOf!.id,
      ..._pin(p),
    };

Map<String, dynamic> _pin(NearbyPlace p) => {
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

/// Nights a stay can still go on: nothing is there yet, or nothing booked.
typedef OpenNights = ({int day, int nights, String place, PlanItem? insteadOf});

/// Booked nights are never among them.
List<OpenNights> openNights(PlanView plan, {String place = ''}) =>
    [
        for (final t in plan.todo)
          if (t.kind == 'Stay')
            (day: t.day, nights: t.nights, place: t.place, insteadOf: null),
        for (final d in plan.days)
          for (final i in d.items)
            if (i.kind == 'Stay' && !i.done)
              (
                day: d.n,
                // Older saved stays do not say how many nights.
                nights: math.max(1, i.nights),
                place: d.place,
                insteadOf: i,
              ),
      ].where((o) => place.isEmpty || o.place == place).toList()
      ..sort((a, b) => a.day - b.day);

/// Asks which day of the trip something goes on. The days at [place] come
/// first, [suggest] is marked. Null: closed without picking one.
Future<int?> askDay(
  BuildContext context,
  PlanView plan, {
  required String name,
  String place = '',
  int suggest = 0,
}) async {
  if (plan.days.length == 1) return plan.days.first.n;
  final here = plan.days.where((d) => d.place == place).toList();
  final other = plan.days.where((d) => d.place != place).toList();
  return showHueSheet<int>(
    context,
    title: 'Which day?',
    sub: name,
    builder: (sheet, _) {
      Widget list(List<PlanDay> days) => HueCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: Column(
          children: [
            for (final (i, d) in days.indexed) ...[
              if (i > 0) Divider(height: 1, color: Hue.hair),
              _DayChoice(
                day: d,
                suggested: d.n == suggest,
                onTap: () => Navigator.of(sheet).pop(d.n),
              ),
            ],
          ],
        ),
      );
      if (here.isEmpty || other.isEmpty) return list(plan.days);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('IN ${place.toUpperCase()}', style: Hue.label()),
          const SizedBox(height: 8),
          list(here),
          const SizedBox(height: 16),
          Text('OTHER DAYS', style: Hue.label()),
          const SizedBox(height: 8),
          list(other),
        ],
      );
    },
  );
}

/// Asks for the day, then adds it there. [body] is what to save for a day.
Future<void> addToDay(
  BuildContext context,
  WidgetRef ref,
  String planId, {
  required String name,
  required FutureOr<Map<String, dynamic>> Function(int day) body,
  String place = '',
  int suggest = 0,

  /// Offers to open the trip, from a page that is not the trip.
  bool open = false,
  VoidCallback? onAdded,
}) => _onPlan(context, ref, planId, (plan) async {
  final day = await askDay(
    context,
    plan,
    name: name,
    place: place,
    suggest: suggest,
  );
  if (day == null || !context.mounted) return;
  final item = await body(day);
  if (!context.mounted) return;
  await ref.read(planProvider(planId).notifier).addItem(item);
  if (!context.mounted) return;
  _said(context, 'Added to day $day', planId, open ? day : 0);
  onAdded?.call();
});

/// Asks for which nights, then makes [p] the stay for them.
Future<void> addStay(
  BuildContext context,
  WidgetRef ref,
  String planId,
  NearbyPlace p, {
  String place = '',

  /// The night they were looking at.
  int day = 0,
  bool open = false,
  VoidCallback? onAdded,
}) => _onPlan(context, ref, planId, (plan) async {
  final options = openNights(plan, place: place);
  if (options.isEmpty) {
    hueToast(
      context,
      place.isEmpty
          ? 'Every night of this trip has a stay'
          : 'Your nights in $place already have a stay',
    );
    return;
  }
  final pick = await showHueSheet<(OpenNights, int)>(
    context,
    title: 'Which nights?',
    sub: p.name,
    builder: (_, _) => _PickNights(plan: plan, options: options, day: day),
  );
  if (pick == null || !context.mounted) return;
  final (at, nights) = pick;
  await ref
      .read(planProvider(planId).notifier)
      .addItem(nearbyStayBody(at, nights, p));
  if (!context.mounted) return;
  _said(
    context,
    'Your stay for ${_nights(nights)}. It waits in Bookings until you book it',
    planId,
    open ? at.day : 0,
  );
  onAdded?.call();
});

String _nights(int n) => '$n ${n == 1 ? 'night' : 'nights'}';

void _said(BuildContext context, String text, String planId, int openDay) {
  final router = openDay > 0 ? GoRouter.maybeOf(context) : null;
  hueToast(
    context,
    text,
    action: router == null ? null : 'Open',
    onAction: () => router?.push('/trips/plan/$planId?day=$openDay'),
  );
}

/// Keeps the trip loaded while a sheet is open, and says what went wrong.
Future<void> _onPlan(
  BuildContext context,
  WidgetRef ref,
  String planId,
  Future<void> Function(PlanView plan) call,
) async {
  final held = ref.listenManual(planProvider(planId), (_, _) {});
  final inSheet = ModalRoute.of(context) is PopupRoute;
  try {
    final plan = await ref.read(planProvider(planId).future);
    if (context.mounted) await call(plan);
  } catch (e) {
    if (context.mounted) sayFailed(context, hueError(e), inSheet: inSheet);
  } finally {
    held.close();
  }
}

class _DayChoice extends StatelessWidget {
  const _DayChoice({
    required this.day,
    required this.suggested,
    required this.onTap,
  });
  final PlanDay day;
  final bool suggested;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = day;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: suggested ? Hue.brand : Hue.ground,
                borderRadius: BorderRadius.circular(14),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  children: [
                    Text(
                      d.date.isEmpty ? 'Day' : d.dow,
                      style: Hue.body(
                        11,
                        color: suggested ? Colors.white : Hue.muted,
                      ),
                    ),
                    Text(
                      d.date.isEmpty ? '${d.n}' : d.num,
                      style: Hue.body(
                        16,
                        weight: FontWeight.w700,
                        color: suggested ? Colors.white : Hue.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Day ${d.n}, ${d.place}',
                    style: Hue.body(15, weight: FontWeight.w700),
                  ),
                  Text(
                    d.planned.isEmpty ? 'Free so far' : d.planned,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.body(13, color: Hue.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.add_rounded, color: Hue.link),
          ],
        ),
      ),
    );
  }
}

class _PickNights extends StatefulWidget {
  const _PickNights({
    required this.plan,
    required this.options,
    required this.day,
  });
  final PlanView plan;
  final List<OpenNights> options;
  final int day;

  @override
  State<_PickNights> createState() => _PickNightsState();
}

class _PickNightsState extends State<_PickNights> {
  late OpenNights _at =
      widget.options
          .where((o) => o.day <= widget.day && widget.day < o.day + o.nights)
          .firstOrNull ??
      widget.options.first;
  late int _count = _at.nights;

  @override
  Widget build(BuildContext context) {
    final a = widget.plan.answers;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final o in widget.options)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Semantics(
              selected: o == _at,
              button: true,
              child: HueCard(
                radius: 16,
                padding: const EdgeInsets.all(14),
                color: o == _at ? Hue.mint : Hue.white,
                onTap: () => setState(() {
                  _at = o;
                  _count = o.nights;
                }),
                child: Row(
                  children: [
                    HueTick(
                      done: o == _at,
                      off: Icons.radio_button_unchecked_rounded,
                      color: Hue.green,
                      offColor: Hue.faint,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_nights(o.nights)} from ${a.dayLabel(o.day)}',
                            style: Hue.body(15, weight: FontWeight.w700),
                          ),
                          Text(
                            o.insteadOf == null
                                ? '${o.place}, no stay yet'
                                : 'Instead of ${o.insteadOf!.title}, not booked yet',
                            style: Hue.body(13, color: Hue.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_at.nights > 1)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'How many of them?',
                    style: Hue.body(14, weight: FontWeight.w600),
                  ),
                ),
                HueCounter(
                  text: _nights(_count),
                  lessLabel: 'Fewer nights',
                  moreLabel: 'More nights',
                  onLess: _count > 1 ? () => setState(() => _count--) : null,
                  onMore: _count < _at.nights
                      ? () => setState(() => _count++)
                      : null,
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        HueButton(
          'Add as my stay',
          icon: Icons.hotel_rounded,
          onPressed: () => Navigator.of(context).pop((_at, _count)),
        ),
        const SizedBox(height: 8),
        Text(
          'This does not book it. Prices and rooms are on the partner sites.',
          textAlign: TextAlign.center,
          style: Hue.body(12, color: Hue.muted, height: 1.4),
        ),
      ],
    );
  }
}
