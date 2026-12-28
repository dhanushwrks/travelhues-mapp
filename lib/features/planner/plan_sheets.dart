import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/voice.dart';
import '../../shared/hue/hue_pickers.dart';
import '../reels/wishlist.dart';
import 'add_to_day.dart';
import 'between_items.dart';
import 'nearby_rail.dart';
import 'place_about.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'route_list.dart';
import 'travel_booking.dart';
import 'where_picker.dart';

/// Sheets that add to a saved plan: ideas from the agent, ways to get around,
/// flights, stays, and changes to the route.

List<RouteStop> routeOf(PlanView plan) => [
  for (final s in plan.stops)
    RouteStop(
      id: s.id,
      place: s.place,
      nights: s.nights,
      country: s.country,
      overnight: s.overnight,
      early: s.early,
    ),
];

/// Saves bookings on the open plan and uploads their tickets.
Future<void> saveBookings(
  WidgetRef ref,
  String planId,
  List<TripBooking> bookings,
) async {
  final controller = ref.read(planProvider(planId).notifier);
  Set<String> ids() => {
    for (final d
        in ref.read(planProvider(planId)).asData?.value.days ??
            const <PlanDay>[])
      for (final i in d.items) i.id,
  };
  for (final b in bookings) {
    final before = ids();
    await controller.addItem({...b.body}..remove('key'));
    if (b.files.isEmpty) continue;
    final added = ids().difference(before).firstOrNull;
    if (added == null) continue;
    for (final f in b.files) {
      await controller.addFile('items/$added', f.fileName, f.dataUrl);
    }
  }
}

/// Ideas for one day: say what you feel like, tick what you want.
class DayIdeas extends ConsumerStatefulWidget {
  const DayIdeas({
    super.key,
    required this.planId,
    required this.day,
    required this.destination,
    required this.onAdd,
  });
  final String planId;
  final PlanDay day;
  final String destination;
  final Future<void> Function(List<Map<String, dynamic>> items) onAdd;

  @override
  ConsumerState<DayIdeas> createState() => _DayIdeasState();
}

class _DayIdeasState extends ConsumerState<DayIdeas> {
  final _ask = TextEditingController();
  bool _busy = false;
  bool _adding = false;
  Object? _error;
  ({bool fromAi, AiStop? stopped, List<DraftItem> ideas})? _found;
  final _ticked = <DraftItem>{};

