import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_pickers.dart';
import '../trips/shared_booking.dart';
import 'add_booking_sheet.dart';
import 'add_to_day.dart';
import 'ask_sheet.dart';
import 'between_items.dart';
import 'attachments.dart' show hueField;
import 'book_with.dart';
import 'day_drag.dart';
import 'nearby_rail.dart';
import 'new_trip_screen.dart' show areasProvider;
import 'plan_extras.dart';
import 'plan_map.dart';
import 'plan_overview.dart';
import 'plan_sheets.dart';
import 'plan_steps.dart';
import 'before_you_go.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_widgets.dart';
import 'share_trip_sheet.dart';
import 'travel_booking.dart';

/// The trip: every day in one scroll, all bookings in one place, the people
/// on it, and an assistant that can change it.
class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({
    super.key,
    required this.id,
    this.tab = 'Plan',
    this.day,
    this.ask,
    this.add = false,
  });
  final String id;

  /// Opens "Add a booking" right away.
  final bool add;
  final String tab;

  /// The day to open on. Null: the overview, or today during the trip.
  final int? day;

  /// Opens the assistant; with text, it asks that right away.
  final String? ask;

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen>
    with WidgetsBindingObserver {
  late String tab = widget.tab;

  /// 0 is the overview, the page before Day 1.
  late int day = widget.day ?? 0;
  bool wholeTrip = true;

  /// The day that adding and asking work on.
  int get _onDay => day < 1 ? 1 : day;

  final _scroll = ScrollController();
  final _strip = ScrollController();
  final _listKey = GlobalKey();
  final _dayKeys = <int, GlobalKey>{};

  late final _drag = DayDrag(
    scroll: _scroll,
    dayKey: (n) => _dayKeys.putIfAbsent(n, GlobalKey.new),
    onDrop: _drop,
  );

  /// Set while a tap scrolls to a day, so passing other days does not count.
  bool _jumping = false;
  bool _opened = false;
  Timer? _refresh;
  bool _awake = true;

  PlanController get _plan => ref.read(planProvider(widget.id).notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_followScroll);
    // A partner's changes show up by themselves.
    _refresh = Timer.periodic(const Duration(seconds: 30), (_) {
      final share = ref
          .read(planProvider(widget.id))
          .asData
          ?.value
          .summary
          .share;
      if (_awake && (share?.shared ?? false)) _plan.refreshQuietly();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _awake = state == AppLifecycleState.resumed;
    if (_awake && ref.read(planProvider(widget.id)).hasValue) {
      _plan.refreshQuietly();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refresh?.cancel();
    _drag.dispose();
    _scroll.dispose();
    _strip.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() call, [String? done]) async {
    try {
      await call();
      ref.invalidate(dayOffersProvider);
      if (done != null && mounted) hueToast(context, done);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    }
  }

  /// Once, when the trip is there: today's day, and what the link asked for.
  void _open(PlanView plan) {
    if (_opened) return;
    _opened = true;
    final now = DateTime.now();
    final today =
        '${now.year}-${'${now.month}'.padLeft(2, '0')}-${'${now.day}'.padLeft(2, '0')}';
    final on = plan.days.where((d) => d.date == today).firstOrNull;
    if (widget.day == null && on != null) day = on.n;
    if (day < 0 || day > plan.days.length) day = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (day > 1 && tab == 'Plan') _goTo(day);
      final shared = ref.read(sharedBookingProvider);
      if (shared != null && plan.canEdit) {
        ref.read(sharedBookingProvider.notifier).set(null);
        showAddBooking(
          context,
          ref,
          plan,
          text: shared.text,
          file: shared.file,
        );
      } else if (widget.add && plan.canEdit) {
        showAddBooking(context, ref, plan);
      } else if (widget.ask != null && plan.canEdit) {
        showAskTrip(context, plan, day: _onDay, question: widget.ask!);
      }
    });
  }

  // ── Moving between days ──

  double? _topOf(int n) {
    final list = _listKey.currentContext?.findRenderObject() as RenderBox?;
    final box = _dayKeys[n]?.currentContext?.findRenderObject() as RenderBox?;
    if (list == null || box == null || !box.attached) return null;
    return box.localToGlobal(Offset.zero, ancestor: list).dy;
  }

  Future<void> _goTo(int n) async {
    final from = day;
    setState(() => day = n);
    _showChip(n);
    if (n == 0 || from == 0) {
      // The overview and the days are two pages, each with its own scroll.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || n < 2) return;
    }
    final top = _topOf(n);
    if (top == null || !_scroll.hasClients) return;
    _jumping = true;
    await _scroll.animateTo(
      (_scroll.offset + top - 8).clamp(0.0, _scroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
    _jumping = false;
  }

  /// The day at the top of the list is the selected one.
  void _followScroll() {
    if (_jumping || day == 0) return;
    var at = 1;
    for (final n in _dayKeys.keys.toList()..sort()) {
      final top = _topOf(n);
      if (top == null) continue;
      if (top > 120) break;
      at = n;
    }
    if (at == day) return;
    setState(() => day = at);
    _showChip(at);
  }

  void _showChip(int n) {
    if (!_strip.hasClients) return;
    final width = _strip.position.viewportDimension;
    _strip.animateTo(
      (_DayStrip.first +
              (n - 1) * _DayStrip.step -
              width / 2 +
              _DayStrip.step / 2)
          .clamp(0.0, _strip.position.maxScrollExtent),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Hue.ground,
    child: HueSwap(
      id: ref.watch(planProvider(widget.id)).asData == null,
      child: _page(),
    ),
  );

  Widget _page() {
    final async = ref.watch(planProvider(widget.id));
    void back() => context.canPop() ? context.pop() : context.go('/trips');
    // Keep showing the trip while it reloads.
    final plan = async.asData?.value;
    if (plan == null) {
      return async.when(
        loading: () => HuePage(
          back: true,
          onBack: back,
          title: 'Opening your trip',
          children: const [HueLoading(height: 200), HueLoading(height: 240)],
        ),
        error: (e, _) => HuePage(
          back: true,
          onBack: back,
          title: 'Trip',
          children: [
            HueError(
              error: e,
              onRetry: () => ref.invalidate(planProvider(widget.id)),
            ),
          ],
        ),
        data: (_) => const SizedBox.shrink(),
      );
    }
    _open(plan);
    _dayKeys.removeWhere((n, _) => n > plan.days.length);
    if (day > plan.days.length) day = 0;
    return Scaffold(
      backgroundColor: Hue.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _TopBar(
              plan: plan,
              onBack: back,
              onShare: () => showShareTrip(context, widget.id),
              onView: _view,
              menu: _menu(plan),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: HueSegment(
                options: const ['Plan', 'Bookings', 'Before you go'],
                value: tab,
                onChanged: (v) => setState(() => tab = v),
              ),
            ),
            if (tab == 'Plan' && plan.days.isNotEmpty)
              _DayStrip(
                days: plan.days,
                selected: day,
                controller: _strip,
                onTap: _goTo,
              ),
            Expanded(
              key: _listKey,
              child: RefreshIndicator(
                color: Hue.link,
                onRefresh: () => _plan.refreshQuietly(),
                child: HueSwap(
                  id: '$tab ${day == 0}',
                  child: SingleChildScrollView(
                    controller: tab == 'Plan' && day > 0 ? _scroll : null,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: switch (tab) {
                        'Bookings' => _spaced(_bookingsTab(plan)),
                        'Before you go' => _spaced(_checksTab(plan)),
                        _ =>
                          day == 0 && plan.days.isNotEmpty
                              ? _overview(plan)
                              : _planTab(plan),
                      },
                    ),
                  ),
                ),
              ),
            ),
            _BottomBar(
              plan: plan,
              onAsk: () => showAskTrip(context, plan, day: _onDay),
              onAdd: () => _addMenu(plan),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _spaced(List<Widget> children) => [
    for (final (i, c) in children.indexed) ...[
      if (i > 0) const SizedBox(height: 16),
      c,
    ],
  ];

  Widget _menu(PlanView plan) => PopupMenuButton<String>(
    tooltip: 'More',
    icon: const Icon(Icons.more_horiz_rounded, color: Hue.ink),
    onSelected: (v) {
      switch (v) {
        case 'view':
          _view();
        case 'route':
          _editRoute(plan);
        case 'dates':
          _setDates(plan);
        case 'delete':
          _delete();
      }
    },
    itemBuilder: (_) => [
      const PopupMenuItem(value: 'view', child: Text('View itinerary')),
      const PopupMenuItem(value: 'route', child: Text('Places and nights')),
      PopupMenuItem(
        value: 'dates',
        child: Text(plan.summary.flexible ? 'Set dates' : 'Change dates'),
      ),
      if (plan.summary.share.role == 'owner')
        const PopupMenuItem(value: 'delete', child: Text('Delete trip')),
    ],
  );

  Future<void> _delete() async {
    final shared =
        ref.read(planProvider(widget.id)).asData?.value.summary.share.shared ??
        false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this trip?'),
        content: Text(
          '${shared ? 'It disappears for everyone on it. ' : ''}Its days, codes and tickets are removed and cannot be brought back. Bookings you made with partners are not cancelled.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(plannerRepositoryProvider).deletePlan(widget.id);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
      return;
    }
    ref.invalidate(myPlansProvider);
    if (mounted) context.go('/trips');
  }

  Future<void> _editRoute(PlanView plan) async {
    List<TripArea> known;
    try {
      known = await ref.read(areasProvider(plan.summary.destination).future);
    } catch (_) {
      // Typing a place still works.
      known = const [];
    }
    if (!mounted) return;
    final stops = await showRouteSheet(context, plan, known);
    if (stops != null) await _run(() => _plan.setRoute(stops), 'Places saved');
  }

  Future<void> _setDates(PlanView plan) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = await showHueDate(
      context,
      title: 'Which date is Day 1?',
      sub: 'The rest of your ${plan.days.length} days follow from it.',
      first: today,
      last: DateTime(now.year + 2, now.month, now.day),
      value: DateTime.tryParse(plan.days.firstOrNull?.date ?? ''),
      span: plan.days.length,
    );
    if (start != null) await _run(() => _plan.setDates(start), 'Dates set');
  }

  Future<void> _addFlights(PlanView plan) async {
    if (!await showFlightSheet(context, plan) || !mounted) return;
    await showAddBooking(context, ref, plan, kind: 'Flight', day: _onDay);
  }

  Future<void> _addStay(
    PlanView plan,
    PlanTodo t, {
    required bool booked,
  }) async {
    final stay = booked
        ? await showBookedStaySheet(
            context,
            answers: plan.answers,
            route: routeOf(plan),
            day: t.day,
            nights: t.nights,
          )
        : await showStaySheet(
            context,
            ref,
            plan,
            place: t.place,
            day: t.day,
            nights: t.nights,
          );
    if (stay != null) {
      await _run(() => saveBookings(ref, widget.id, [stay]), 'Stay added');
    }
  }

  /// Booked: add it. Not booked: look at options.
  Future<void> _sort(PlanView plan, PlanTodo t, {required bool booked}) async {
    switch (t.kind) {
      case 'Flight':
        booked
            ? await showAddBooking(
                context,
                ref,
                plan,
                kind: 'Flight',
                day: t.day,
              )
            : await _addFlights(plan);
      case 'Stay':
        await _addStay(plan, t, booked: booked);
      default:
        booked
            ? await showAddBooking(
                context,
                ref,
                plan,
                kind: 'Commute',
                day: t.day,
              )
            : await _addSheet(plan.days[t.day - 1], 'Get around');
    }
  }

  Future<void> _addMenu(PlanView plan) async {
    final d = plan.days[_onDay - 1];
    final pick = await showHueSheet<String>(
      context,
      title: 'Add to your trip',
      builder: (c, _) => Column(
        children: [
          for (final (value, icon, title, sub) in [
            (
              'booking',
              Icons.confirmation_number_outlined,
              'A booking',
              'Paste an email or upload a ticket',
            ),
            (
              'Search',
              Icons.add_location_alt_outlined,
              'A place',
              'To see, eat or stay',
            ),
            (
              'Ideas',
              Icons.auto_awesome_rounded,
              'Ideas',
              'Suggestions for a day of your trip',
            ),
            ('Note', Icons.edit_note_rounded, 'A note', 'Anything to remember'),
            (
              'Get around',
              Icons.directions_transit_outlined,
              'A way to get around',
              'Cab, train, ferry or walk',
            ),
          ])
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(icon, color: Hue.link),
              title: Text(title, style: Hue.body(15, weight: FontWeight.w700)),
              subtitle: Text(sub, style: Hue.body(13, color: Hue.muted)),
              onTap: () => Navigator.of(c).pop(value),
            ),
        ],
      ),
    );
    if (pick == null || !mounted) return;
    if (pick == 'booking') {
      await showAddBooking(context, ref, plan, day: d.n);
    } else {
      await _addSheet(d, pick);
    }
  }

  // ── Overview, the page before Day 1 ──

  List<Widget> _overview(PlanView plan) => [
    TripOverview(
      plan: plan,
      onDay: _goTo,
      onTab: (t) => setState(() => tab = t),
      onRoute: plan.canEdit ? () => _editRoute(plan) : null,
      nextStep: !plan.canEdit
          ? null
          : NextStepCard(
              plan: plan,
              onSort: (t, {required booked}) => _sort(plan, t, booked: booked),
              onDates: () => _setDates(plan),
              onInvite: () => showShareTrip(context, widget.id),
              onChecks: () => setState(() => tab = 'Before you go'),
            ),
      map: PlanMapCard(
        plan: plan,
        day: plan.days.first,
        whole: true,
        onSelect: _details,
        onDay: _goTo,
        onExpand: () =>
            openPlanMap(context, widget.id, day: 0, onSelect: _details),
      ),
      toBook: PlacesToBook(
        destination: plan.answers.destination,
        places: [for (final s in plan.stops) s.place],
        surface: 'overview',
        tripId: widget.id,
        // Never another hotel where every night has one.
        stays: (place) => openNights(plan, place: place).isNotEmpty,
        onAdd: !plan.canEdit
            ? null
            : (place, p) => addToDay(
                context,
                ref,
                widget.id,
                name: p.name,
                place: place,
                body: (n) => nearbyItemBody(n, p),
              ),
        onStay: !plan.canEdit
            ? null
            : (place, p) => addStay(context, ref, widget.id, p, place: place),
      ),
      onView: _view,
    ),
  ];

  /// The trip to read, day by day, like a shared itinerary.
  void _view() => context.push(
    '/trips/plan/${widget.id}/view${day > 0 ? '?day=$day' : ''}',
  );

  // ── Plan tab ──

  List<Widget> _planTab(PlanView plan) {
    if (plan.days.isEmpty) {
      return [
        Text(
          'This plan has no days yet.',
          style: Hue.body(13, color: Hue.muted),
        ),
      ];
    }
    _drag.days = plan.days;
    final firsts = <int, PlanStop>{};
    var n = 1;
    for (final s in plan.stops) {
      firsts[n] = s;
      n += s.nights;
    }
    return [
      PlanMapCard(
        plan: plan,
        day: plan.days[day - 1],
        whole: wholeTrip,
        onToggle: (v) => setState(() => wholeTrip = v),
        onSelect: _details,
        onDay: _goTo,
        onExpand: () => openPlanMap(
          context,
          widget.id,
          day: wholeTrip ? 0 : day,
          onSelect: _details,
        ),
      ),
      for (final d in plan.days) ...[
        const SizedBox(height: 22),
        if (firsts[d.n] case final stop?) _stopHeader(plan, stop),
        KeyedSubtree(
          key: _dayKeys.putIfAbsent(d.n, GlobalKey.new),
          child: _daySection(plan, d),
        ),
      ],
    ];
  }

  /// From Bookings it opens on the booking, elsewhere on the place.
  void _details(String itemId) => showItemSheet(
    context,
    ref,
    widget.id,
    itemId,
    booking: tab == 'Bookings',
  );

  Widget _stopHeader(PlanView plan, PlanStop stop) {
    void nights(int n) => _run(() => _plan.setNights(stop.id, n));
    final label = '${stop.nights} ${stop.nights == 1 ? 'night' : 'nights'}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(child: Text(stop.place, style: Hue.display(24))),
          if (plan.canEdit)
            HueCounter(
              text: label,
              lessLabel: 'Fewer nights in ${stop.place}',
              moreLabel: 'More nights in ${stop.place}',
              onLess: stop.nights > 1 ? () => nights(stop.nights - 1) : null,
              onMore: stop.nights < 30 ? () => nights(stop.nights + 1) : null,
            )
          else
            Text(label, style: Hue.body(14, weight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _daySection(PlanView plan, PlanDay d) {
    final pins = <String, int>{};
    for (final i in d.items) {
      if (i.place?.hasPoint ?? false) pins[i.id] = pins.length + 1;
    }
    final hops = {for (final h in d.hops) h.to: h};
    final noStay = plan.todo
        .where((t) => t.kind == 'Stay' && d.n == t.day)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'Day ${d.n}',
                      style: Hue.body(16, weight: FontWeight.w800),
                    ),
                    if (d.date.isNotEmpty)
                      TextSpan(
                        text: '   ${d.label}',
                        style: Hue.body(14, color: Hue.muted),
                      ),
                    if (d.last)
                      TextSpan(
                        text: '   Last day',
                        style: Hue.body(14, color: Hue.muted),
                      ),
                  ],
                ),
              ),
            ),
            if (pins.isNotEmpty)
              IconButton(
                tooltip: 'Map of day ${d.n}',
                icon: const Icon(Icons.map_outlined, size: 20, color: Hue.ink2),
                onPressed: () => openPlanMap(
                  context,
                  widget.id,
                  day: d.n,
                  onSelect: _details,
                ),
              ),
            if (plan.canEdit)
              IconButton(
                tooltip: 'Add to day ${d.n}',
                icon: const Icon(Icons.add_rounded, color: Hue.link),
                onPressed: () {
                  setState(() => day = d.n);
                  _addMenu(plan);
                },
              )
            else
              const SizedBox(height: 48),
          ],
        ),
        HueCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (d.items.isEmpty)
                _emptyDay(plan, d)
              else if (!plan.canEdit)
                for (final (i, item) in d.items.indexed) ...[
                  if (hops[item.id] case final hop?)
                    BetweenItems(
                      after: d.items[i - 1].title,
                      hop: hop,
                      onWay: () => _ways(d, hop, i, canAdd: false),
                    ),
                  _row(
                    plan,
                    item,
                    pins,
                    divider: i > 0 && hops[item.id] == null,
                  ),
                ]
              else
                for (final (i, item) in d.items.indexed) ...[
                  DropLine(drag: _drag, day: d.n, at: i, id: item.id),
                  if (i > 0)
                    BetweenItems(
                      after: d.items[i - 1].title,
                      hop: hops[item.id],
                      onWay: hops[item.id] == null
                          ? null
                          : () => _ways(d, hops[item.id]!, i, canAdd: true),
                      onAdd: () => _addSheet(d, 'Note', i),
                    ),
                  _swipe(
                    item,
                    DragRow(
                      drag: _drag,
                      item: item,
                      onGrip: () => _moveSheet(plan, item),
                      child: _row(plan, item, pins, divider: false),
                    ),
                  ),
                ],
              if (plan.canEdit)
                DropLine(drag: _drag, day: d.n, at: d.items.length),
              if (plan.canEdit && d.items.isNotEmpty) _dayFooter(d),
              if (noStay != null && plan.canEdit)
                _StayGap(
                  todo: noStay,
                  divider: d.items.isNotEmpty,
                  onTap: () => _sort(plan, noStay, booked: false),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// The two things people add most, where the day ends.
  Widget _dayFooter(PlanDay d) {
    Widget add(String label, IconData icon, String tab) => Expanded(
      child: TextButton.icon(
        onPressed: () => _addSheet(d, tab),
        style: TextButton.styleFrom(
          foregroundColor: Hue.link,
          minimumSize: const Size(0, 44),
        ),
        icon: Icon(icon, size: 18),
        label: Text(
          label,
          style: Hue.body(13, weight: FontWeight.w600, color: Hue.link),
        ),
      ),
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Hue.hair)),
      ),
      child: Row(
        children: [
          add('Add a place', Icons.add_location_alt_outlined, 'Search'),
          add('Add a note', Icons.edit_note_rounded, 'Note'),
        ],
      ),
    );
  }

  /// The ways to the item at [at]; the picked one goes right before it.
  Future<void> _ways(PlanDay d, Hop hop, int at, {required bool canAdd}) async {
    String name(String id) =>
        d.items.where((i) => i.id == id).firstOrNull?.title ?? '';
    final way = await showWays(
      context,
      from: name(hop.from),
      to: name(hop.to),
      hop: hop,
      canAdd: canAdd,
    );
    if (way == null || !mounted) return;
    await _run(
      () => _plan.addItem({...wayBody(d.n, way), 'at': at}),
      '${way.mode} added',
    );
  }

  Widget _row(
    PlanView plan,
    PlanItem item,
    Map<String, int> pins, {
    required bool divider,
  }) => PlanItemRow(
    item: item,
    pin: pins[item.id] ?? 0,
    divider: divider,
    onBook: plan.canEdit ? () => _bookSheet(item) : null,
    onTap: () => _details(item.id),
  );

  Widget _emptyDay(PlanView plan, PlanDay d) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: plan.canEdit
        ? Row(
            children: [
              Expanded(
                child: HueButton(
                  'Add a place',
                  icon: Icons.add_location_alt_outlined,
                  secondary: true,
                  onPressed: () => _addSheet(d),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: HueButton(
                  'Get ideas',
                  icon: Icons.auto_awesome_rounded,
                  secondary: true,
                  onPressed: () => _addSheet(d, 'Ideas'),
                ),
              ),
            ],
          )
        : Text('Nothing planned yet', style: Hue.body(13, color: Hue.muted)),
  );

  Widget _swipe(PlanItem item, Widget child) => Dismissible(
    key: ValueKey('swipe-${item.id}'),
    direction: DismissDirection.endToStart,
    background: Container(
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: 12),
      color: Hue.blush,
      child: Text(
        'Remove',
        style: Hue.body(13, weight: FontWeight.w700, color: Hue.warn),
      ),
    ),
    // The list redraws from the plan, so the row never leaves by itself.
    confirmDismiss: (_) async {
      await _removeItem(item);
      return false;
    },
    child: child,
  );

  Future<void> _removeItem(PlanItem item) async {
    if (item.done || item.files.isNotEmpty) {
      // A booking takes its code and tickets along, so it is never one swipe.
      final ok = await confirmRemoveBooking(context, item);
      if (ok) {
        await _run(() => _plan.removeItem(item.id), 'Removed ${item.title}');
      }
      return;
    }
    try {
      final undo = await _plan.applyChanges([
        TripChange('', 'remove', {'type': 'remove', 'itemId': item.id}),
      ]);
      if (mounted) {
        toastUndo(context, ref, widget.id, 'Removed ${item.title}', undo);
      }
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    }
  }

  Future<void> _drop(PlanItem item, DropSpot to, {bool byTime = false}) async {
    final from = _drag.spotOf(item.id);
    if (from == null || from == to) return;
    try {
      byTime
          ? await _plan.patchItem(item.id, {'day': to.day})
          : await _plan.move(item.id, to.day, to.at);
      ref.invalidate(dayOffersProvider);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
      return;
    }
    if (!mounted || from.day == to.day) return;
    hueToast(
      context,
      item.done
          ? 'Moved to day ${to.day}. The booking itself has not changed'
          : 'Moved to day ${to.day}',
      action: 'Undo',
      onAction: () => _run(() async {
        await _plan.move(item.id, from.day, from.at);
        // A time that did not fit the other day comes back too.
        if (item.time.isNotEmpty) {
          await _plan.patchItem(item.id, {'time': item.time});
        }
      }),
    );
  }

  /// The same move without dragging.
  Future<void> _moveSheet(PlanView plan, PlanItem item) async {
    final from = _drag.spotOf(item.id);
    if (from == null) return;
    final day = await showHueSheet<int>(
      context,
      title: 'Move to another day',
      sub: item.title,
      builder: (c, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HueDayPicker(
            days: planDayOptions(plan.days),
            value: from.day,
            onChanged: (n) => Navigator.of(c).pop(n),
          ),
          const SizedBox(height: 12),
          Text(
            'Or hold an item and drag it to any day.',
            style: Hue.body(13, color: Hue.muted),
          ),
        ],
      ),
    );
    if (day == null || day == from.day || !mounted) return;
    await _drop(item, (day: day, at: 0), byTime: true);
  }

  Future<void> _addOffer(PlanDay d, Offer o) => _run(
    () => _plan.addItem({
      'day': d.n,
      'kind': plannerItemKinds.contains(o.kind) ? o.kind : 'Activity',
      'title': o.title,
      'sub': o.sub,
      // It has a partner to book with, so it waits in Bookings.
      if (o.bookAt.isNotEmpty) 'booking': 'to_book',
      'source': 'partner',
    }),
    'Added to day ${d.n}',
  );

  /// Everything that can go on a day. [first] is only where it opens: the day
  /// can be changed at the top. [at] puts it between two items of that day.
  Future<void> _addSheet(
    PlanDay first, [
    String start = 'Search',
    int? at,
  ]) async {
    final plan = ref.read(planProvider(widget.id)).asData?.value;
    if (plan == null) return;
    final country = plan.answers.destination;
    var d = first;
    Map<String, dynamic> here(Map<String, dynamic> item) => {
      ...item,
      if (at != null && d.n == first.n) 'at': at,
    };
    var tab = start;
    await showHueSheet<void>(
      context,
      title: 'Add to your trip',
      sub: at == null || at < 1 ? '' : 'After ${first.items[at - 1].title}',
      builder: (sheetContext, setSheet) {
        final offers = ref.watch(
          dayOffersProvider((planId: widget.id, day: d.n)),
        );
        Widget offerList(String t) => offers.when(
          loading: () => const HueLoading(height: 120),
          error: (e, _) => HueError(
            error: e,
            onRetry: () => ref.invalidate(dayOffersProvider),
          ),
          data: (o) => Column(
            children: [
              for (final row in o.offers.where((x) => x.tab == t))
                _OfferRow(
                  offer: row,
                  // Without a partner it is a general idea, not a place to describe.
                  onTap: row.bookAt.isEmpty
                      ? null
                      : () => showThingSheet(
                          context,
                          title: row.title,
                          about: PlaceAsk(
                            name: row.title,
                            place: d.place,
                            destination: country,
                            kind: row.kind,
                          ),
                          links: row.bookAt,
                          surface: 'add-to-day',
                          tripId: widget.id,
                          action: 'Add to day ${d.n}',
                          onAction: () async {
                            Navigator.of(sheetContext).pop();
                            await _addOffer(d, row);
                          },
                        ),
                  onAdd: () async {
                    Navigator.of(sheetContext).pop();
                    await _addOffer(d, row);
                  },
                ),
              if (t == 'Activities')
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Tap one to see tours and live prices.',
                    style: Hue.body(12, color: Hue.muted),
                  ),
                ),
              if (t == 'Activities')
                NearbyRail(
                  ask: NearbyAsk(
                    want: 'do',
                    destination: country,
                    place: d.place,
                  ),
                  surface: 'add-to-day-nearby',
                  title: 'Popular in ${d.place}',
                  tripId: widget.id,
                  addLabel: 'Add to day ${d.n}',
                  onAdd: (p) async {
                    Navigator.of(sheetContext).pop();
                    await _run(
                      () => _plan.addItem(nearbyItemBody(d.n, p)),
                      'Added to day ${d.n}',
                    );
                  },
                ),
            ],
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (plan.days.length > 1) ...[
              HueDayPicker(
                label: 'Which day?',
                days: planDayOptions(plan.days),
                value: d.n,
                onChanged: (n) => setSheet(() => d = plan.days[n - 1]),
              ),
              const SizedBox(height: 16),
            ],
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final t in const [
                    'Search',
                    'Ideas',
                    'Note',
                    'Get around',
                    'Activities',
                    'Food',
                  ]) ...[
                    HueChip(
                      t,
                      selected: tab == t,
                      onTap: () => setSheet(() => tab = t),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (tab == 'Search')
              PlaceSearchPanel(
                planId: widget.id,
                day: d.n,
                place: d.place,
                destination: country,
                date: DateTime.tryParse(d.date),
                onPick: (p) => _plan.addItem(here(placeItemBody(d.n, p))),
              ),
            if (tab == 'Get around')
              GettingAround(
                planId: widget.id,
                day: d,
                onAdd: (item) async {
                  Navigator.of(sheetContext).pop();
                  await _run(
                    () => _plan.addItem(here(item)),
                    'Added to day ${d.n}',
                  );
                },
              ),
            if (tab == 'Ideas')
              DayIdeas(
                planId: widget.id,
                day: d,
                destination: country,
                onAdd: (items) async {
                  await _run(() async {
                    final left = await _plan.addItems(items);
                    if (!mounted) return;
                    hueToast(
                      context,
                      left.isEmpty
                          ? 'Added to day ${d.n}'
                          : 'Not added: ${left.join(', ')}',
                    );
                  });
                  if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                },
              ),
            if (tab == 'Activities') offerList('Activities'),
            if (tab == 'Food') offerList('Food'),
            if (tab == 'Note')
              _NoteForm(
                day: d.n,
                focus: start == 'Note',
                onAdd: (text, time) async {
                  Navigator.of(sheetContext).pop();
                  await _run(
                    () => _plan.addItem(
                      here({
                        'day': d.n,
                        'kind': 'Note',
                        'title': text,
                        'time': time,
                        'source': 'note',
                      }),
                    ),
                    'Note added to day ${d.n}',
                  );
                },
              ),
          ],
        );
      },
    );
  }

  Future<void> _bookSheet(PlanItem item) async {
    if (item.done) {
      return showItemSheet(context, ref, widget.id, item.id, booking: true);
    }
    final plan = ref.read(planProvider(widget.id)).asData?.value;
    await showHueSheet<void>(
      context,
      title: 'Book ${item.title}',
      sub: item.sub,
      builder: (sheetContext, setSheet) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (item.bookAt.isNotEmpty)
              BookWith(
                links: item.bookAt,
                surface: 'bookings',
                tripId: widget.id,
                itemId: item.id,
                after: 'Add the code below and we keep it with your trip.',
              )
            else if (item.url.isNotEmpty)
              HueButton(
                'Open the booking page',
                icon: Icons.open_in_new_rounded,
                onPressed: () => openExternal(sheetContext, item.url),
              ),
            if (plan != null && item.kind == 'Stay')
              StaysNear(
                plan: plan,
                item: item,
                surface: 'bookings-nearby',
                onAdded: Navigator.of(sheetContext).pop,
              ),
            const SizedBox(height: 16),
            Text('ALREADY BOOKED?', style: Hue.label()),
            const SizedBox(height: 8),
            _CodeForm(
              code: item.confirmation,
              onBooked: (code) async {
                Navigator.of(sheetContext).pop();
                await _run(
                  () =>
                      _plan.setBooking(item.id, 'attached', confirmation: code),
                );
                if (mounted) {
                  await showItemSheet(
                    context,
                    ref,
                    widget.id,
                    item.id,
                    booking: true,
                  );
                }
              },
            ),
            if (plan != null)
              NearbyItem(
                plan: plan,
                item: item,
                surface: 'bookings-nearby',
                onAdded: Navigator.of(sheetContext).pop,
              ),
          ],
        );
      },
    );
  }

  // ── Bookings tab ──

  List<Widget> _bookingsTab(PlanView plan) {
    final items = plan.bookable;
    final open = items.where((i) => !i.done).toList();
    final done = items.where((i) => i.done).toList();
    final b = plan.summary.bookings;
    final bed = plan.todo.where((t) => t.kind == 'Stay').firstOrNull;
    // The count includes flights and nights with nothing added yet.
    final total = b.total;
    Widget group(String label, List<PlanItem> list) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: Hue.label()),
        const SizedBox(height: 8),
        HueCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Column(
            children: [
              for (final (i, item) in list.indexed)
                PlanItemRow(
                  item: item,
                  when: plan.answers.dayLabel(item.day),
                  divider: i > 0,
                  trailing: item.done
                      ? _BookedActions(planId: widget.id, item: item)
                      : null,
                  onBook: plan.canEdit ? () => _bookSheet(item) : null,
                  onTap: () => _details(item.id),
                ),
            ],
          ),
        ),
      ],
    );
    return [
      if (plan.canEdit)
        HueCard(
          color: Hue.mint,
          onTap: () => showAddBooking(context, ref, plan, day: _onDay),
          child: Row(
            children: [
              const Icon(Icons.add_circle_rounded, color: Hue.green, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Add a booking',
                      style: Hue.body(
                        16,
                        weight: FontWeight.w700,
                        color: Hue.green,
                      ),
                    ),
                    Text(
                      'Paste the email or upload the ticket. We put it on the right day.',
                      style: Hue.body(13, color: Hue.green, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
        )
      else
        Text(
          'Codes, notes and tickets are only shown to people who can edit this trip.',
          style: Hue.body(13, color: Hue.muted, height: 1.4),
        ),
      if (total > 0)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${b.done} of $total booked',
                    style: Hue.body(15, weight: FontWeight.w700),
                  ),
                ),
                if (b.spent > 0)
                  Text(
                    '${formatInr(b.spent)} booked',
                    style: Hue.body(13, color: Hue.muted),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            HueProgress(b.done / total),
          ],
        ),
      if (done.isNotEmpty) group('BOOKED', done),
      if (open.isNotEmpty) group('TO BOOK', open),
      if (plan.todo.isNotEmpty)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('STILL TO SORT', style: Hue.label()),
            const SizedBox(height: 8),
            HueCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              child: Column(
                children: [
                  for (final (i, t) in plan.todo.indexed)
                    _TodoRow(
                      todo: t,
                      label: plan.answers.dayLabel(t.day),
                      divider: i > 0,
                      onTap: plan.canEdit
                          ? () => _sort(plan, t, booked: false)
                          : null,
                    ),
                ],
              ),
            ),
          ],
        ),
      if (items.isEmpty && plan.todo.isEmpty)
        Text('Nothing booked yet.', style: Hue.body(13, color: Hue.muted)),
      if (bed != null)
        NearbyRail(
          ask: NearbyAsk.of(
            plan,
            'stay',
            bed.place,
            day: bed.day,
            nights: bed.nights,
          ),
          surface: 'bookings-stay',
          title:
              'Stays for your ${bed.nights == 1 ? 'night' : '${bed.nights} nights'} in ${bed.place}',
          tripId: widget.id,
          onAdd: !plan.canEdit
              ? null
              : (p) => addStay(
                  context,
                  ref,
                  widget.id,
                  p,
                  place: bed.place,
                  day: bed.day,
                ),
        ),
    ];
  }

  // ── Before you go ──

  List<Widget> _checksTab(PlanView plan) => [
    BeforeYouGo(
      plan: plan,
      onBooked: (kind) {
        final open = plan.todo.where((t) => t.kind == kind).firstOrNull;
        if (open != null) {
          _sort(plan, open, booked: true);
        } else {
          // Already on the trip: its own page takes the ticket.
          setState(() => tab = 'Bookings');
        }
      },
    ),
  ];
}

