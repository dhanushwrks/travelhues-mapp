import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import 'plan_extras.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'travel_booking.dart';

/// Sheets that add to a saved plan: ideas from the agent, ways to get around,
/// flights, stays, and changes to the route.

List<RouteStop> routeOf(PlanView plan) => [
  for (final s in plan.stops) (place: s.place, nights: s.nights),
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
      await controller.addFile(added, f.fileName, f.dataUrl);
    }
  }
}

/// Ideas for one day: say what you feel like, tick what you want.
class DayIdeas extends ConsumerStatefulWidget {
  const DayIdeas({
    super.key,
    required this.planId,
    required this.day,
    required this.onAdd,
  });
  final String planId;
  final PlanDay day;
  final Future<void> Function(List<Map<String, dynamic>> items) onAdd;

  @override
  ConsumerState<DayIdeas> createState() => _DayIdeasState();
}

class _DayIdeasState extends ConsumerState<DayIdeas> {
  final _ask = TextEditingController();
  bool _busy = false;
  bool _adding = false;
  Object? _error;
  ({bool fromAi, List<DraftItem> ideas})? _found;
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
          decoration: tripInput(
            'What do you feel like? You can leave it empty',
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
            const SampleNote(
              'The assistant is not available right now. These are from our own list and do not use what you typed.',
            ),
          if (found.ideas.isEmpty)
            Text(
              'No new ideas for this place. Try a search instead.',
              style: Hue.body(13, color: Hue.muted),
            ),
          for (final i in found.ideas)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              activeColor: Hue.green,
              value: _ticked.contains(i),
              onChanged: (v) => setState(
                () => v == true ? _ticked.add(i) : _ticked.remove(i),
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
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: HueCard(
                          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                          child: Row(
                            children: [
                              KindMark(
                                plannerItemKinds.contains(o.kind)
                                    ? o.kind
                                    : 'Commute',
                                size: 36,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      o.mode,
                                      style: Hue.body(
                                        14,
                                        weight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      o.sub,
                                      style: Hue.body(12, color: Hue.muted),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Directions for ${o.title}',
                                icon: const Icon(
                                  Icons.directions_outlined,
                                  color: Hue.ink2,
                                ),
                                onPressed: () => openExternal(context, o.url),
                              ),
                              IconButton(
                                tooltip: 'Add ${o.title}',
                                icon: const Icon(
                                  Icons.add_circle_outline_rounded,
                                  color: Hue.green,
                                ),
                                onPressed: () => widget.onAdd({
                                  'day': widget.day.n,
                                  'kind': o.kind,
                                  'title': o.title,
                                  'sub': o.sub,
                                  'source': 'search',
                                }),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 10),
                  ],
                  if (groups.isNotEmpty) ...[
                    Text(
                      'Times are typical. Check the live ones on Google Maps.',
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

/// "Yes, booked" or "Not yet" for flights, on a saved plan.
Future<List<TripBooking>?> showFlightSheet(
  BuildContext context,
  PlanView plan,
) => showHueSheet<List<TripBooking>>(
  context,
  title: 'Your flights',
  builder: (_, _) => _FlightSheet(plan: plan),
);

class _FlightSheet extends StatefulWidget {
  const _FlightSheet({required this.plan});
  final PlanView plan;

  @override
  State<_FlightSheet> createState() => _FlightSheetState();
}

class _FlightSheetState extends State<_FlightSheet> {
  String have = '';
  final draft = FlightDraft();
  late String from = widget.plan.homeAirport.isEmpty
      ? 'BLR'
      : widget.plan.homeAirport;
  String picked = '';
  List<TripBooking> fare = const [];

  @override
  Widget build(BuildContext context) {
    final a = widget.plan.answers;
    final ready = have == 'yes' ? draft.ready : have == 'no' && fare.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BigChoice(
          value: have,
          options: const [
            (
              'yes',
              Icons.airplane_ticket_outlined,
              'Yes, booked',
              'Email, ticket or PNR',
            ),
            (
              'no',
              Icons.travel_explore_rounded,
              'Not yet',
              'Show me some options',
            ),
          ],
          onChanged: (v) => setState(() => have = v),
        ),
        const SizedBox(height: 16),
        if (have == 'yes')
          BookedFlightForm(
            draft: draft,
            answers: a,
            onChanged: () => setState(() {}),
          ),
        if (have == 'no')
          FlightOptionsView(
            answers: a,
            from: from,
            picked: picked,
            onFrom: (v) => setState(() {
              from = v;
              picked = '';
              fare = const [];
            }),
            onPick: (id, bookings) => setState(() {
              picked = id;
              fare = bookings;
            }),
          ),
        if (have.isNotEmpty) ...[
          const SizedBox(height: 16),
          HueButton(
            'Add to my plan',
            onPressed: !ready
                ? null
                : () => Navigator.of(context).pop(
                    have == 'yes'
                        ? draft.toBookings(a, widget.plan.stops.first.place)
                        : fare,
                  ),
          ),
        ],
      ],
    );
  }
}

/// A stay for some nights: already booked, or picked from the list.
Future<TripBooking?> showStaySheet(
  BuildContext context,
  PlanView plan, {
  required String place,
  required int day,
  required int nights,
}) async {
  final choice = await showHueSheet<Object>(
    context,
    title: 'Stay in $place',
    sub:
        '$nights ${nights == 1 ? 'night' : 'nights'} from ${plan.answers.dayLabel(day)}',
    builder: (sheetContext, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HueButton(
          'I already booked it',
          icon: Icons.hotel_rounded,
          onPressed: () => Navigator.of(sheetContext).pop('booked'),
        ),
        const SizedBox(height: 18),
        Text('OR FIND ONE', style: Hue.label()),
        const SizedBox(height: 8),
        StayOptionsView(
          answers: plan.answers,
          place: place,
          day: day,
          nights: nights,
          picked: '',
          onPick: (b) => Navigator.of(sheetContext).pop(b),
        ),
      ],
    ),
  );
  if (choice is TripBooking) return choice;
  if (choice != 'booked' || !context.mounted) return null;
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
  List<TripArea> known,
) => showHueSheet<List<Map<String, dynamic>>>(
  context,
  title: 'Places and nights',
  sub: 'Drag to change the order.',
  builder: (_, _) => _RouteEditor(plan: plan, known: known),
);

class _RouteEditor extends StatefulWidget {
  const _RouteEditor({required this.plan, required this.known});
  final PlanView plan;
  final List<TripArea> known;

  @override
  State<_RouteEditor> createState() => _RouteEditorState();
}

class _RouteEditorState extends State<_RouteEditor> {
  late List<({String id, String place, int nights})> stops = [
    for (final s in widget.plan.stops)
      (id: s.id, place: s.place, nights: s.nights),
  ];
  final _own = TextEditingController();

  int get _days => stops.fold(0, (a, s) => a + s.nights) + 1;

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  void _add(String place, int nights) {
    if (place.isEmpty || stops.length >= 12) return;
    // A trip that only says "Thailand" gets its first real place here.
    final only = stops.length == 1 ? stops.first : null;
    final vague = only != null && only.place == widget.plan.summary.destination;
    setState(() {
      stops = vague
          ? [(id: only.id, place: place, nights: only.nights)]
          : [...stops, (id: '', place: place, nights: nights)];
      _own.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final before = widget.plan.days.length;
    final more = widget.known.where(
      (a) => !stops.any((s) => s.place == a.name),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          onReorder: (from, to) => setState(() {
            final next = [...stops];
            final row = next.removeAt(from);
            next.insert(to > from ? to - 1 : to, row);
            stops = next;
          }),
          children: [
            for (final (i, s) in stops.indexed)
              Padding(
                key: ValueKey('${s.id}-${s.place}-$i'),
                padding: const EdgeInsets.only(bottom: 8),
                child: HueCard(
                  padding: const EdgeInsets.fromLTRB(6, 6, 4, 6),
                  child: Row(
                    children: [
                      ReorderableDragStartListener(
                        index: i,
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(
                            Icons.drag_handle_rounded,
                            color: Hue.faint,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          s.place,
                          style: Hue.body(14, weight: FontWeight.w700),
                        ),
                      ),
                      HueCounter(
                        text:
                            '${s.nights} ${s.nights == 1 ? 'night' : 'nights'}',
                        lessLabel: 'Fewer nights in ${s.place}',
                        moreLabel: 'More nights in ${s.place}',
                        onLess: s.nights > 1 ? () => _nights(i, -1) : null,
                        onMore: _days < Answers.maxDays
                            ? () => _nights(i, 1)
                            : null,
                      ),
                      IconButton(
                        tooltip: 'Remove ${s.place}',
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: Hue.muted,
                        ),
                        onPressed: stops.length > 1
                            ? () => setState(
                                () => stops = [...stops]..removeAt(i),
                              )
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        if (more.isNotEmpty) ...[
          Text('ADD A PLACE', style: Hue.label()),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in more)
                HueChip(
                  a.name,
                  selected: false,
                  onTap: () => _add(a.name, a.nights),
                ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        TextField(
          controller: _own,
          maxLength: 80,
          onSubmitted: (v) => _add(v.trim(), 2),
          style: Hue.body(14),
          decoration: tripInput('Another town or island').copyWith(
            suffixIcon: IconButton(
              tooltip: 'Add this place',
              icon: const Icon(Icons.add_rounded, color: Hue.green),
              onPressed: () => _add(_own.text.trim(), 2),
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
          onPressed: _days > Answers.maxDays
              ? null
              : () => Navigator.of(context).pop([
                  for (final s in stops)
                    {
                      if (s.id.isNotEmpty) 'id': s.id,
                      'place': s.place,
                      'nights': s.nights,
                    },
                ]),
        ),
      ],
    );
  }

  void _nights(int i, int by) => setState(
    () => stops = [
      for (final (k, s) in stops.indexed)
        (id: s.id, place: s.place, nights: k == i ? s.nights + by : s.nights),
    ],
  );
}
