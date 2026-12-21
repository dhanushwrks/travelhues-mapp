import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_widgets.dart';
import 'traveler_tabs.dart';

const _itemKinds = {
  'Flight',
  'Train',
  'Ferry',
  'Stay',
  'Activity',
  'Food',
  'Sight',
  'Commute',
  'Note',
};

/// The trip workspace: map, day tabs, items to book, partner picks.
class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key, required this.id, this.tab = 'Plan'});
  final String id;
  final String tab;

  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  late String tab = widget.tab;
  int day = 1;
  bool wholeTrip = false;

  PlanController get _plan => ref.read(planProvider(widget.id).notifier);

  Future<void> _run(Future<void> Function() call, [String? done]) async {
    try {
      await call();
      ref.invalidate(dayOffersProvider);
      if (done != null && mounted) hueToast(context, done);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(planProvider(widget.id));
    return async.when(
      loading: () => const HuePage(
        back: true,
        title: 'Opening your plan',
        children: [HueLoading(height: 240), HueLoading(height: 200)],
      ),
      error: (e, _) => HuePage(
        back: true,
        title: 'Plan',
        children: [
          HueError(
            error: e,
            onRetry: () => ref.invalidate(planProvider(widget.id)),
          ),
        ],
      ),
      data: (plan) {
        final days = plan.days;
        if (day > days.length) day = days.length;
        return HuePage(
          back: true,
          onBack: () => context.canPop() ? context.pop() : context.go('/trips'),
          title: plan.summary.title,
          sub:
              '${plan.summary.dateRange} · ${plan.summary.travellers} ${plan.summary.travellers == 1 ? 'traveller' : 'travellers'}',
          actions: [
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: const Icon(Icons.more_horiz_rounded, color: Hue.ink),
              onSelected: (v) async {
                if (v != 'delete') return;
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('Delete this plan?'),
                    content: const Text(
                      'Its days and bookings list are removed. Bookings you made with partners are not cancelled.',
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
                await _run(
                  () =>
                      ref.read(plannerRepositoryProvider).deletePlan(widget.id),
                );
                ref.invalidate(myPlansProvider);
                if (context.mounted) context.go('/trips');
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'delete', child: Text('Delete plan')),
              ],
            ),
          ],
          onRefresh: () async => ref.invalidate(planProvider(widget.id)),
          children: [
            HueSegment(
              options: const ['Plan', 'Bookings', 'Before you go'],
              value: tab,
              onChanged: (v) => setState(() => tab = v),
            ),
            if (tab == 'Plan') ..._planTab(plan, days),
            if (tab == 'Bookings') ..._bookingsTab(plan),
            if (tab == 'Before you go') ..._checksTab(plan),
          ],
        );
      },
    );
  }

  // ── Plan tab ──

  List<Widget> _planTab(PlanView plan, List<PlanDay> days) {
    if (days.isEmpty) {
      return [
        Text(
          'This plan has no days yet.',
          style: Hue.body(13, color: Hue.muted),
        ),
      ];
    }
    final d = days[day - 1];
    final toBook = d.items.where((i) => i.bookable && !i.done).length;
    final stop = plan.stops.where((s) => s.place == d.place).firstOrNull;
    return [
      _MapCard(
        plan: plan,
        day: d,
        whole: wholeTrip,
        onToggle: (v) => setState(() => wholeTrip = v),
      ),
      SizedBox(
        height: 64,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: days.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final sel = days[i].n == day;
            return Semantics(
              selected: sel,
              button: true,
              label: 'Day ${days[i].n}, ${days[i].label}',
              child: GestureDetector(
                onTap: () => setState(() => day = days[i].n),
                child: Container(
                  width: 54,
                  decoration: BoxDecoration(
                    color: sel ? Hue.ink : Hue.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: sel ? Hue.ink : Hue.line),
                  ),
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        days[i].dow.toUpperCase(),
                        style: Hue.body(
                          10,
                          weight: FontWeight.w700,
                          color: sel ? Hue.peach : Hue.muted,
                        ),
                      ),
                      Text(
                        days[i].num,
                        style: Hue.display(
                          19,
                          color: sel ? Colors.white : Hue.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Day ${d.n} · ${d.place}', style: Hue.display(22)),
          Text(
            toBook == 0
                ? '${d.label} · nothing left to book'
                : '${d.label} · $toBook to book on this day',
            style: Hue.body(13, color: Hue.muted),
          ),
        ],
      ),
      HueCard(
        color: Hue.hair,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            const KindMark('Stay', size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    d.last ? 'Flying home' : d.stay,
                    style: Hue.body(14, weight: FontWeight.w700),
                  ),
                  Text(
                    d.last ? 'Check out in the morning' : 'Stay in ${d.place}',
                    style: Hue.body(12, color: Hue.muted),
                  ),
                ],
              ),
            ),
            if (stop != null && !d.last)
              HueCounter(
                text: '${stop.nights} ${stop.nights == 1 ? 'night' : 'nights'}',
                lessLabel: 'Fewer nights in ${stop.place}',
                moreLabel: 'More nights in ${stop.place}',
                onLess: stop.nights > 1
                    ? () =>
                          _run(() => _plan.setNights(stop.id, stop.nights - 1))
                    : null,
                onMore: stop.nights < 30
                    ? () =>
                          _run(() => _plan.setNights(stop.id, stop.nights + 1))
                    : null,
              ),
          ],
        ),
      ),
      HueCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        child: d.items.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Nothing planned yet. Add a place or a partner pick.',
                  style: Hue.body(13, color: Hue.muted),
                ),
              )
            : Column(
                children: [
                  for (var i = 0; i < d.items.length; i++)
                    PlanItemRow(
                      item: d.items[i],
                      mark: '${i + 1}',
                      divider: i > 0,
                      onBook: () => _bookSheet(d.items[i]),
                      onRemove:
                          const {
                            'search',
                            'note',
                            'partner',
                            'ai',
                            'reel',
                          }.contains(d.items[i].source)
                          ? () => _run(
                              () => _plan.removeItem(d.items[i].id),
                              'Removed ${d.items[i].title}',
                            )
                          : null,
                    ),
                ],
              ),
      ),
      Row(
        children: [
          Expanded(
            child: HueButton(
              'Add to this day',
              icon: Icons.add_rounded,
              onPressed: () => _addSheet(d),
            ),
          ),
        ],
      ),
      _Picks(planId: widget.id, day: d, onAdd: (o) => _addOffer(d, o)),
    ];
  }

  Future<void> _addOffer(PlanDay d, Offer o) => _run(
    () => _plan.addItem({
      'day': d.n,
      'kind': _itemKinds.contains(o.kind) ? o.kind : 'Activity',
      'title': o.title,
      'sub': o.sub,
      'price': o.price,
      'partner': o.partner,
      'source': 'partner',
    }),
    'Added to day ${d.n}',
  );

  Future<void> _addSheet(PlanDay d) async {
    var tab = 'Search';
    var query = '';
    final note = TextEditingController();
    await showHueSheet<void>(
      context,
      title: 'Add to day ${d.n}',
      sub: '${d.place} · ${d.label}',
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
                  onAdd: () async {
                    Navigator.of(sheetContext).pop();
                    await _addOffer(d, row);
                  },
                ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Sample partner offers. Prices are for planning.',
                  style: Hue.body(11, color: Hue.muted),
                ),
              ),
            ],
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final t in const [
                    'Search',
                    'Saved reels',
                    'Stays',
                    'Activities',
                    'Food',
                    'Commute',
                    'Note',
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
            if (tab == 'Search') ...[
              TextField(
                autofocus: false,
                onChanged: (v) =>
                    setSheet(() => query = v.trim().toLowerCase()),
                style: Hue.body(14),
                decoration: InputDecoration(
                  hintText: 'Search places in ${d.place}',
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: Hue.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: const BorderSide(color: Hue.line),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: const BorderSide(color: Hue.line),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              offers.when(
                loading: () => const HueLoading(height: 120),
                error: (e, _) => HueError(
                  error: e,
                  onRetry: () => ref.invalidate(dayOffersProvider),
                ),
                data: (o) {
                  final list = o.places
                      .where(
                        (p) =>
                            query.isEmpty ||
                            p.name.toLowerCase().contains(query),
                      )
                      .toList();
                  return Column(
                    children: [
                      if (list.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            'No places match.',
                            style: Hue.body(13, color: Hue.muted),
                          ),
                        ),
                      for (final p in list)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: KindMark(
                            _itemKinds.contains(p.kind) ? p.kind : 'Sight',
                            size: 36,
                          ),
                          title: Text(
                            p.name,
                            style: Hue.body(14, weight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            p.sub,
                            style: Hue.body(12, color: Hue.muted),
                          ),
                          trailing: const Icon(
                            Icons.add_circle_outline_rounded,
                            color: Hue.green,
                          ),
                          onTap: () async {
                            Navigator.of(sheetContext).pop();
                            await _run(
                              () => _plan.addItem({
                                'day': d.n,
                                'kind': _itemKinds.contains(p.kind)
                                    ? p.kind
                                    : 'Sight',
                                'title': p.name,
                                'sub': p.sub,
                                'source': 'search',
                              }),
                              'Added ${p.name}',
                            );
                          },
                        ),
                    ],
                  );
                },
              ),
            ],
            if (tab == 'Saved reels')
              HueCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'No saved reels for ${d.place}',
                      style: Hue.body(14, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Save a short video in Hues and its places show up here.',
                      style: Hue.body(13, color: Hue.muted),
                    ),
                    const SizedBox(height: 10),
                    HueButton(
                      'Open Hues',
                      secondary: true,
                      expand: false,
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        context.push('/hues');
                      },
                    ),
                  ],
                ),
              ),
            if (tab == 'Stays') offerList('Stays'),
            if (tab == 'Activities') offerList('Activities'),
            if (tab == 'Food') offerList('Food'),
            if (tab == 'Commute') offerList('Commute'),
            if (tab == 'Note') ...[
              TextField(
                controller: note,
                maxLines: 3,
                maxLength: 160,
                style: Hue.body(14),
                decoration: InputDecoration(
                  hintText: 'Carry cash for the night market',
                  filled: true,
                  fillColor: Hue.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: Hue.line),
                  ),
                ),
              ),
              HueButton(
                'Add note',
                onPressed: () async {
                  final text = note.text.trim();
                  if (text.isEmpty) return;
                  Navigator.of(sheetContext).pop();
                  await _run(
                    () => _plan.addItem({
                      'day': d.n,
                      'kind': 'Note',
                      'title': text,
                      'source': 'note',
                    }),
                    'Note added',
                  );
                },
              ),
            ],
          ],
        );
      },
    );
    note.dispose();
  }

  Future<void> _bookSheet(PlanItem item) async {
    final quotes = item.done ? <Quote>[] : await _safeQuotes(item);
    if (!mounted) return;
    var pick = 0;
    final code = TextEditingController(text: item.confirmation);
    await showHueSheet<void>(
      context,
      title: item.done
          ? (item.booking == 'attached' ? 'Your booking' : 'Booked')
          : 'Book ${item.title}',
      sub: item.sub,
      builder: (sheetContext, setSheet) {
        if (item.done) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HueCard(
                color: Hue.mint,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.partner.isEmpty
                          ? 'Booked by you'
                          : 'Booked with ${item.partner}',
                      style: Hue.body(
                        15,
                        weight: FontWeight.w700,
                        color: Hue.green,
                      ),
                    ),
                    if (item.confirmation.isNotEmpty)
                      Text(
                        'Code ${item.confirmation}',
                        style: Hue.body(13, color: Hue.green),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              HueButton(
                'Mark as not booked',
                secondary: true,
                onPressed: () async {
                  Navigator.of(sheetContext).pop();
                  await _run(
                    () => _plan.setBooking(item.id, 'to_book'),
                    'Moved back to book',
                  );
                },
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < quotes.length; i++) ...[
              HueCard(
                border: pick == i ? Hue.ink : null,
                onTap: () => setSheet(() => pick = i),
                child: Row(
                  children: [
                    Icon(
                      pick == i
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      color: pick == i ? Hue.ink : Hue.faint,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            quotes[i].partner,
                            style: Hue.body(14, weight: FontWeight.w700),
                          ),
                          Text(
                            quotes[i].note,
                            style: Hue.body(12, color: Hue.muted),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      formatInr(quotes[i].price),
                      style: Hue.body(14, weight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (quotes.isNotEmpty)
              Text(
                'Sample partner prices for planning.',
                style: Hue.body(11, color: Hue.muted),
              ),
            const SizedBox(height: 12),
            if (quotes.isNotEmpty)
              HueButton(
                'Continue to ${quotes[pick].partner}',
                onPressed: () async {
                  Navigator.of(sheetContext).pop();
                  await _run(
                    () => _plan.setBooking(
                      item.id,
                      'booked',
                      partner: quotes[pick].partner,
                    ),
                    'Marked booked with ${quotes[pick].partner}',
                  );
                },
              ),
            const SizedBox(height: 16),
            Text('ALREADY BOOKED?', style: Hue.label()),
            const SizedBox(height: 8),
            TextField(
              controller: code,
              style: Hue.body(14),
              decoration: InputDecoration(
                hintText: 'Booking code (optional)',
                filled: true,
                fillColor: Hue.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: Hue.line),
                ),
              ),
            ),
            const SizedBox(height: 10),
            HueButton(
              'I already booked it',
              secondary: true,
              onPressed: () async {
                Navigator.of(sheetContext).pop();
                await _run(
                  () => _plan.setBooking(
                    item.id,
                    'attached',
                    confirmation: code.text.trim(),
                  ),
                  'Booking attached',
                );
              },
            ),
          ],
        );
      },
    );
    code.dispose();
  }

  Future<List<Quote>> _safeQuotes(PlanItem item) async {
    try {
      return await ref
          .read(plannerRepositoryProvider)
          .quotes(widget.id, item.id);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
      return const [];
    }
  }

  // ── Bookings tab ──

  List<Widget> _bookingsTab(PlanView plan) {
    final items = plan.bookable;
    final open = items.where((i) => !i.done).toList();
    final done = items.where((i) => i.done).toList();
    final b = plan.summary.bookings;
    Widget group(String label, List<PlanItem> list) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: Hue.label()),
        const SizedBox(height: 8),
        HueCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Column(
            children: [
              for (var i = 0; i < list.length; i++)
                PlanItemRow(
                  item: list[i],
                  mark: '${list[i].day}',
                  divider: i > 0,
                  onBook: () => _bookSheet(list[i]),
                ),
            ],
          ),
        ),
      ],
    );
    return [
      HueCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${b.done} of ${b.total} booked',
                    style: Hue.display(20),
                  ),
                ),
                Text(
                  formatInr(b.spent),
                  style: Hue.body(14, weight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 8),
            HueProgress(b.pct / 100),
            const SizedBox(height: 6),
            Text(
              'Numbers on the left are day numbers.',
              style: Hue.body(11, color: Hue.muted),
            ),
          ],
        ),
      ),
      if (open.isNotEmpty) group('TO BOOK', open),
      if (done.isNotEmpty) group('BOOKED', done),
      if (items.isEmpty)
        Text(
          'Nothing to book in this plan.',
          style: Hue.body(13, color: Hue.muted),
        ),
    ];
  }

  // ── Before you go ──

  List<Widget> _checksTab(PlanView plan) => [
    HueCard(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Column(
        children: [
          for (var i = 0; i < plan.checks.length; i++)
            CheckboxListTile(
              shape: i == 0
                  ? null
                  : const Border(top: BorderSide(color: Hue.hair)),
              value: plan.checks[i].done,
              activeColor: Hue.green,
              onChanged: (v) =>
                  _run(() => _plan.setCheck(plan.checks[i].id, v ?? false)),
              title: Text(
                plan.checks[i].title,
                style: Hue.body(14, weight: FontWeight.w700),
              ),
              subtitle: Text(
                plan.checks[i].sub,
                style: Hue.body(
                  12,
                  color: plan.checks[i].urgent && !plan.checks[i].done
                      ? Hue.orange
                      : Hue.muted,
                ),
              ),
            ),
        ],
      ),
    ),
    HueButton(
      'Visa checklist for ${plan.summary.destination}',
      secondary: true,
      onPressed: () => showVisaSheet(context, plan.summary.destination),
    ),
  ];
}