  @override
  void dispose() {
    _ask.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final found = await ref
          .read(plannerRepositoryProvider)
          .dayIdeas(widget.planId, widget.day.n, _ask.text.trim());
      if (!mounted) return;
      setState(() {
        _found = found;
        _ticked.clear();
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  PlaceAsk _about(DraftItem i) => PlaceAsk(
    name: i.title,
    place: widget.day.place,
    destination: widget.destination,
    kind: i.kind,
  );

  /// What it is like there, before it is ticked.
  void _look(DraftItem i) => showHueSheet<void>(
    context,
    title: i.title,
    sub: widget.day.place,
    mark: SaveHeart(Wish.ask(_about(i))),
    builder: (_, _) =>
        PlaceAbout(ask: _about(i), date: DateTime.tryParse(widget.day.date)),
    footer: _ticked.contains(i)
        ? null
        : (sheetContext) => HueButton(
            'Tick this one',
            icon: Icons.check_rounded,
            onPressed: () {
              Navigator.of(sheetContext).pop();
              setState(() => _ticked.add(i));
            },
          ),
  );

  @override
  Widget build(BuildContext context) {
    final found = _found;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _ask,
          onChanged: (_) => setState(() {}),
          minLines: 1,
          maxLines: 3,
          maxLength: 300,
          style: Hue.body(14),
          decoration: tripInput('What do you feel like? You can leave it empty')
              .copyWith(
                suffixIcon: VoiceButton(
                  controller: _ask,
                  onChanged: () => setState(() {}),
                ),
              ),
        ),
        const SizedBox(height: 10),
        HueChipWrap(
          options: const [
            'Something slow',
            'Local food',
            'Rainy day',
            'Good with kids',
            'Evening out',
          ],
          isSelected: (v) => _ask.text == v,
          onTap: (v) => setState(() => _ask.text = v),
        ),
        const SizedBox(height: 12),
        HueButton(
          found == null ? 'Get ideas' : 'Get other ideas',
          icon: Icons.auto_awesome_rounded,
          secondary: found != null,
          busy: _busy,
          onPressed: _load,
        ),
        const SizedBox(height: 10),
        if (_error != null) HueError(error: _error!, onRetry: _load),
        if (found != null) ...[
          if (!found.fromAi)
            InfoNote(
              '${found.stopped?.message ?? 'Niya is not available right now.'} These are from our own list and do not use what you typed.',
            ),
          if (found.ideas.isEmpty)
            Text(
              'No new ideas for this place. Try a search instead.',
              style: Hue.body(13, color: Hue.muted),
            ),
          for (final i in found.ideas)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              activeColor: Hue.brand,
              value: _ticked.contains(i),
              onChanged: (v) => setState(
                () => v == true ? _ticked.add(i) : _ticked.remove(i),
              ),
              secondary: IconButton(
                tooltip: 'About ${i.title}',
                onPressed: () => _look(i),
                icon: Icon(Icons.info_outline_rounded, color: Hue.link),
              ),
              title: Text(
                [if (i.time.isNotEmpty) i.time, i.title].join('  '),
                style: Hue.body(14, weight: FontWeight.w700),
              ),
              subtitle: i.sub.isEmpty
                  ? null
                  : Text(i.sub, style: Hue.body(12, color: Hue.muted)),
            ),
          if (found.ideas.isNotEmpty)
            HueButton(
              _ticked.isEmpty
                  ? 'Tick what you like'
                  : 'Add ${_ticked.length} to ${widget.day.label}',
              busy: _adding,
              onPressed: _ticked.isEmpty
                  ? null
                  : () async {
                      setState(() => _adding = true);
                      await widget.onAdd([
                        for (final i in found.ideas)
                          if (_ticked.contains(i)) i.toItem(widget.day.n),
                      ]);
                      if (mounted) setState(() => _adding = false);
                    },
            ),
        ],
      ],
    );
  }
}

final _commutesProvider = FutureProvider.autoDispose
    .family<List<CommuteGroup>, ({String planId, int day})>(
      (ref, key) =>
          ref.watch(plannerRepositoryProvider).commutes(key.planId, key.day),
    );

/// Ways to get into this place and between its pinned stops, with directions.
class GettingAround extends ConsumerStatefulWidget {
  const GettingAround({
    super.key,
    required this.planId,
    required this.day,
    required this.onAdd,
  });
  final String planId;
  final PlanDay day;
  final Future<void> Function(Map<String, dynamic> item) onAdd;

  @override
  ConsumerState<GettingAround> createState() => _GettingAroundState();
}

class _GettingAroundState extends ConsumerState<GettingAround> {
  final _own = TextEditingController();
  String _time = '';

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final key = (planId: widget.planId, day: widget.day.n);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ref
            .watch(_commutesProvider(key))
            .when(
              loading: () => const HueLoading(height: 140),
              error: (e, _) => HueError(
                error: e,
                onRetry: () => ref.invalidate(_commutesProvider(key)),
              ),
              data: (groups) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (groups.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Add two places from Search to this day and we show how to get from one to the next.',
                        style: Hue.body(13, color: Hue.muted, height: 1.45),
                      ),
                    ),
                  for (final g in groups) ...[
                    Text(
                      '${g.from} to ${g.to}',
                      style: Hue.body(15, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    for (final o in g.options)
                      WayCard(
                        way: o,
                        onAdd: () => widget.onAdd(wayBody(widget.day.n, o)),
                      ),
                    const SizedBox(height: 10),
                  ],
                  if (groups.isNotEmpty) ...[
                    Text(
                      [
                        'Times are typical. Check the live ones on Google Maps.',
                        costWords([for (final g in groups) ...g.options]),
                      ].where((t) => t.isNotEmpty).join(' '),
                      style: Hue.body(11, color: Hue.muted),
                    ),
                    const SizedBox(height: 14),
                  ],
                ],
              ),
            ),
        Text('SOMETHING ELSE', style: Hue.label()),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: TextField(
                controller: _own,
                onChanged: (_) => setState(() {}),
                maxLength: 160,
                style: Hue.body(14),
                decoration: tripInput('Cab to the airport'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: TimeField(
                label: 'Time',
                value: _time,
                onChanged: (v) => setState(() => _time = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        HueButton(
          'Add to this day',
          secondary: true,
          onPressed: _own.text.trim().isEmpty
              ? null
              : () => widget.onAdd({
                  'day': widget.day.n,
                  'kind': 'Commute',
                  'title': _own.text.trim(),
                  'time': _time,
                  'source': 'note',
                }),
        ),
      ],
    );
  }
}

