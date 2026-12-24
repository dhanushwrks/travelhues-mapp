import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/where.dart';
import '../account/account_screen.dart' show meProvider;
import '../india/india_shapes.dart' show indiaMapProvider, myTownProvider;
import '../onboarding/onboarding_kit.dart' show homeAirports;
import 'add_booking_sheet.dart';
import 'attachments.dart';
import 'book_with.dart';
import 'new_trip_screen.dart';
import 'plan_sheets.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'travel_booking.dart';

/// Getting there and back: by air abroad, and inside India also by train, bus,
/// their own car or a taxi.

IconData travelIcon(String mode) => switch (mode) {
  'Train' => Icons.train_rounded,
  'Bus' => Icons.directions_bus_rounded,
  'Drive' => Icons.directions_car_rounded,
  'Taxi' => Icons.local_taxi_rounded,
  _ => Icons.flight_rounded,
};

String _modeName(String mode) => mode == 'Drive' ? 'Drive yourself' : mode;

/// The ways to reach a destination. Known once its areas are.
final travelModesProvider = FutureProvider.autoDispose
    .family<List<String>, String>((ref, destination) async {
      if (destination.isEmpty) return const ['Flight'];
      await ref.watch(areasProvider(destination).future);
      return ref.read(plannerRepositoryProvider).modesTo[destination] ??
          const ['Flight'];
    });

/// "From Bengaluru by train", for the closed answer.
String gettingText(Getting g) => [
  if (g.from.isNotEmpty) 'From ${g.from}',
  if (g.mode.isNotEmpty)
    switch (g.mode) {
      'Drive' => 'by car',
      _ => 'by ${g.mode.toLowerCase()}',
    },
  if (g.overnight) 'overnight',
  if (g.arrive.isNotEmpty)
    g.arrive == 'Night' ? 'after midnight' : 'in the ${g.arrive.toLowerCase()}',
].join(' ');

/// Where they start, how they go, and when they get there and leave.
class GettingForm extends ConsumerStatefulWidget {
  const GettingForm({
    super.key,
    required this.destination,
    required this.value,
    required this.onChanged,
    required this.onDone,
  });
  final String destination;
  final Getting value;
  final ValueChanged<Getting> onChanged;
  final VoidCallback onDone;

  @override
  ConsumerState<GettingForm> createState() => _GettingFormState();
}

class _GettingFormState extends ConsumerState<GettingForm> {
  late final _town = TextEditingController(
    text: _chip(widget.value.from) ? '' : widget.value.from,
  );

  /// The town they are in now, as where the trip starts.
  Future<void> _here() async {
    if (ref.read(whereProvider) == null && !await askWhere(context, ref)) {
      return;
    }
    await ref.read(indiaMapProvider.future);
    if (!mounted) return;
    final town = ref.read(myTownProvider);
    if (town.isEmpty) {
      hueToast(context, 'We know no large town near you. Type yours below.');
      return;
    }
    _town.text = _chip(town) ? '' : town;
    widget.onChanged(widget.value.copyWith(from: town));
  }

  static bool _chip(String town) => homeAirports.any((a) => a.$2 == town);