/// Something to remember on a day, with a time if it has one.
class _NoteForm extends StatefulWidget {
  const _NoteForm({
    required this.day,
    required this.focus,
    required this.onAdd,
  });
  final int day;
  final bool focus;
  final void Function(String text, String time) onAdd;

  @override
  State<_NoteForm> createState() => _NoteFormState();
}

class _NoteFormState extends State<_NoteForm> {
  final _text = TextEditingController();
  String _time = '';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _text,
        autofocus: widget.focus,
        onChanged: (_) => setState(() {}),
        minLines: 2,
        maxLines: 5,
        maxLength: 160,
        textCapitalization: TextCapitalization.sentences,
        style: Hue.body(15, height: 1.4),
        decoration: hueField(
          'Meet Riya for lunch, carry cash for the night market',
        ),
      ),
      TimeField(
        label: 'Time (optional)',
        value: _time,
        onChanged: (v) => setState(() => _time = v),
      ),
      const SizedBox(height: 12),
      HueButton(
        'Add the note to day ${widget.day}',
        onPressed: _text.text.trim().isEmpty
            ? null
            : () => widget.onAdd(_text.text.trim(), _time),
      ),
    ],
  );
}

/// The code of a booking made elsewhere.
class _CodeForm extends StatefulWidget {
  const _CodeForm({required this.code, required this.onBooked});
  final String code;
  final ValueChanged<String> onBooked;