/// Flights that are not booked yet: where to look. True when they are booked
/// and ready to be added.
Future<bool> showFlightSheet(BuildContext context, PlanView plan) async =>
    await showHueSheet<bool>(
      context,
      title: 'Find flights',
      sub: 'Your route and dates are filled in for you.',
      builder: (_, _) => _FlightSheet(plan: plan),
    ) ??
    false;

class _FlightSheet extends StatefulWidget {
  const _FlightSheet({required this.plan});
  final PlanView plan;

  @override
  State<_FlightSheet> createState() => _FlightSheetState();
}

class _FlightSheetState extends State<_FlightSheet> {
  late String from = widget.plan.homeAirport.isEmpty
      ? 'BLR'
      : widget.plan.homeAirport;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FindFlights(
        answers: widget.plan.answers,
        from: from,
        tripId: widget.plan.summary.id,
        onFrom: (v) => setState(() => from = v),
      ),
      const SizedBox(height: 16),
      HueButton(
        'I booked them: add my tickets',
        icon: Icons.airplane_ticket_outlined,
        onPressed: () => Navigator.of(context).pop(true),
      ),
    ],
  );
}

/// A stay for some nights: where to look, then the booking.
Future<TripBooking?> showStaySheet(
  BuildContext context,
  WidgetRef ref,
  PlanView plan, {
  required String place,
  required int day,
  required int nights,
}) async {
  NearbyPlace? picked;
  // They land before check-in and want the room from the night before.
  final before = plan.todo.any(
    (t) => t.kind == 'Stay' && t.day == day && t.nightBefore,
  );
  final booked = await showHueSheet<bool>(
    context,
    title: 'Stay in $place',
    sub:
        '$nights ${nights == 1 ? 'night' : 'nights'} from ${plan.answers.dayLabel(day)}${before ? ', plus the night before' : ''}, ${plan.answers.people}',
    builder: (sheetContext, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FindStays(
          answers: plan.answers,
          place: place,
          day: day,
          nights: nights,
          tripId: plan.summary.id,
        ),
        const SizedBox(height: 16),
        HueButton(
          'I booked it: add my stay',
          icon: Icons.hotel_rounded,
          onPressed: () => Navigator.of(sheetContext).pop(true),
        ),
        NearbyRail(
          ask: NearbyAsk.of(plan, 'stay', place, day: day, nights: nights),
          surface: 'find-stay-nearby',
          title: 'Popular stays in $place',
          tripId: plan.summary.id,
          onAdd: (p) async {
            picked = p;
            Navigator.of(sheetContext).pop(false);
          },
        ),
      ],
    ),
  );
  if (!context.mounted) return null;
  if (picked case final p?) {
    await addStay(context, ref, plan.summary.id, p, place: place, day: day);
  }
  if (booked != true || !context.mounted) return null;
  return showBookedStaySheet(
    context,
    answers: plan.answers,
    route: routeOf(plan),
    day: day,
    nights: nights,
  );
}

/// Add, remove, reorder and resize the places of a trip.
Future<List<Map<String, dynamic>>?> showRouteSheet(
  BuildContext context,
  PlanView plan,
) => showHueSheet<List<Map<String, dynamic>>>(
  context,
  title: 'Places and nights',
  sub: 'Drag to change the order. A place can be on the trip twice.',
  builder: (_, _) => _RouteEditor(plan: plan),
);

class _RouteEditor extends ConsumerStatefulWidget {
  const _RouteEditor({required this.plan});
  final PlanView plan;

