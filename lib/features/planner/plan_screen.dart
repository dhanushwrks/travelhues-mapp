import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/private_box.dart';
import '../../shared/hue/hue_kit.dart';
import '../creator_studio/creator_day.dart';
import '../creator_studio/studio_api.dart' show refreshStudioTrips;
import '../../shared/hue/hue_pickers.dart';
import '../notifications/notifications.dart';
import '../places/place_for_trip.dart';
import '../reels/places_waiting.dart';
import '../reels/reel_screen.dart' show showAddToTrip;
import '../trips/shared_booking.dart';
import 'add_between.dart';
import 'add_booking_sheet.dart';
import 'add_home.dart';
import 'airport_ride.dart';
import 'add_to_day.dart';
import 'ask_sheet.dart';
import 'between_items.dart';
import 'attachments.dart' show hueField;
import 'book_with.dart';
import 'creator_extras.dart';
import 'day_drag.dart';
import 'day_parts.dart';
import 'day_strip.dart';
import 'getting_there.dart';
import 'nearby_rail.dart';
import 'past_trip.dart';
import 'on_the_way.dart';
import 'plan_edits.dart';
import 'plan_extras.dart';
import 'plan_map.dart';
import 'plan_overview.dart';
import 'plan_sheets.dart';
import 'saved_for_trip.dart';
import 'plan_steps.dart';
import 'before_you_go.dart';
import 'found_bookings.dart';
import 'journey_pass.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_widgets.dart';
import 'share_trip_sheet.dart';
import 'stay_day.dart';
import 'travel_booking.dart';
import 'journal_screen.dart' show JournalBar;
import 'trip_menu.dart';
import 'trip_mode.dart';
import 'trip_nav.dart';
import 'trip_offline.dart';
import 'trip_photos.dart';
import 'trip_reminders.dart';
import 'trip_save.dart';
import 'trip_weather.dart';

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
  bool _mapOpen = true;

  /// The day that adding and asking work on.
  int get _onDay => day < 1 ? 1 : day;

  final _scroll = ScrollController();
  final _listKey = GlobalKey();
  final _dayKeys = <int, GlobalKey>{};

  /// The place a day starts with, when it has one above it.
  final _stopKeys = <int, GlobalKey>{};

  late final _drag = DayDrag(
    scroll: _scroll,
    dayKey: (n) => _dayKeys.putIfAbsent(n, GlobalKey.new),
    onDrop: _drop,
  );

  /// Set while a tap scrolls to a day, so passing other days does not count.
  bool _jumping = false;

  /// Counts the jumps, so that a newer one ends the one before.
  int _jump = 0;
  bool _opened = false;
  Timer? _refresh;

  /// Where Back goes when no page is behind this one.
  String get _behind {
    final trip = ref
        .read(planProvider(widget.id))
        .asData
        ?.value
        .summary
        .buildsTrip;
    return trip == null || trip.isEmpty ? '/trips' : '/creator/trips/$trip';
  }

  /// A creator's days are done: name, price, live.
  void _publish(PlanView plan) =>
      context.push('/creator/trips/${plan.summary.buildsTrip}/publish');
  Timer? _look;
  bool _awake = true;

  PlanController get _plan => ref.read(planProvider(widget.id).notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_followScroll);
    // The trip was made for places they had saved: now they can go on it.
    final waiting = ref.read(placesWaitingProvider).takeFor(widget.id);
    if (waiting != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showAddToTrip(
          context,
          waiting.places,
          kept: waiting.kept,
          country: waiting.country,
          trip: widget.id,
        );
      });
    }
    // A partner's changes show up by themselves.
    _refresh = Timer.periodic(const Duration(seconds: 30), (_) {
      final share = ref
          .read(planProvider(widget.id))
          .asData
          ?.value
          .summary
          .share;
      if (_awake && (share?.shared ?? false)) {
        _plan.refreshQuietly();
        ref.read(inboxProvider.notifier).seen('trip:${widget.id}', live: true);
      }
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
    _look?.cancel();
    _drag.dispose();
    _scroll.dispose();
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
    // Nothing left to prepare for a trip that is over.
    if (tab == 'Before you go' && plan.summary.isOver()) tab = 'Plan';
    final now = DateTime.now();
    final today =
        '${now.year}-${'${now.month}'.padLeft(2, '0')}-${'${now.day}'.padLeft(2, '0')}';
    final on = plan.days.where((d) => d.date == today).firstOrNull;
    if (widget.day == null && on != null) day = on.n;
    if (day < 0 || day > plan.days.length) day = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (day > 1 && tab == 'Plan') _goTo(day);
      final waiting = ref.read(foundWaitingProvider.notifier).take(widget.id);
      if (waiting.isNotEmpty && plan.canEdit) {
        context.push('/found/$waiting?plan=${widget.id}');
        return;
      }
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
    // A place's name, Explore and nights belong to its first day.
    final at =
        _stopKeys[n]?.currentContext ?? _dayKeys[n]?.currentContext;
    final box = at?.findRenderObject() as RenderBox?;
    if (list == null || box == null || !box.attached) return null;
    return box.localToGlobal(Offset.zero, ancestor: list).dy;
  }

  Future<void> _goTo(int n) async {
    final from = day;
    setState(() => day = n);
    if (n == 0 || from == 0) {
      // The overview and the days are two pages, each with its own scroll.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || n < 2) return;
    }
    final jump = ++_jump;
    _look?.cancel();
    _jumping = true;
    // Coming back to this page, or opening the days for the first time, things
    // are still finding their place: look again until the day is really there.
    for (final wait in const [0, 60, 300]) {
      if (wait > 0) {
        final done = Completer<void>();
        _look = Timer(Duration(milliseconds: wait), done.complete);
        await done.future;
      }
      if (!mounted || jump != _jump) return;
      final top = _topOf(n);
      if (top == null || !_scroll.hasClients) continue;
      final at = _scroll.position;
      // A finger on the list wins.
      if (at.userScrollDirection != ScrollDirection.idle) break;
      final to = (at.pixels + top - 8).clamp(0.0, at.maxScrollExtent);
      if ((to - at.pixels).abs() < 2) continue;
      await _scroll.animateTo(
        to,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
    if (jump == _jump) _jumping = false;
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
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // A trip that was just made has no page behind it: the phone's own Back
    // goes to the trips, as the arrow does, instead of closing the app.
    canPop: GoRouter.maybeOf(context)?.canPop() ?? true,
    onPopInvokedWithResult: (left, _) {
      if (!left) context.go(_behind);
    },
    child: ColoredBox(
      color: Hue.ground,
      child: HueSwap(
        id: ref.watch(planProvider(widget.id)).asData == null,
        child: _page(),
      ),
    ),
  );

  Widget _page() {
    final async = ref.watch(planProvider(widget.id));
    void back() => context.canPop() ? context.pop() : context.go(_behind);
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
              onShare: plan.building
                  ? null
                  : () => showShareTrip(
                      context,
                      widget.id,
                      past: plan.summary.isOver(),
                    ),
              onMenu: () => _menu(plan),
              onName: plan.canEdit && !plan.building
                  ? () => nameTrip(context, ref, plan.summary)
                  : null,
            ),
            const SizedBox(height: 10),
            if (tab == 'Plan' &&
                (plan.summary.canStart() || plan.summary.isLive()))
              TripModeBar(plan: plan)
            else if (tab == 'Plan' && plan.canEdit && plan.summary.hasBegun())
              JournalBar(planId: widget.id),
            if (tab == 'Plan' && plan.days.isNotEmpty)
              DayStrip(
                days: DayStrip.of(plan.days),
                weather: _weather(plan).days,
                selected: day,
                onTap: _goTo,
              ),
            // Stays in place and follows the days as they scroll by.
            if (tab == 'Plan' &&
                day > 0 &&
                plan.days.isNotEmpty &&
                MediaQuery.sizeOf(context).height > 640)
              _dayMap(plan),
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
                        'Bookings' => _spaced([
                          Text('Bookings', style: Hue.display(26)),
                          ..._bookingsTab(plan),
                        ]),
                        'Before you go' => _spaced([
                          Text('Before you go', style: Hue.display(26)),
                          ..._checksTab(plan),
                        ]),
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
            TripNav(
              plan: plan,
              tab: tab,
              onTab: (v) {
                // "Plan" once more: back to the start of the trip.
                if (v == tab && v == 'Plan') {
                  if (day != 0) _goTo(0);
                } else {
                  setState(() => tab = v);
                }
              },
              onAsk: () => showAskTrip(context, plan, day: _onDay),
              onAdd: () => _addSheet(plan.days[_onDay - 1]),
              onPublish: () => _publish(plan),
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

  void _menu(PlanView plan) => showTripMenu(
    context,
    plan: plan,
    onView: _view,
    onPeople: () => showShareTrip(
      context,
      widget.id,
      past: plan.summary.isOver(),
    ),
    onRoute: () => _editRoute(plan),
    onDates: () => _setDates(plan),
    onName: () => nameTrip(context, ref, plan.summary),
    onDelete: _delete,
    onAgain: () => planAgain(context, ref, plan),
    onPublish: () => _publish(plan),
  );

  Future<void> _delete() async {
    final summary = ref.read(planProvider(widget.id)).asData?.value.summary;
    final shared = summary?.share.shared ?? false;
    final building = summary?.buildsTrip.isNotEmpty ?? false;
    final ok = await showHueSheet<bool>(
      context,
      title: building ? 'Delete these days?' : 'Delete this trip?',
      builder: (c, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            building
                ? 'A draft is gone for good. If the trip is published, it stays on your page as it is.'
                : '${shared ? 'It disappears for everyone on it. ' : ''}Its days, codes and tickets are removed and cannot be brought back. Bookings you made with partners are not cancelled.',
            style: Hue.body(14, color: Hue.ink2, height: 1.5),
          ),
          const SizedBox(height: 18),
          HueHoldButton(
            'Hold to delete',
            onHeld: () => Navigator.of(c).pop(true),
          ),
          const SizedBox(height: 10),
          HueButton(
            'Keep this trip',
            secondary: true,
            onPressed: () => Navigator.of(c).pop(false),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final outbox = ref.read(tripOutboxProvider.notifier);
      final photos = ref.read(photoQueueProvider.notifier);
      final reminders = ref.read(remindersProvider.notifier);
      final saved = ref.read(savedTripsProvider.notifier);
      final box = ref.read(privateBoxProvider);
      await ref.read(plannerRepositoryProvider).deletePlan(widget.id);
      await outbox.forget(widget.id);
      await photos.forgetTrip(widget.id);
      await reminders.forget(widget.id);
      await saved.forget(widget.id);
      await box.remove('/plans/${widget.id}');
      await box.remove('/plans/${widget.id}/journal');
      await box.remove('/plans/${widget.id}/packing');
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
      return;
    }
    ref.invalidate(myPlansProvider);
    if (building) refreshStudioTrips(ref);
    if (mounted) context.go(building ? '/creator/trips' : '/trips');
  }

  Future<void> _editRoute(PlanView plan) =>
      editRoute(context, ref, widget.id, plan);

  Future<void> _setDates(PlanView plan) =>
      editDates(context, ref, widget.id, plan);

  Future<void> _addFlights(PlanView plan, int day) async {
    if (!await showFlightSheet(context, plan) || !mounted) return;
    await showAddBooking(context, ref, plan, kind: 'Flight', day: day);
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
    if (plan.summary.isOver()) {
      return t.kind == 'Stay'
          ? _addStay(plan, t, booked: true)
          : askHowItWas(context, ref, plan, t);
    }
    switch (t.kind) {
      case 'Flight' when t.byLand:
        booked && t.mode.isNotEmpty
            ? await journeyBooked(context, ref, plan, t.leg, t.mode)
            : await showJourney(context, ref, plan, t.leg);
      case 'Flight':
        booked
            ? await showAddBooking(
                context,
                ref,
                plan,
                kind: 'Flight',
                day: t.day,
              )
            : await _addFlights(plan, t.day);
      case 'Stay':
        await _addStay(plan, t, booked: booked);
      // From one country to the next: flights for that hop, with its date.
      case _ when !booked && t.bookAt.isNotEmpty:
        await showHueSheet<void>(
          context,
          title: '${t.from} to ${t.place}',
          sub: plan.answers.dayLabel(t.day),
          builder: (_, _) => BookWith(
            links: t.bookAt,
            title: 'Compare flights',
            surface: 'find-hop',
            tripId: widget.id,
            after: 'Add the ticket under Bookings when you have it.',
          ),
        );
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

  // ── Overview, the page before Day 1 ──

  List<Widget> _overview(PlanView plan) => [
    TripOverview(
      plan: plan,
      onDay: _goTo,
      onTab: (t) => setState(() => tab = t),
      onRoute: plan.canEdit ? () => _editRoute(plan) : null,
      nudge: plan.nudges.isEmpty
          ? null
          : NudgeCard(
              planId: widget.id,
              nudge: plan.nudges.first,
              margin: const EdgeInsets.only(bottom: 14),
            ),
      nextStep: !plan.canEdit
          ? null
          : NextStepCard(
              plan: plan,
              onSort: (t, {required booked}) => _sort(plan, t, booked: booked),
              onDates: () => _setDates(plan),
              onInvite: () => showShareTrip(
                context,
                widget.id,
                past: plan.summary.isOver(),
              ),
              onChecks: () => setState(() => tab = 'Before you go'),
            ),
      map: PlanMapCard(
        plan: plan,
        day: 0,
        onSelect: _details,
        onDay: _goTo,
        onExpand: (from) => openPlanMap(
          context,
          widget.id,
          day: 0,
          onSelect: _details,
          from: from,
        ),
      ),
      toBook: PlacesToBook(
        destination: plan.answers.destination,
        countryOf: plan.countryOf,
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
      onPublish: () => _publish(plan),
      weather: _weather(plan),
    ),
    if (plan.from case final from? when from.notes.isNotEmpty) ...[
      const SizedBox(height: 24),
      TripNotes(tripId: from.tripId, by: from.by, notes: from.notes),
    ],
  ];

  /// The trip to read, day by day. Its "Edit" comes back with the day.
  Future<void> _view() async {
    final at = await context.push<int>(
      '/trips/plan/${widget.id}/view${day > 0 ? '?day=$day' : ''}',
    );
    if (at == null || !mounted) return;
    setState(() => tab = 'Plan');
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) await _goTo(at);
  }

  /// The day on screen, always in view.
  Widget _dayMap(PlanView plan) => AnimatedSize(
    duration: HueMotion.of(context, HueMotion.soft),
    curve: HueMotion.curve,
    alignment: Alignment.topCenter,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
      child: _mapOpen
          ? PlanMapCard(
              plan: plan,
              day: day,
              height: 168,
              onSelect: _details,
              onDay: _goTo,
              onHide: () => setState(() => _mapOpen = false),
              onExpand: (from) => openPlanMap(
                context,
                widget.id,
                day: day,
                onSelect: _details,
                from: from,
              ),
            )
          : Center(
              child: TextButton.icon(
                onPressed: () => setState(() => _mapOpen = true),
                icon: const Icon(Icons.map_outlined, size: 18),
                label: Text(
                  'Show the map',
                  style: Hue.body(14, weight: FontWeight.w600, color: Hue.link),
                ),
              ),
            ),
    ),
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
    // A place they only pass through or visit for the day has no nights to set.
    final firsts = <int, PlanStop>{};
    var n = 1;
    for (final s in plan.stops) {
      if (s.nights > 0) firsts[s.day > 0 ? s.day : n] = s;
      n += s.nights;
    }
    return [
      for (final d in plan.days) ...[
        SizedBox(height: d.n == 1 ? 6 : 30),
        if (firsts[d.n] case final stop?)
          KeyedSubtree(
            key: _stopKeys.putIfAbsent(d.n, GlobalKey.new),
            child: _stopHeader(plan, stop, d),
          ),
        KeyedSubtree(
          key: _dayKeys.putIfAbsent(d.n, GlobalKey.new),
          child: _daySection(plan, d, first: firsts[d.n] != null),
        ),
      ],
      if (plan.canEdit && !plan.building && plan.days.last.last)
        _addDay(plan),
      const SizedBox(height: 14),
      WeatherCredits(_weather(plan)),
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

  Widget _stopHeader(PlanView plan, PlanStop stop, PlanDay d) {
    void nights(int n) => _run(() => _plan.setNights(stop.id, n));
    final label = nightsText(stop.nights);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: StopHead(
        stop: stop,
        country:
            plan.summary.countries.length > 1 && stop.country != stop.place
            ? stop.country
            : '',
        onExplore: stop.page == null
            ? null
            : () => context.push(
                ForTrip.link(
                  stop.page!,
                  planId: plan.canEdit ? widget.id : '',
                  day: d.n,
                  town: stop.place,
                  month: DateTime.tryParse(d.date)?.month ?? 0,
                ),
              ),
        trailing: plan.canEdit
            ? HueCounter(
                text: label,
                lessLabel: 'Fewer nights in ${stop.place}',
                moreLabel: 'More nights in ${stop.place}',
                onLess: stop.nights > 1 ? () => nights(stop.nights - 1) : null,
                onMore: stop.nights < 30 ? () => nights(stop.nights + 1) : null,
              )
            : Text(label, style: Hue.body(14, weight: FontWeight.w700)),
      ),
    );
  }

  TripWeather _weather(PlanView plan) => watchWeather(ref, widget.id, plan);

  /// [first] is right under the name of its stop, so it does not say it again.
  Widget _daySection(PlanView plan, PlanDay d, {bool first = false}) {
    final title = dayTitle(d, over: plan.summary.isOver());
    final where = first && d.where == d.place ? '' : d.where;
    final weather = _weather(plan);
    final pins = pinNumbers(d);
    final hops = {for (final h in d.hops) h.to: h};
    final noStay = plan.gaps
        .where((t) => t.kind == 'Stay' && d.n == t.day)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: DayHead(
                over: [
                  'Day ${d.n} of ${plan.days.length}',
                  if (d.date.isNotEmpty) d.label,
                  if (d.last) 'last day' else if (!d.homeward) where,
                ].where((e) => e.isNotEmpty).join(', '),
                title: first && title == d.place
                    ? 'Arriving in ${d.place}'
                    : title,
                weather: weather.days[d.n] == null
                    ? null
                    : DayWeatherLine(plan: plan, weather: weather, day: d.n),
              ),
            ),
            if (plan.canEdit)
              IconButton(
                tooltip: 'Name day ${d.n}',
                icon: Icon(Icons.edit_outlined, size: 18, color: Hue.muted),
                onPressed: () => nameDay(context, ref, widget.id, d),
              ),
            if (plan.canEdit)
              IconButton(
                tooltip: 'Add to day ${d.n}',
                icon: Icon(Icons.add_rounded, color: Hue.link),
                onPressed: () {
                  setState(() => day = d.n);
                  _addSheet(d);
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        HueCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (d.arrivals.isNotEmpty)
                MorningArrivals(day: d, onTap: _details),
              ...dayStart(
                d,
                onStay: _details,
                onWay: () => _wayFrom(plan, d),
                onCheckOut: plan.canEdit ? () => _checkOut(d) : null,
              ),
              if (d.items.isEmpty && d.homeward)
                _homeDay(plan, d)
              else if (d.items.isEmpty && d.home)
                const SizedBox(height: 12)
              else if (d.items.isEmpty)
                _emptyDay(plan, d)
              else if (!plan.canEdit)
                for (final (i, item) in d.items.indexed) ...[
                  ?_leaving(plan, d, i),
                  if (hops[item.id] case final hop?)
                    BetweenItems(
                      after: d.items[i - 1].title,
                      hop: hop,
                      onWay: () => _ways(d, hop, i, canAdd: false),
                    ),
                  ..._before(d, item, i),
                  _row(
                    plan,
                    item,
                    pins,
                    divider: i > 0 && hops[item.id] == null,
                  ),
                  ?airportAfter(d, item, onTap: () => _details(item.id)),
                ]
              else
                for (final (i, item) in d.items.indexed) ...[
                  ?_leaving(plan, d, i),
                  DropLine(drag: _drag, day: d.n, at: i, id: item.id),
                  if (i > 0)
                    BetweenItems(
                      after: d.items[i - 1].title,
                      hop: hops[item.id],
                      label: _toAirport(item),
                      onWay: hops[item.id] != null
                          ? () => _ways(d, hops[item.id]!, i, canAdd: true)
                          : _toAirport(item).isEmpty
                          ? null
                          : () => _airport(item),
                      onAdd: () => _addBetween(plan, d, i),
                    ),
                  ..._before(d, item, i),
                  _swipe(
                    item,
                    DragRow(
                      drag: _drag,
                      item: item,
                      onGrip: () => _moveSheet(plan, item),
                      child: _row(plan, item, pins, divider: false),
                    ),
                  ),
                  ?airportAfter(d, item, onTap: () => _details(item.id)),
                ],
              if (plan.canEdit)
                DropLine(drag: _drag, day: d.n, at: d.items.length),
              if (d.items.isNotEmpty) ?_leaving(plan, d, d.items.length),
              if (d.end case final end?)
                StayRow(
                  icon: Icons.keyboard_return_rounded,
                  title: 'Return to ${end.title}',
                  sub: wayWords(end),
                  action: plan.canEdit ? 'Add' : '',
                  onTap: plan.canEdit
                      ? () => _addBack(d, end.title)
                      : () => _details(end.itemId),
                )
              else if (plan.canEdit &&
                  d.last &&
                  !d.endsAway &&
                  d.canGoBackAt(d.items.length) &&
                  !d.items.any((i) => i.back))
                StayRow(
                  icon: Icons.keyboard_return_rounded,
                  title: 'Back to ${d.stayAt(d.items.length)}',
                  sub: 'Pick up your bags before you leave',
                  action: 'Add',
                  onTap: () => _addBack(d, d.stayAt(d.items.length)),
                ),
              if (plan.canEdit && d.items.isNotEmpty) _dayFooter(d),
              if (noStay != null && plan.canEdit)
                _StayGap(
                  todo: noStay,
                  over: plan.summary.isOver(),
                  divider: d.items.isNotEmpty,
                  onTap: () => _sort(plan, noStay, booked: false),
                ),
              if (d.overnight.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 12),
                  child: NightOnTheWay(to: d.overnight),
                )
              else if (d.leaves != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 12),
                  child: LeavesTonight(plan: plan, day: d, onTap: _details),
                ),
            ],
          ),
        ),
        for (final n in plan.nudges)
          if (n.day == d.n && !plan.building) NudgeCard(planId: widget.id, nudge: n),
      ],
    );
  }

  void _airport(PlanItem flight) =>
      showAirportRide(context, ref, widget.id, flight);

  /// The way to the airport of [item], where there is no ride on the day yet.
  String _toAirport(PlanItem item) =>
      item.ride == null ||
          item.ride!.itemId.isNotEmpty ||
          (item.leaves?.through ?? false)
      ? ''
      : rideWords(item.ride!);

  /// Above an item: home, when that is where they set out, and the airport.
  List<Widget> _before(PlanDay d, PlanItem item, int at) {
    final home = leavesHomeBefore(d, item);
    final way = _toAirport(item);
    return [
      if (home) const StayRow(icon: Icons.home_rounded, title: 'Leave home'),
      // Between two items the way is on the line with the +.
      if (way.isNotEmpty && at == 0)
        BetweenItems(
          after: home ? 'home' : 'the start',
          label: way,
          onWay: () => _airport(item),
        ),
      ?airportBefore(item, onTap: () => _airport(item)),
    ];
  }

  /// The + between two items: what goes there first, then its own page.
  Future<void> _addBetween(PlanView plan, PlanDay d, int at) async {
    final what = await askWhatToAdd(context, d, at);
    if (what == null || !mounted) return;
    final hop = d.hops
        .where((h) => h.to == d.items.elementAtOrNull(at)?.id)
        .firstOrNull;
    switch (what) {
      case AddHere.place:
        await _addSheet(d, 'Search', at);
      case AddHere.way when hop != null:
        await _ways(d, hop, at, canAdd: true);
      case AddHere.way when _toAirport(d.items[at]).isNotEmpty:
        _airport(d.items[at]);
      case AddHere.way:
        await _addSheet(d, 'Get around', at);
      case AddHere.note:
        await _addSheet(d, 'Note', at);
      case AddHere.back:
        await _addBack(d, d.stayAt(at), at: at);
      case AddHere.more:
        await _addSheet(d, '', at);
    }
  }

  /// After the last day: one more, there or on the way home.
  Widget _addDay(PlanView plan) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: HueCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
      child: StayRow(
        icon: Icons.add_rounded,
        title: 'Add a day',
        sub: 'Stay longer, or travel home overnight',
        onTap: () => _longer(plan),
      ),
    ),
  );

  Future<void> _longer(PlanView plan) async {
    final stop = plan.stops.lastWhere(
      (s) => s.nights > 0,
      orElse: () => plan.stops.last,
    );
    final more = await askMoreDays(
      context,
      place: stop.place,
      last: plan.days.last,
      canStay: stop.nights < 30 && plan.lastDay < Answers.maxDays,
    );
    if (more == null || !mounted) return;
    await _run(
      () => more == MoreDays.stay
          ? _plan.setNights(stop.id, stop.nights + 1)
          : _plan.setHomeNight(true),
      more == MoreDays.stay
          ? 'One more day in ${stop.place}'
          : 'Day ${plan.lastDay + 1} is for getting home',
    );
  }

  /// The day they only get home, with nothing on it.
  Widget _homeDay(PlanView plan, PlanDay d) {
    final way = plan.days[d.n - 2].items
        .where((i) => i.landsAfter > 0)
        .lastOrNull;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            d.arrivals.isEmpty
                ? 'You travel overnight and get home today.'
                : 'Welcome back.',
            style: Hue.body(14, color: Hue.ink2, height: 1.4),
          ),
          if (plan.canEdit)
            Wrap(
              spacing: 16,
              children: [
                TextButton(
                  onPressed: () => _addSheet(d),
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  child: Text(
                    'Add something',
                    style: Hue.body(
                      13,
                      weight: FontWeight.w600,
                      color: Hue.link,
                    ),
                  ),
                ),
                // A ticket says when they land, so only a plan can change it.
                if (way != null && !way.done)
                  TextButton(
                    onPressed: () => _run(
                      () => _plan.setHomeNight(false),
                      'You are home the same day',
                    ),
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    child: Text(
                      'Remove this day',
                      style: Hue.body(
                        13,
                        weight: FontWeight.w600,
                        color: Hue.link,
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// Checking out later in the day, before the item at [at].
  Widget? _leaving(PlanView plan, PlanDay d, int at) =>
      at == 0 || d.checkOut == null || d.checkOutAt != at
      ? null
      : checkOutRow(
          d,
          onStay: _details,
          onCheckOut: plan.canEdit ? () => _checkOut(d) : null,
        );

  Future<void> _checkOut(PlanDay d) => askStayTime(
    context,
    ref,
    widget.id,
    itemId: d.checkOut!.itemId,
    time: d.checkOut!.time,
    out: true,
  );

  /// [at] is the middle of a day; without it the day ends there.
  Future<void> _addBack(PlanDay d, String stay, {int? at}) => _run(
    () => _plan.addItem({...backBody(d.n, stay), 'at': ?at}),
    at != null || d.last ? 'Back to $stay added' : 'Day ${d.n} ends at $stay',
  );

  /// The ways from the stay to the first place; the picked one goes before it.
  Future<void> _wayFrom(PlanView plan, PlanDay d) async {
    final start = d.start!;
    final at = d.items.indexWhere((i) => i.id == start.placeId);
    final way = await showWays(
      context,
      from: start.title,
      to: at < 0 ? '' : d.items[at].title,
      hop: Hop(from: start.itemId, to: start.placeId, options: start.options),
      canAdd: plan.canEdit && at >= 0,
    );
    if (way == null || !mounted) return;
    await _run(
      () => _plan.addItem({...wayBody(d.n, way), 'at': at}),
      '${way.mode} added',
    );
  }

  /// Another place, or anything else, where the day ends.
  Widget _dayFooter(PlanDay d) {
    Widget add(String label, IconData icon, String tab) => Expanded(
      child: TextButton.icon(
        // Below the way back to the stay they go out again.
        onPressed: () => _addSheet(
          d,
          tab,
          d.items.last.back ? d.items.length : null,
        ),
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
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Hue.hair)),
      ),
      child: Row(
        children: [
          add('Add a place', Icons.add_location_alt_outlined, 'Search'),
          add('More', Icons.add_circle_outline_rounded, ''),
        ],
      ),
    );
  }

  /// The ways to the item at [at]; the picked one goes right before it.
  Future<void> _ways(PlanDay d, Hop hop, int at, {required bool canAdd}) async {
    final way = await showWays(
      context,
      from: d.fromOf(hop),
      to: d.items.where((i) => i.id == hop.to).firstOrNull?.title ?? '',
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
    onBook: plan.canEdit &&
            !plan.building &&
            (item.done || !plan.summary.isOver())
        ? () => _bookSheet(item)
        : null,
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
                  onPressed: () => _addSheet(d, 'Search'),
                ),
              ),
              if (!plan.summary.isOver()) ...[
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
        await _run(() => _plan.removeItem(item.id), 'Removed ${shownTitle(item.title)}');
      }
      return;
    }
    try {
      final undo = await _plan.applyChanges([
        TripChange('', 'remove', {'type': 'remove', 'itemId': item.id}),
      ]);
      if (mounted) {
        toastUndo(context, ref, widget.id, 'Removed ${shownTitle(item.title)}', undo);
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

  Future<void> _addOffer(
    PlanDay d,
    Offer o,
    Map<String, dynamic> Function(Map<String, dynamic>) here,
  ) => _run(
    () => _plan.addItem(here({
      'day': d.n,
      'kind': plannerItemKinds.contains(o.kind) ? o.kind : 'Activity',
      'title': o.title,
      'sub': o.sub,
      // It has a partner to book with, so it waits in Bookings.
      if (o.bookAt.isNotEmpty) 'booking': 'to_book',
      'source': 'partner',
    })),
    'Added to day ${d.n}',
  );

  /// Everything that can go on a day. [first] is only where it opens: the day
  /// can be changed at the top. [at] puts it between two items of that day.
  Future<void> _addSheet(
    PlanDay first, [
    String start = '',
    int? at,
  ]) async {
    final plan = ref.read(planProvider(widget.id)).asData?.value;
    if (plan == null) return;
    var d = first;
    String country() => plan.countryOn(d);
    // They write down what they did: nothing to sell or suggest any more.
    final over = plan.summary.isOver();
    Map<String, dynamic> here(Map<String, dynamic> item, [int i = 0]) => {
      ...item,
      if (at != null && d.n == first.n) 'at': at + i,
    };
    var tab = start;
    await showHueSheet<void>(
      context,
      title: 'Add to your trip',
      sub: at == null || at < 1 ? '' : 'After ${first.items[at - 1].title}',
      builder: (sheetContext, setSheet) {
        // Asks for itself: the sheet is not redrawn when the page behind it is.
        Widget offerList(String t) => Consumer(
          builder: (context, ref, _) => ref
              .watch(dayOffersProvider((planId: widget.id, day: d.n)))
              .when(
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
                                  destination: country(),
                                  kind: row.kind,
                                ),
                                links: row.bookAt,
                                surface: 'add-to-day',
                                tripId: widget.id,
                                action: 'Add to day ${d.n}',
                                onAction: () async {
                                  Navigator.of(sheetContext).pop();
                                  await _addOffer(d, row, here);
                                },
                              ),
                        onAdd: () async {
                          Navigator.of(sheetContext).pop();
                          await _addOffer(d, row, here);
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
                          destination: country(),
                          place: d.place,
                        ),
                        surface: 'add-to-day-nearby',
                        title: 'Popular in ${d.place}',
                        tripId: widget.id,
                        addLabel: 'Add to day ${d.n}',
                        onAdd: (p) async {
                          Navigator.of(sheetContext).pop();
                          await _run(
                            () => _plan.addItem(here(nearbyItemBody(d.n, p))),
                            'Added to day ${d.n}',
                          );
                        },
                      ),
                  ],
                ),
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
            if (tab.isEmpty)
              AddHome(
                planId: widget.id,
                day: d.n,
                onPage: (t) => setSheet(() => tab = t),
                onStay: (todo) {
                  Navigator.of(sheetContext).pop();
                  _sort(plan, todo, booked: false);
                },
                onBack: (end) async {
                  Navigator.of(sheetContext).pop();
                  await _addBack(d, end.title);
                },
                onBooking: () {
                  Navigator.of(sheetContext).pop();
                  showAddBooking(context, ref, plan, day: d.n);
                },
              )
            else ...[
              AddPageHead(page: tab, onBack: () => setSheet(() => tab = '')),
              const SizedBox(height: 8),
            ],
            if (tab == 'Search')
              PlaceSearchPanel(
                planId: widget.id,
                day: d.n,
                place: d.place,
                destination: country(),
                date: DateTime.tryParse(d.date),
                focus: start != 'Search',
                onPick: (p) => _plan.addItem(here(placeItemBody(d.n, p))),
              ),
            if (tab == 'Saved')
              SavedForTrip(
                planId: widget.id,
                day: d.n,
                onAdd: (k) => _plan.addItem(here(keptItemBody(d.n, k))),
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
                destination: country(),
                onAdd: (items) async {
                  await _run(() async {
                    final left = await _plan.addItems([
                      for (final (i, item) in items.indexed) here(item, i),
                    ]);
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
            if (tab == 'Activities' || tab == 'Food')
              PlaceSearchPanel(
                key: ValueKey('$tab ${d.n}'),
                planId: widget.id,
                day: d.n,
                place: d.place,
                destination: country(),
                date: DateTime.tryParse(d.date),
                want: tab == 'Food' ? 'eat' : 'do',
                ownSub: over ? 'As something you did' : 'Book it later, from your day',
                onPick: (p) => _plan.addItem(here(placeItemBody(d.n, p))),
                onOwn: tab == 'Food'
                    ? null
                    : (words) async {
                        Navigator.of(sheetContext).pop();
                        await _run(
                          () => _plan.addItem(
                            here({
                              'day': d.n,
                              'kind': 'Activity',
                              'title': words,
                              'booking': over ? 'none' : 'to_book',
                              'source': 'search',
                            }),
                          ),
                          'Added to day ${d.n}',
                        );
                      },
                idle: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    BestHere(
                      planId: widget.id,
                      day: d.n,
                      stop: plan.stops
                          .where((s) => s.place == d.place)
                          .firstOrNull,
                      food: tab == 'Food',
                    ),
                    if (!over) offerList(tab),
                  ],
                ),
              ),
            if (tab == 'Reel')
              CreatorReelForm(
                onAdd: (link) async {
                  Navigator.of(sheetContext).pop();
                  await _run(
                    () => _plan.addItem(here(reelItemBody(d.n, link))),
                    'Reel added to day ${d.n}',
                  );
                },
              ),
            if (tab == 'Buy')
              CreatorThings(
                onAdd: (name) async {
                  Navigator.of(sheetContext).pop();
                  await _run(
                    () => _plan.addItem(here(thingItemBody(d.n, name))),
                    'Added to day ${d.n}',
                  );
                },
              ),
            if (tab == 'Note')
              _NoteForm(
                day: d.n,
                focus: true,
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
            if (item.creatorLink case final link?) ...[
              CreatorLinkButton(link),
              const SizedBox(height: 16),
            ],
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
    // Nothing is to be booked any more, only written down.
    final after = plan.summary.isOver();
    final open = items.where((i) => !i.done && !after).toList();
    final done = items.where((i) => i.done || after).toList();
    final b = plan.summary.bookings;
    final bed = plan.todo.where((t) => t.kind == 'Stay').firstOrNull;
    final over = plan.summary.isOver();
    // The count includes flights and nights with nothing added yet.
    final total = b.total;
    // A journey with both ends known reads best as a ticket.
    final passes = done.where((i) => journeyEnds(i) != null).toList();
    final others = [
      for (final i in done)
        if (!passes.contains(i)) i,
    ];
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
                  onBook: plan.canEdit && (item.done || !over)
                      ? () => _bookSheet(item)
                      : null,
                  onTap: () => _details(item.id),
                ),
            ],
          ),
        ),
      ],
    );
    return [
      if (plan.canEdit && FoundBookingsCard.shows(ref, planId: widget.id))
        FoundBookingsCard(planId: widget.id),
      if (plan.canEdit)
        HueCard(
          color: Hue.mint,
          onTap: () => showAddBooking(context, ref, plan, day: _onDay),
          child: Row(
            children: [
              Icon(Icons.add_circle_rounded, color: Hue.green, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      over ? 'Add a flight, stay or ticket' : 'Add a booking',
                      style: Hue.body(
                        16,
                        weight: FontWeight.w700,
                        color: Hue.green,
                      ),
                    ),
                    Text(
                      over
                          ? 'As it was, for you and for whoever plans from it.'
                          : 'Upload the ticket or type it in. We put it on the right day.',
                      style: Hue.body(13, color: Hue.green, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
        )
      else if (!plan.canEdit)
        Text(
          'Codes and tickets are only shown to people who can edit this trip.',
          style: Hue.body(13, color: Hue.muted, height: 1.4),
        ),
      if (plan.canEdit &&
          !over &&
          (ref.watch(foundInboxProvider).value?.on ?? false))
        const ForwardCard(),
      if (total > 0 && !over)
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
      if (passes.isNotEmpty)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(over ? 'HOW YOU TRAVELLED' : 'YOUR TICKETS', style: Hue.label()),
            const SizedBox(height: 8),
            for (final (i, item) in passes.indexed) ...[
              if (i > 0) const SizedBox(height: 12),
              JourneyPass(
                item: item,
                when: plan.answers.dayLabel(item.day),
                actions: _BookedActions(planId: widget.id, item: item),
                onTap: () => _details(item.id),
              ),
            ],
          ],
        ),
      if (others.isNotEmpty) group(over ? 'STAYS AND MORE' : 'BOOKED', others),
      if (open.isNotEmpty) group('TO BOOK', open),
      if (plan.gaps.isNotEmpty && (plan.canEdit || !over))
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(over ? 'NOT WRITTEN DOWN YET' : 'STILL TO SORT', style: Hue.label()),
            const SizedBox(height: 8),
            HueCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              child: Column(
                children: [
                  for (final (i, t) in plan.gaps.indexed)
                    _TodoRow(
                      todo: t,
                      question: over ? missingTitle(t, plan) : '',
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
      if (items.isEmpty && plan.gaps.isEmpty)
        Text(over ? 'No flights or stays written down.' : 'Nothing booked yet.', style: Hue.body(13, color: Hue.muted)),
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
    required this.onMenu,
    this.onName,
  });
  final PlanView plan;
  final VoidCallback onBack;

  /// Null: it cannot be renamed from here.
  final VoidCallback? onName;

  /// Null: nobody else is on it.
  final VoidCallback? onShare;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final s = plan.summary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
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
                Semantics(
                  button: onName != null,
                  hint: onName == null ? null : 'Rename trip',
                  child: InkWell(
                    onTap: onName,
                    borderRadius: BorderRadius.circular(8),
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            s.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Hue.display(21),
                          ),
                        ),
                        if (onName != null) ...[
                          const SizedBox(width: 6),
                          Icon(
                            Icons.edit_outlined,
                            size: 15,
                            color: Hue.muted,
                          ),
                        ],
                      ],
                    ),
                  ),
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
          const SizedBox(width: 4),
          if (onShare != null) Tooltip(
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
                    : Icon(
                        Icons.person_add_alt_1_outlined,
                        size: 22,
                        color: Hue.link,
                      ),
              ),
            ),
          ),
          HueRoundButton(
            icon: Icons.more_horiz_rounded,
            label: 'Trip menu',
            onTap: onMenu,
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
    required this.over,
    required this.divider,
    required this.onTap,
  });
  final PlanTodo todo;

  /// They are back: where was it, not where will it be.
  final bool over;
  final bool divider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Hue.hair)),
      ),
      child: Row(
        children: [
          const KindMark('Stay', size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '${over ? 'Where did you stay? ' : 'No stay yet for '}${todo.nights} ${todo.nights == 1 ? 'night' : 'nights'}${todo.nightBefore ? ', from before you land' : ''}',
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
          icon: Icon(Icons.qr_code_2_rounded, color: Hue.link),
          onPressed: () => _ticket(context, ref),
        )
      else if (item.confirmation.isEmpty)
        Icon(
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
    this.question = '',
    required this.label,
    required this.divider,
    required this.onTap,
  });
  final PlanTodo todo;

  /// Asked instead, about a trip they made.
  final String question;
  final String label;
  final bool divider;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = todo;
    final nights = '${t.nights} ${t.nights == 1 ? 'night' : 'nights'}';
    final (title, sub) = switch (t.kind) {
      'Stay' when question.isNotEmpty => (question, '$nights from $label'),
      _ when question.isNotEmpty => (question, label),
      'Flight' when t.byLand => (
        '${t.mode.isEmpty ? 'Getting' : t.mode} ${t.leg == 'home' ? 'home' : 'to ${t.place}'}',
        t.mode.isEmpty ? 'Pick a way, $label' : 'Not booked yet, $label',
      ),
      'Flight' when t.place == 'home' => ('Flight home', label),
      'Flight' => ('Flight to ${t.place}', label),
      'Stay' => (
        'Stay in ${t.place}',
        t.nightBefore
            ? '$nights from $label, plus the night before'
            : '$nights from $label',
      ),
      _ => ('${t.from} to ${t.place}', 'How to get there, $label'),
    };
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: divider
              ? Border(top: BorderSide(color: Hue.hair))
              : null,
        ),
        child: Row(
          children: [
            KindMark(t.kind == 'Move' ? 'Commute' : t.mark, size: 36),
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