  @override
  State<_CodeForm> createState() => _CodeFormState();
}

class _CodeFormState extends State<_CodeForm> {
  late final _code = TextEditingController(text: widget.code);

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _code,
        style: Hue.body(14),
        decoration: hueField('Booking code (optional)'),
      ),
      const SizedBox(height: 10),
      HueButton(
        'I booked it: add my ticket',
        secondary: true,
        onPressed: () => widget.onBooked(_code.text.trim()),
      ),
    ],
  );
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.plan,
    required this.onBack,
    required this.onShare,
    required this.onView,
    required this.menu,
  });
  final PlanView plan;
  final VoidCallback onBack;
  final VoidCallback onShare;
  final VoidCallback onView;
  final Widget menu;

  @override
  Widget build(BuildContext context) {
    final s = plan.summary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      child: Row(
        children: [
          HueRoundButton(
            icon: Icons.arrow_back_ios_new_rounded,
            label: 'Back',
            onTap: onBack,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.display(21),
                ),
                Text(
                  s.dateRange,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.body(13, color: Hue.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: 'People on this trip',
            child: InkWell(
              onTap: onShare,
              borderRadius: BorderRadius.circular(999),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                alignment: Alignment.center,
                child: s.share.shared
                    ? HueAvatars(people: s.share.faces, size: 32)
                    : Row(
                        children: [
                          const Icon(
                            Icons.person_add_alt_1_outlined,
                            size: 20,
                            color: Hue.link,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Invite',
                            style: Hue.body(
                              14,
                              weight: FontWeight.w700,
                              color: Hue.link,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
          if (plan.canEdit)
            menu
          else
            IconButton(
              tooltip: 'View itinerary',
              onPressed: onView,
              icon: const Icon(Icons.menu_book_rounded, color: Hue.ink),
            ),
        ],
      ),
    );
  }
}

/// The overview and every day of the trip, always in reach.
class _DayStrip extends StatelessWidget {
  const _DayStrip({
    required this.days,
    required this.selected,
    required this.controller,
    required this.onTap,
  });
  final List<PlanDay> days;
  final int selected;
  final ScrollController controller;
  final ValueChanged<int> onTap;

  /// Chip widths plus the gap: the overview, then one day.
  static const first = 98.0;
  static const step = 58.0;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 56,
    child: ListView.builder(
      controller: controller,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemExtentBuilder: (i, _) => i > days.length
          ? null
          : i == 0
          ? first
          : step,
      itemCount: days.length + 1,
      itemBuilder: (_, i) {
        final on = i == selected;
        final d = i == 0 ? null : days[i - 1];
        final quiet = on ? Hue.peach : Hue.muted;
        final strong = on ? Colors.white : Hue.ink;
        return Padding(
          padding: const EdgeInsets.only(right: 8, bottom: 6),
          child: Semantics(
            selected: on,
            button: true,
            label: d == null
                ? 'Trip overview'
                : 'Day ${d.n}, ${d.label}, ${d.place}',
            excludeSemantics: true,
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                onTap(i);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  color: on ? Hue.brand : Hue.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: on ? Hue.brand : Hue.line),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: d == null
                      ? Text(
                          'Overview',
                          style: Hue.body(
                            14,
                            weight: FontWeight.w700,
                            color: strong,
                          ),
                        )
                      : Column(
                          children: [
                            Text(
                              d.dow,
                              style: Hue.body(
                                11,
                                weight: FontWeight.w600,
                                color: quiet,
                              ),
                            ),
                            Text(
                              d.num,
                              style: Hue.body(
                                16,
                                weight: FontWeight.w800,
                                color: strong,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// The assistant and the add button, under the thumb on every tab.
class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.plan,
    required this.onAsk,
    required this.onAdd,
  });
  final PlanView plan;
  final VoidCallback onAsk;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final owner = plan.summary.share.people
        .where((p) => p.role == 'owner')
        .firstOrNull;
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        10 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: const BoxDecoration(
        color: Hue.ground,
        border: Border(top: BorderSide(color: Hue.line)),
      ),
      child: !plan.canEdit
          ? Text(
              'You can look at this trip.${owner == null ? '' : ' Ask ${owner.name.split(' ').first} to let you edit it.'}',
              textAlign: TextAlign.center,
              style: Hue.body(13, color: Hue.ink2),
            )
          : Row(
              children: [
                Expanded(
                  child: Material(
                    color: Hue.white,
                    shape: const StadiumBorder(
                      side: BorderSide(color: Hue.line),
                    ),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: onAsk,
                      child: Container(
                        height: 50,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.auto_awesome_rounded,
                              size: 20,
                              color: Hue.link,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Ask or change anything',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Hue.body(14, color: Hue.ink2),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton.filled(
                  tooltip: 'Add to your trip',
                  onPressed: onAdd,
                  style: IconButton.styleFrom(
                    backgroundColor: Hue.brand,
                    fixedSize: const Size(50, 50),
                  ),
                  icon: const Icon(Icons.add_rounded, color: Colors.white),
                ),
              ],
            ),
    );
  }
}

/// Where a day has nowhere to sleep yet.
class _StayGap extends StatelessWidget {
  const _StayGap({
    required this.todo,
    required this.divider,
    required this.onTap,
  });
  final PlanTodo todo;
  final bool divider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Hue.hair)),
      ),
      child: Row(
        children: [
          const KindMark('Stay', size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'No stay yet for ${todo.nights} ${todo.nights == 1 ? 'night' : 'nights'}',
              style: Hue.body(14, color: Hue.ink2),
            ),
          ),
          Text(
            'Add',
            style: Hue.body(13, weight: FontWeight.w700, color: Hue.link),
          ),
        ],
      ),
    ),
  );
}

/// What you need at the counter: the code, and the ticket.
class _BookedActions extends ConsumerWidget {
  const _BookedActions({required this.planId, required this.item});
  final String planId;
  final PlanItem item;

  Future<void> _ticket(BuildContext context, WidgetRef ref) async {
    if (item.files.length > 1) {
      return showItemSheet(context, ref, planId, item.id, booking: true);
    }
    try {
      final url = await ref
          .read(plannerRepositoryProvider)
          .fileLink(planId, item.files.first.id);
      if (context.mounted) await openExternal(context, mediaUrl(url));
    } catch (e) {
      if (context.mounted) hueToast(context, hueError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (item.confirmation.isNotEmpty)
        Semantics(
          button: true,
          label: 'Copy code ${item.confirmation}',
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: item.confirmation));
              if (context.mounted) hueToast(context, 'Code copied');
            },
            child: Container(
              constraints: const BoxConstraints(maxWidth: 104),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              decoration: BoxDecoration(
                color: Hue.mint,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                item.confirmation,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(12, weight: FontWeight.w800, color: Hue.green),
              ),
            ),
          ),
        ),
      if (item.files.isNotEmpty)
        IconButton(
          tooltip: 'Open the ticket for ${item.title}',
          icon: const Icon(Icons.qr_code_2_rounded, color: Hue.link),
          onPressed: () => _ticket(context, ref),
        )
      else if (item.confirmation.isEmpty)
        const Icon(
          Icons.check_circle_rounded,
          color: Hue.green,
          size: 22,
          semanticLabel: 'Booked',
        ),
    ],
  );
}

/// One thing the trip still needs, with the button that sorts it.
class _TodoRow extends StatelessWidget {
  const _TodoRow({
    required this.todo,
    required this.label,
    required this.divider,
    required this.onTap,
  });
  final PlanTodo todo;
  final String label;
  final bool divider;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = todo;
    final (title, sub) = switch (t.kind) {
      'Flight' when t.place == 'home' => ('Flight home', label),
      'Flight' => ('Flight to ${t.place}', label),
      'Stay' => (
        'Stay in ${t.place}',
        '${t.nights} ${t.nights == 1 ? 'night' : 'nights'} from $label',
      ),
      _ => ('${t.from} to ${t.place}', 'How to get there, $label'),
    };
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: divider
              ? const Border(top: BorderSide(color: Hue.hair))
              : null,
        ),
        child: Row(
          children: [
            KindMark(t.kind == 'Move' ? 'Commute' : t.kind, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Hue.body(14, weight: FontWeight.w700)),
                  Text(sub, style: Hue.body(12, color: Hue.muted)),
                ],
              ),
            ),
            if (onTap != null)
              Text(
                'Add',
                style: Hue.body(13, weight: FontWeight.w700, color: Hue.link),
              ),
          ],
        ),
      ),
    );
  }
}

class _OfferRow extends StatelessWidget {
  const _OfferRow({required this.offer, required this.onAdd, this.onTap});
  final Offer offer;
  final VoidCallback onAdd;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: HueCard(
      padding: const EdgeInsets.all(12),
      onTap: onTap,
      child: Row(
        children: [
          KindMark(offer.kind, size: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(offer.title, style: Hue.body(14, weight: FontWeight.w700)),
                Text(offer.sub, style: Hue.body(12, color: Hue.muted)),
                if (offer.saving.isNotEmpty)
                  Text(
                    offer.saving,
                    style: Hue.body(
                      11,
                      weight: FontWeight.w700,
                      color: Hue.orange,
                    ),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (offer.price > 0)
                Text(
                  formatInr(offer.price),
                  style: Hue.body(13, weight: FontWeight.w700),
                ),
              TextButton(
                onPressed: onAdd,
                child: Text(
                  'Add',
                  style: Hue.body(13, weight: FontWeight.w700, color: Hue.link),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