  @override
  ConsumerState<_RouteEditor> createState() => _RouteEditorState();
}

class _RouteEditorState extends ConsumerState<_RouteEditor> {
  late List<RouteStop> stops = routeOf(widget.plan);
  late List<String> countries = widget.plan.summary.countries.isEmpty
      ? [widget.plan.summary.destination]
      : widget.plan.summary.countries;
  bool _adding = false;

  int get _days => nightsOf(stops) + 1;

  /// A day trip starts from the place before it, so it cannot come first.
  List<RouteStop> _startWithNight(List<RouteStop> route) => [
    for (final (i, s) in route.indexed)
      i == 0 && s.nights == 0 ? s.copyWith(nights: 1) : s,
  ];

  void _add(TripArea area) {
    if (stops.length >= maxTripPlaces) {
      return hueToast(context, 'Up to $maxTripPlaces places a trip');
    }
    // A trip that only says "Thailand" gets its first real place here.
    final only = stops.length == 1 ? stops.first : null;
    final vague = only != null && only.place == widget.plan.summary.destination;
    final last = stops.last;
    if (!vague && last.place == area.name && last.country == area.country) {
      // Tapped twice in a row: they changed their mind.
      if (last.id.isEmpty && stops.length > 1) {
        return setState(() => stops = [...stops]..removeLast());
      }
      return hueToast(context, '${area.name} is your last place already');
    }
    final next = RouteStop(
      id: vague ? only.id : '',
      place: area.name,
      nights: vague ? only.nights : area.nights,
      country: area.country,
    );
    setState(() => stops = vague ? [next] : [...stops, next]);
  }

  @override
  Widget build(BuildContext context) {
    final before = widget.plan.lastDay;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RouteList(
          stops: stops,
          fromHome: true,
          keepOne: true,
          canAdd: _days < Answers.maxDays,
          onMove: (from, to) => setState(() {
            final next = [...stops];
            next.insert(to, next.removeAt(from));
            stops = _startWithNight(next);
          }),
          onNights: (i, n) => setState(
            () => stops = [
              for (final (k, s) in stops.indexed)
                k == i
                    ? s.copyWith(nights: n, overnight: n == 0 ? false : null)
                    : s,
            ],
          ),
          onOvernight: (i) => setState(() => stops = turnNight(stops, i)),
          onRemove: (i) =>
              setState(() => stops = _startWithNight([...stops]..removeAt(i))),
        ),
        const SizedBox(height: 6),
        Text('ADD A PLACE', style: Hue.label()),
        for (final c in countries)
          CountryAreas(
            country: c,
            titled: countries.length > 1,
            picked: [
              for (final s in stops)
                TripArea(
                  name: s.place,
                  country: s.country.isEmpty ? countries.first : s.country,
                ),
            ],
            onTap: _add,
          ),
        const SizedBox(height: 10),
        OwnPlace(
          countries: countries,
          onAdd: (name, country) => _add(knownArea(ref, name, country)),
        ),
        if (_adding) ...[
          const SizedBox(height: 12),
          CountryPicker(
            taken: countries,
            onPick: (names) => setState(() {
              countries = {...countries, ...names}.toList();
              _adding = false;
            }),
          ),
        ] else if (countries.length < maxTripCountries)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _adding = true),
              style: TextButton.styleFrom(
                foregroundColor: Hue.link,
                minimumSize: const Size(0, 44),
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(
                'Add a country',
                style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
              ),
            ),
          ),
        const SizedBox(height: 12),
        Text(
          _days == before
              ? '$_days days, the same as now.'
              : _days < before
              ? '$_days days, ${before - _days} fewer than now. Things on the dropped days move to the last day.'
              : '$_days days, ${_days - before} more than now.',
          style: Hue.body(
            13,
            color: _days == before ? Hue.muted : Hue.warn,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 10),
        HueButton(
          'Save places',
          onPressed: _days > Answers.maxDays || _days < 2
              ? null
              : () =>
                    Navigator.of(context)
                        .pop([for (final s in stops) s.toJson()]),
        ),
      ],
    );
  }
}
