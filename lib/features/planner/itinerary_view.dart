import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import 'between_items.dart';
import 'book_with.dart' show partnerDisclosure;
import 'plan_extras.dart';
import 'plan_map.dart';
import 'plan_sheets.dart' show saveBookings, showStaySheet;
import 'planner_models.dart';
import 'planner_repository.dart';
import 'share_trip_sheet.dart';

/// The trip to read, not to change: the same page as a shared itinerary on the
/// website. An overview, then one page a day with its stops in order, how to
/// get from one to the next, and where you sleep.
class ItineraryView extends ConsumerStatefulWidget {
  const ItineraryView({super.key, required this.planId, this.day = 0});
  final String planId;

  /// 0 opens on the overview.
  final int day;

  @override
  ConsumerState<ItineraryView> createState() => _ItineraryViewState();
}

class _ItineraryViewState extends ConsumerState<ItineraryView> {
  late int day = widget.day;
  final _chips = <int, GlobalKey>{};

  void _go(int n) {
    HapticFeedback.selectionClick();
    setState(() => day = n);
    _showChip();
  }

  void _showChip() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final chip = _chips[day]?.currentContext;
    if (chip == null || !chip.mounted) return;
    Scrollable.ensureVisible(
      chip,
      alignment: 0.5,
      duration: HueMotion.of(chip, HueMotion.soft),
    );
  });

  @override
  void initState() {
    super.initState();
    if (day > 0) _showChip();
  }

  void _details(String id, {bool booking = false}) =>
      showItemSheet(context, ref, widget.planId, id, booking: booking);

  @override
  Widget build(BuildContext context) {
    void back() => context.canPop()
        ? context.pop()
        : context.go('/trips/plan/${widget.planId}');
    final async = ref.watch(planProvider(widget.planId));
    final plan = async.asData?.value;
    if (plan == null) {
      return HuePage(
        back: true,
        onBack: back,
        title: 'Itinerary',
        children: [
          if (async.hasError)
            HueError(
              error: async.error!,
              onRetry: () => ref.invalidate(planProvider(widget.planId)),
            )
          else ...const [HueLoading(height: 200), HueLoading(height: 240)],
        ],
      );
    }
    if (day < 0 || day > plan.days.length) day = 0;
    final s = plan.summary;
    return Scaffold(
      backgroundColor: Hue.ground,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: Row(
                children: [
                  HueRoundButton(
                    icon: Icons.arrow_back_ios_new_rounded,
                    label: 'Back',
                    onTap: back,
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
                  if (plan.canEdit)
                    HueRoundButton(
                      icon: Icons.ios_share_rounded,
                      label: 'Share this trip',
                      onTap: () => showShareTrip(context, widget.planId),
                    ),
                ],
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 10),
              child: Row(
                children: [
                  for (var n = 0; n <= plan.days.length; n++)
                    Padding(
                      key: _chips.putIfAbsent(n, GlobalKey.new),
                      padding: const EdgeInsets.only(right: 8),
                      child: HueChip(
                        n == 0 ? 'Overview' : 'Day $n',
                        selected: n == day,
                        onTap: () => _go(n),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1, color: Hue.line),
            Expanded(
              child: HueSwap(
                id: day,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    16,
                    20,
                    28 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: day == 0
                      ? _overview(plan)
                      : _day(plan, plan.days[day - 1]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _map(PlanView plan, {required int day}) => PlanMapCard(
    plan: plan,
    day: plan.days[day == 0 ? 0 : day - 1],
    whole: day == 0,
    onSelect: _details,
    onDay: _go,
    onExpand: () =>
        openPlanMap(context, widget.planId, day: day, onSelect: _details),
  );

  List<Widget> _overview(PlanView plan) => [
    if (plan.days.isNotEmpty) _map(plan, day: 0),
    const SizedBox(height: 22),
    Text(
      plan.days.length == 1 ? 'Your day' : 'Your ${plan.days.length} days',
      style: Hue.display(24),
    ),
    if (plan.stops.isNotEmpty) ...[
      const SizedBox(height: 4),
      Text(
        [
          for (final s in plan.stops)
            '${s.nights} ${s.nights == 1 ? 'night' : 'nights'} in ${s.place}',
        ].join(', '),
        style: Hue.body(14, color: Hue.muted, height: 1.45),
      ),
    ],
    const SizedBox(height: 10),
    for (final (i, d) in plan.days.indexed)
      InkWell(
        onTap: () => _go(d.n),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            border: i == 0
                ? null
                : const Border(top: BorderSide(color: Hue.line)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Number('${d.n}'),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dayTitle(d),
                      style: Hue.body(16, weight: FontWeight.w700, height: 1.3),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (d.date.isNotEmpty) d.label,
                        d.place,
                      ].where((e) => e.isNotEmpty).join(', '),
                      style: Hue.body(13, color: Hue.muted),
                    ),
                    if (d.planned.isNotEmpty && d.planned != dayTitle(d)) ...[
                      const SizedBox(height: 4),
                      Text(
                        d.planned,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Hue.body(14, color: Hue.ink2, height: 1.4),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Hue.muted),
            ],
          ),
        ),
      ),
    const SizedBox(height: 8),
    if (plan.days.isNotEmpty)
      HueButton('Start with day 1', onPressed: () => _go(1)),
  ];

  List<Widget> _day(PlanView plan, PlanDay d) {
    final hops = {for (final h in d.hops) h.to: h};
    final numbers = <String, int>{};
    for (final i in d.items) {
      if (i.place?.hasPoint ?? false) numbers[i.id] = numbers.length + 1;
    }
    final gap = !plan.canEdit || d.stay.isNotEmpty
        ? null
        : plan.todo
              .where(
                (t) =>
                    t.kind == 'Stay' && t.day <= d.n && d.n < t.day + t.nights,
              )
              .firstOrNull;
    final stay = plan.days
        .expand((x) => x.items)
        .where((i) => i.kind == 'Stay' && i.title == d.stay)
        .firstOrNull;
    final sells = d.items.any(
      (i) => !i.done && i.bookAt.any((l) => l.affiliate),
    );
    return [
      _map(plan, day: d.n),
      const SizedBox(height: 20),
      Text(
        [
          'Day ${d.n} of ${plan.days.length}',
          if (d.date.isNotEmpty) d.label,
          d.place,
        ].where((e) => e.isNotEmpty).join(', '),
        style: Hue.body(14, color: Hue.muted),
      ),
      const SizedBox(height: 4),
      Text(dayTitle(d), style: Hue.display(26, height: 1.2)),
      const SizedBox(height: 18),
      if (d.items.isEmpty)
        Text('Nothing planned yet.', style: Hue.body(15, color: Hue.muted)),
      for (final (i, item) in d.items.indexed)
        _Stop(
          item: item,
          number: numbers[item.id] ?? 0,
          hop: hops[item.id],
          last: i == d.items.length - 1,
          onHop: () => showWays(
            context,
            from:
                d.items
                    .where((x) => x.id == hops[item.id]!.from)
                    .firstOrNull
                    ?.title ??
                '',
            to: item.title,
            hop: hops[item.id]!,
            canAdd: false,
          ),
          onDetails: () => _details(item.id),
          onBook: item.bookable && !item.done && item.bookAt.isNotEmpty
              ? () => _details(item.id, booking: true)
              : null,
        ),
      if (!d.last) ...[
        const SizedBox(height: 6),
        HueCard(
          color: Hue.sand,
          padding: const EdgeInsets.all(14),
          onTap: gap != null
              ? () => _findStay(plan, gap)
              : stay == null
              ? null
              : () => _details(stay.id),
          child: Row(
            children: [
              const KindMark('Stay', size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tonight', style: Hue.body(13, color: Hue.muted)),
                    Text(
                      d.stay.isEmpty ? 'No stay yet' : d.stay,
                      style: Hue.body(15, weight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              if (gap != null)
                Text(
                  'See stays',
                  style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
                )
              else if (stay != null)
                const Icon(Icons.chevron_right_rounded, color: Hue.muted),
            ],
          ),
        ),
      ],
      if (d.hops.isNotEmpty || sells) ...[
        const SizedBox(height: 14),
        Text(
          [
            if (d.hops.isNotEmpty)
              'Travel times are typical. Check the live ones on Google Maps.',
            if (sells) partnerDisclosure,
          ].join(' '),
          style: Hue.body(12, color: Hue.muted, height: 1.45),
        ),
      ],
      const SizedBox(height: 20),
      Row(
        children: [
          Expanded(
            child: HueButton(
              d.n == 1 ? 'Overview' : 'Day ${d.n - 1}',
              icon: Icons.arrow_back_rounded,
              secondary: true,
              onPressed: () => _go(d.n - 1),
            ),
          ),
          if (d.n < plan.days.length) ...[
            const SizedBox(width: 10),
            Expanded(
              child: HueButton(
                'Day ${d.n + 1}',
                icon: Icons.arrow_forward_rounded,
                secondary: true,
                onPressed: () => _go(d.n + 1),
              ),
            ),
          ],
        ],
      ),
    ];
  }

  Future<void> _findStay(PlanView plan, PlanTodo gap) async {
    try {
      final booked = await showStaySheet(
        context,
        ref,
        plan,
        place: gap.place,
        day: gap.day,
        nights: gap.nights,
      );
      if (booked != null) await saveBookings(ref, widget.planId, [booked]);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    }
  }
}

/// A day in a few words: its first two things to do, or where it is.
String dayTitle(PlanDay d) {
  final names = [
    for (final i in d.items)
      if (const {'Activity', 'Sight', 'Food'}.contains(i.kind)) i.title,
  ].take(2);
  return names.isEmpty
      ? (d.place.isEmpty
            ? 'Day ${d.n}'
            : d.items.isEmpty
            ? 'Free day in ${d.place}'
            : d.place)
      : names.join(' and ');
}

class _Number extends StatelessWidget {
  const _Number(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 32,
    alignment: Alignment.center,
    decoration: const BoxDecoration(color: Hue.brand, shape: BoxShape.circle),
    child: Text(
      text,
      textScaler: TextScaler.noScaling,
      style: Hue.body(14, weight: FontWeight.w700, color: Colors.white),
    ),
  );
}

/// One item of the day on a line that runs from the first to the last.
class _Stop extends StatelessWidget {
  const _Stop({
    required this.item,
    required this.number,
    required this.hop,
    required this.last,
    required this.onHop,
    required this.onDetails,
    required this.onBook,
  });
  final PlanItem item;

  /// As on the map. 0: it has no pin.
  final int number;
  final Hop? hop;
  final bool last;
  final VoidCallback onHop;
  final VoidCallback onDetails;
  final VoidCallback? onBook;

  @override
  Widget build(BuildContext context) {
    final note = item.kind == 'Note';
    final way = hop?.options.first;
    final about = item.guide?.brief ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (way != null)
          IntrinsicHeight(
            child: Row(
              children: [
                const SizedBox(
                  width: 32,
                  child: Center(child: VerticalDivider(color: Hue.line)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: InkWell(
                    onTap: onHop,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 4, 0, 14),
                      child: Row(
                        children: [
                          Icon(wayIcon(way), size: 18, color: Hue.muted),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${way.mode}, ${way.sub}',
                              style: Hue.body(13, color: Hue.muted),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 32,
                child: Column(
                  children: [
                    if (number > 0)
                      _Number('$number')
                    else
                      Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          color: Hue.sand,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Hue.kindIcon(item.kind),
                          size: 17,
                          color: Hue.ink2,
                        ),
                      ),
                    if (!last)
                      Expanded(child: Container(width: 1, color: Hue.line)),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          note ? 'Note' : _kindName(item.kind),
                          item.time,
                        ].where((e) => e.isNotEmpty).join(', '),
                        style: Hue.body(13, color: Hue.muted),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        item.title,
                        style: note
                            ? Hue.body(15, height: 1.45)
                            : Hue.body(
                                16,
                                weight: FontWeight.w700,
                                height: 1.3,
                              ),
                      ),
                      if (item.kind == 'Stay' && item.nights > 0)
                        Text(
                          '${item.nights} ${item.nights == 1 ? 'night' : 'nights'}',
                          style: Hue.body(14, color: Hue.ink2, height: 1.45),
                        )
                      else if (about.isNotEmpty || item.sub.isNotEmpty)
                        Text(
                          about.isNotEmpty ? about : item.sub,
                          style: Hue.body(14, color: Hue.ink2, height: 1.45),
                        ),
                      if (!note) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (onBook != null)
                              HueButton(
                                'Book now',
                                expand: false,
                                onPressed: onBook,
                              ),
                            HueButton(
                              'See details',
                              expand: false,
                              secondary: true,
                              onPressed: onDetails,
                            ),
                            if (item.done)
                              const HueBadge(
                                'Booked',
                                bg: Hue.mint,
                                fg: Hue.green,
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _kindName(String kind) => switch (kind) {
  'Sight' || 'Place' => 'To see',
  'Food' => 'To eat',
  'Activity' => 'To do',
  'Commute' => 'Getting around',
  _ => kind,
};