  @override
  void dispose() {
    _town.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.value;
    final modes =
        ref.watch(travelModesProvider(widget.destination)).asData?.value ??
        const ['Flight'];
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: Text(text, style: Hue.body(14, weight: FontWeight.w700)),
    );
    // The night has its own words: after midnight there, late in the evening home.
    Widget part(String now, String night, ValueChanged<String> pick) =>
        HueChipWrap(
          options: ['Morning', 'Afternoon', 'Evening', night],
          isSelected: (v) => (v == night ? 'Night' : v) == now,
          onTap: (v) {
            final picked = v == night ? 'Night' : v;
            pick(picked == now ? '' : picked);
          },
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'All optional. Your trip starts when you arrive and ends when you leave.',
          style: Hue.body(13, color: Hue.muted, height: 1.4),
        ),
        label('Where do you start?'),
        HueChipWrap(
          options: [for (final a in homeAirports) a.$2],
          isSelected: (v) => v == g.from,
          onTap: (v) {
            _town.clear();
            FocusManager.instance.primaryFocus?.unfocus();
            widget.onChanged(g.copyWith(from: v == g.from ? '' : v));
          },
        ),
        const SizedBox(height: 8),
        if (g.from.isEmpty || g.from != ref.watch(myTownProvider))
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _here,
              icon: const Icon(Icons.near_me_outlined, size: 18),
              label: Text(
                'Use my location',
                style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
              ),
              style: TextButton.styleFrom(
                foregroundColor: Hue.link,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(44, 44),
              ),
            ),
          ),
        TextField(
          controller: _town,
          maxLength: 60,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          onChanged: (v) => widget.onChanged(g.copyWith(from: v.trim())),
          style: Hue.body(14),
          decoration: tripInput('Or type your town'),
        ),
        if (modes.length > 1) ...[
          label('How do you want to go?'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in modes)
                _ModeChip(
                  mode: m,
                  selected: g.mode == m,
                  onTap: () =>
                      widget.onChanged(g.copyWith(mode: g.mode == m ? '' : m)),
                ),
            ],
          ),
          if (g.mode.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Not sure? Niya suggests one and shows the others.',
                style: Hue.body(12, color: Hue.muted),
              ),
            ),
        ],
        const SizedBox(height: 14),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          activeTrackColor: Hue.brand,
          value: g.overnight,
          onChanged: (v) => widget.onChanged(g.copyWith(overnight: v)),
          title: Text(
            'I travel overnight',
            style: Hue.body(14, weight: FontWeight.w700),
          ),
          subtitle: Text(
            'Day 1 is the evening you leave home. You get there on day 2.',
            style: Hue.body(13, color: Hue.muted, height: 1.35),
          ),
        ),
        label('When do you get there?'),
        part(
          g.arrive,
          'After midnight',
          (v) => widget.onChanged(g.copyWith(arrive: v)),
        ),
        label('When do you leave on the last day?'),
        part(
          g.leave,
          'Late evening',
          (v) => widget.onChanged(g.copyWith(leave: v)),
        ),
        const SizedBox(height: 14),
        HueButton(
          'Done',
          secondary: g.empty,
          onPressed: () {
            FocusManager.instance.primaryFocus?.unfocus();
            widget.onDone();
          },
        ),
      ],
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.mode,
    required this.selected,
    required this.onTap,
  });
  final String mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: _modeName(mode),
    excludeSemantics: true,
    child: Material(
      color: selected ? Hue.brand : Hue.white,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? Hue.brand : Hue.line),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                travelIcon(mode),
                size: 18,
                color: selected ? Colors.white : Hue.ink2,
              ),
              const SizedBox(width: 6),
              Text(
                mode,
                style: Hue.body(
                  14,
                  weight: FontWeight.w600,
                  color: selected ? Colors.white : Hue.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The town in their profile, or the one they are in, so nobody types it twice.
Future<String> homeTown(WidgetRef ref) async {
  try {
    final me = await ref.read(meProvider.future);
    if (me != null && me.homeCity.isNotEmpty) return me.homeCity;
    final home = homeAirports
        .where((a) => a.$1 == me?.homeAirport)
        .firstOrNull;
    if (home != null) return home.$2;
    // Where they are, once they shared it.
    if (ref.read(whereProvider) == null) return '';
    await ref.read(indiaMapProvider.future);
    final town = ref.read(myTownProvider);
    return town;
  } catch (_) {
    return '';
  }
}

/// The first or last line of a draft: how they get there, or home.
class JourneyRow extends StatelessWidget {
  const JourneyRow({
    super.key,
    required this.leg,
    required this.there,
    required this.onPick,
    this.leaving = false,
  });

  /// They only leave home on this day and get there on the next one.
  final bool leaving;
  final DraftLeg leg;
  final bool there;
  final ValueChanged<String> onPick;

  Future<void> _change(BuildContext context) async {
    final picked = await showHueSheet<String>(
      context,
      title: there ? 'How do you get there?' : 'How do you get home?',
      sub: 'Times are estimates. Check them before you book.',
      builder: (c, _) =>
          WayList(ways: leg.ways, mode: leg.mode, onTap: Navigator.of(c).pop),
    );
    if (picked != null) onPick(picked);
  }

  @override
  Widget build(BuildContext context) {
    final way = leg.way;
    if (way == null) return const SizedBox.shrink();
    final others = leg.ways.length > 1;
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 6, right: 8),
      child: Material(
        color: Hue.mint,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: others ? () => _change(context) : null,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(travelIcon(way.mode), size: 22, color: Hue.green),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        leaving
                            ? 'YOU LEAVE HOME'
                            : there
                            ? 'ARRIVAL'
                            : 'DEPARTURE',
                        style: Hue.label(color: Hue.green),
                      ),
                      Text(
                        way.title,
                        style: Hue.body(14, weight: FontWeight.w700),
                      ),
                      if (way.sub.isNotEmpty)
                        Text(
                          way.sub,
                          style: Hue.body(12, color: Hue.ink2, height: 1.35),
                        ),
                    ],
                  ),
                ),
                if (others) ...[
                  const SizedBox(width: 8),
                  Text(
                    'Change',
                    style: Hue.body(
                      13,
                      weight: FontWeight.w700,
                      color: Hue.link,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Every way to go, with the usual time.
class WayList extends StatelessWidget {
  const WayList({
    super.key,
    required this.ways,
    required this.mode,
    required this.onTap,
  });
  final List<TravelWay> ways;
  final String mode;
  final ValueChanged<String>? onTap;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final w in ways)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Semantics(
            button: true,
            selected: w.mode == mode,
            child: HueCard(
              padding: const EdgeInsets.all(12),
              color: w.mode == mode ? Hue.mint : Hue.white,
              onTap: onTap == null
                  ? null
                  : () {
                      HapticFeedback.selectionClick();
                      onTap!(w.mode);
                    },
              child: Row(
                children: [
                  Icon(
                    travelIcon(w.mode),
                    size: 22,
                    color: w.mode == mode ? Hue.green : Hue.ink2,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _modeName(w.mode),
                          style: Hue.body(15, weight: FontWeight.w700),
                        ),
                        if (w.about.isNotEmpty)
                          Text(
                            w.about,
                            style: Hue.body(12, color: Hue.muted, height: 1.35),
                          ),
                      ],
                    ),
                  ),
                  if (w.mode == mode)
                    Icon(
                      Icons.check_circle_rounded,
                      size: 20,
                      color: Hue.green,
                    ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}

/// On a saved trip: pick a way, look it up, and say it is booked.
Future<void> showJourney(
  BuildContext context,
  WidgetRef ref,
  PlanView plan,
  String leg,
) async {
  final next = await showHueSheet<String>(
    context,
    title: leg == 'home' ? 'Getting home' : 'Getting there',
    sub: 'Pick a way. You can change it until it is booked.',
    builder: (_, _) => _Journey(planId: plan.summary.id, leg: leg),
  );
  if (next == null || !context.mounted) return;
  final fresh = ref.read(planProvider(plan.summary.id)).value ?? plan;
  await journeyBooked(context, ref, fresh, leg, next);
}

/// Booked: a flight or train ticket is added, anything else is ticked off.
Future<void> journeyBooked(
  BuildContext context,
  WidgetRef ref,
  PlanView plan,
  String leg,
  String mode,
) async {
  if (mode == 'Flight' || mode == 'Train') {
    return showAddBooking(
      context,
      ref,
      plan,
      kind: mode,
      day: leg == 'home' ? plan.days.length : 1,
    );
  }
  try {
    await ref
        .read(planProvider(plan.summary.id).notifier)
        .setJourney(leg, mode, booked: true);
    if (context.mounted) {
      hueToast(context, 'Marked as booked. Open it to add the ticket.');
    }
  } catch (e) {
    if (context.mounted) hueToast(context, hueError(e));
  }
}

class _Journey extends ConsumerStatefulWidget {
  const _Journey({required this.planId, required this.leg});
  final String planId;
  final String leg;

  @override
  ConsumerState<_Journey> createState() => _JourneyState();
}

class _JourneyState extends ConsumerState<_Journey> {
  bool _busy = false;

  Future<void> _pick(String mode) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(planProvider(widget.planId).notifier)
          .setJourney(widget.leg, mode);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(planProvider(widget.planId)).asData?.value;
    if (plan == null) return const HueLoading(height: 220);
    final item = plan.days
        .expand((d) => d.items)
        .where((i) => i.leg == widget.leg)
        .firstOrNull;
    final open = plan.todo.where((t) => t.leg == widget.leg).firstOrNull;
    final mode = item?.mode ?? '';
    final ways = item != null && item.ways.isNotEmpty
        ? item.ways
        : [
            for (final m in open?.modes ?? const ['Flight']) TravelWay(mode: m),
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WayList(ways: ways, mode: mode, onTap: _busy ? null : _pick),
        if (item != null && !_busy) ...[
          const SizedBox(height: 6),
          JourneyHelp(plan: plan, item: item),
          if (mode != 'Drive') ...[
            const SizedBox(height: 10),
            HueButton(
              mode == 'Flight' || mode == 'Train'
                  ? 'I booked it: add my ticket'
                  : 'It is booked',
              icon: Icons.check_rounded,
              onPressed: () => Navigator.of(context).pop(mode),
            ),
          ],
        ],
      ],
    );
  }
}

/// Where to look up and book the way that is picked.
class JourneyHelp extends StatelessWidget {
  const JourneyHelp({super.key, required this.plan, required this.item});
  final PlanView plan;
  final PlanItem item;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (item.mode == 'Flight')
        HueButton(
          'Find flights',
          icon: Icons.flight_rounded,
          secondary: true,
          onPressed: () async {
            if (await showFlightSheet(context, plan) && context.mounted) {
              Navigator.of(context).pop('Flight');
            }
          },
        ),
      if (item.mode == 'Train')
        HueButton(
          'Book on IRCTC, the official site',
          icon: Icons.open_in_new_rounded,
          secondary: true,
          onPressed: () => openExternal(context, 'https://www.irctc.co.in/'),
        ),
      if (item.mode == 'Taxi' && item.bookAt.isNotEmpty)
        BookWith(
          links: item.bookAt,
          title: 'Book a ride',
          surface: 'journey',
          tripId: plan.summary.id,
          itemId: item.id,
        ),
      if (item.mapUrl.isNotEmpty) ...[
        if (item.mode == 'Train' || item.mode == 'Taxi')
          const SizedBox(height: 8),
        HueButton(
          item.mode == 'Train' || item.mode == 'Bus'
              ? 'See routes and times on Google Maps'
              : 'See the road on Google Maps',
          icon: Icons.map_outlined,
          secondary: true,
          onPressed: () => openExternal(context, item.mapUrl),
        ),
      ],
    ],
  );
}