class _OfferRow extends StatelessWidget {
  const _OfferRow({required this.offer, required this.onAdd});
  final Offer offer;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: HueCard(
      padding: const EdgeInsets.all(12),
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
              Text(
                offer.price > 0 ? formatInr(offer.price) : 'Free',
                style: Hue.body(13, weight: FontWeight.w700),
              ),
              TextButton(
                onPressed: onAdd,
                child: Text(
                  'Add',
                  style: Hue.body(
                    13,
                    weight: FontWeight.w700,
                    color: Hue.green,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _Picks extends ConsumerWidget {
  const _Picks({required this.planId, required this.day, required this.onAdd});
  final String planId;
  final PlanDay day;
  final ValueChanged<Offer> onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offers = ref.watch(dayOffersProvider((planId: planId, day: day.n)));
    return offers.maybeWhen(
      orElse: () => const SizedBox.shrink(),
      data: (o) {
        final taken = day.items.map((i) => i.title).toSet();
        final picks = o.picks.where((p) => !taken.contains(p.title)).toList();
        if (picks.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HueSectionHeader(o.picksTitle, note: 'Partner picks'),
            for (final p in picks) _OfferRow(offer: p, onAdd: () => onAdd(p)),
          ],
        );
      },
    );
  }
}

/// A drawn map: pins for the day's items, or one pin per stop for the trip.
class _MapCard extends StatelessWidget {
  const _MapCard({
    required this.plan,
    required this.day,
    required this.whole,
    required this.onToggle,
  });
  final PlanView plan;
  final PlanDay day;
  final bool whole;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final labels = whole
        ? [for (final s in plan.stops) s.place]
        : [for (final i in day.items.where((i) => i.kind != 'Note')) i.title];
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: 190,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _MapPainter(
                  count: labels.length,
                  seed: whole ? 7 : day.n,
                  route: whole,
                ),
              ),
            ),
            Positioned(
              left: 10,
              top: 10,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Hue.white,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: Hue.cardShadow,
                ),
                child: Row(
                  children: [
                    for (final opt in const ['This day', 'Whole trip'])
                      GestureDetector(
                        onTap: () => onToggle(opt == 'Whole trip'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: (opt == 'Whole trip') == whole
                                ? Hue.ink
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            opt,
                            style: Hue.body(
                              12,
                              weight: FontWeight.w700,
                              color: (opt == 'Whole trip') == whole
                                  ? Colors.white
                                  : Hue.ink,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Text(
                labels.isEmpty
                    ? 'Nothing on the map yet'
                    : labels.take(3).join(' · ') +
                          (labels.length > 3 ? ' · +${labels.length - 3}' : ''),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(12, weight: FontWeight.w600, color: Hue.ink2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter({required this.count, required this.seed, required this.route});
  final int count;
  final int seed;
  final bool route;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFE9F0E6),
    );
    final rnd = math.Random(seed);
    final water = Paint()..color = const Color(0xFFCFE3E6);
    canvas.drawOval(
      Rect.fromLTWH(
        size.width * 0.62,
        -40,
        size.width * 0.6,
        size.height * 0.9,
      ),
      water,
    );
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < 4; i++) {
      final p = Path()
        ..moveTo(0, size.height * (0.2 + i * 0.22))
        ..quadraticBezierTo(
          size.width * 0.5,
          size.height * rnd.nextDouble(),
          size.width,
          size.height * (0.1 + i * 0.25),
        );
      canvas.drawPath(p, road);
    }
    if (count == 0) return;
    final pts = [
      for (var i = 0; i < count; i++)
        Offset(
          size.width * (0.14 + 0.72 * (count == 1 ? 0.5 : i / (count - 1))),
          size.height * (0.32 + 0.36 * rnd.nextDouble()),
        ),
    ];
    final line = Paint()
      ..color = Hue.ink
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (var i = 1; i < pts.length; i++) {
      _dash(canvas, pts[i - 1], pts[i], line, route ? 6 : 4);
    }
    for (var i = 0; i < pts.length; i++) {
      canvas.drawCircle(
        pts[i],
        13,
        Paint()..color = route ? Hue.green : Hue.ink,
      );
      canvas.drawCircle(
        pts[i],
        13,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: '${i + 1}',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, pts[i] - Offset(tp.width / 2, tp.height / 2));
    }
  }

  void _dash(Canvas canvas, Offset a, Offset b, Paint paint, double step) {
    final total = (b - a).distance;
    final dir = (b - a) / total;
    for (double t = 0; t < total; t += step * 2) {
      canvas.drawLine(a + dir * t, a + dir * math.min(t + step, total), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _MapPainter old) =>
      old.count != count || old.seed != seed || old.route != route;
}
