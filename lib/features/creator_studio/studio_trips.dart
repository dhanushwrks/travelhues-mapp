import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_pickers.dart';
import '../planner/past_trip.dart' show pickTripToSell;
import 'studio_api.dart';
import 'studio_videos.dart' show TripVideos;
import 'trip_notes.dart';

void _copy(BuildContext context, String link) {
  Clipboard.setData(ClipboardData(text: 'https://$link'));
  hueToast(context, 'Link copied');
}

String _status(String s) => switch (s) {
  'live' => 'Live',
  'draft' => 'Draft',
  'open' => 'Open',
  'full' => 'Full',
  'closed' => 'Closed',
  'cancelled' => 'Cancelled',
  _ => s,
};

// ───────────────────────────── Trips tab ─────────────────────────────

class StudioTripsScreen extends ConsumerStatefulWidget {
  const StudioTripsScreen({super.key});

  @override
  ConsumerState<StudioTripsScreen> createState() => _StudioTripsScreenState();
}

class _StudioTripsScreenState extends ConsumerState<StudioTripsScreen> {
  String tab = 'Itineraries';

  @override
  Widget build(BuildContext context) {
    final trips = ref.watch(studioTripsProvider);
    final groups = ref.watch(studioGroupsProvider);
    return HuePage(
      title: 'Your trips',
      sub: 'Itineraries you sell and group trips you host',
      tab: tab,
      onRefresh: () async {
        ref.invalidate(studioTripsProvider);
        ref.invalidate(studioGroupsProvider);
      },
      footer: HueButton(
        tab == 'Itineraries' ? 'Build a trip' : 'Host a group trip',
        icon: Icons.add_rounded,
        onPressed: () => context.push(
          tab == 'Itineraries' ? '/creator/build' : '/creator/group',
        ),
      ),
      children: [
        HueSegment(
          options: const ['Itineraries', 'Group trips'],
          value: tab,
          onChanged: (v) => setState(() => tab = v),
        ),
        if (tab == 'Itineraries')
          HueCard(
            color: Hue.sand,
            onTap: () => pickTripToSell(context, ref),
            child: Row(
              children: [
                Icon(Icons.history_rounded, color: Hue.link),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Start from a trip you took',
                        style: Hue.body(15, weight: FontWeight.w700),
                      ),
                      Text(
                        'Its days, stays and notes are filled in already',
                        style: Hue.body(13, color: Hue.ink2, height: 1.4),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: Hue.ink),
              ],
            ),
          ),
        if (tab == 'Itineraries')
          trips.when(
            loading: () => const HueLoading(height: 200),
            error: (e, _) => HueError(
              error: e,
              onRetry: () => ref.invalidate(studioTripsProvider),
            ),
            data: (list) => list.isEmpty
                ? HueCard(
                    child: Text(
                      'No trips yet. Build one from a place you know well.',
                      style: Hue.body(13, color: Hue.muted),
                    ),
                  )
                : Column(
                    children: [
                      for (final t in list) ...[
                        HueCard(
                          padding: const EdgeInsets.all(12),
                          onTap: () =>
                              context.push('/creator/trips/${t.s('id')}'),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: SizedBox(
                                  width: 76,
                                  height: 76,
                                  child: StockArt(t.s('cover')),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    HueBadge(
                                      _status(t.s('status')),
                                      bg: t.s('status') == 'live'
                                          ? Hue.mint
                                          : Hue.hair,
                                      fg: Hue.green,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      t.s('title'),
                                      style: Hue.body(
                                        15,
                                        weight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      '${_n(t.l('days').length, 'day')} · ${t.d('price') > 0 ? formatInr(t.d('price')) : 'Free'} · ${t.i('unlocks')} unlocks',
                                      style: Hue.body(12, color: Hue.muted),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ),
          ),
        if (tab == 'Group trips')
          groups.when(
            loading: () => const HueLoading(height: 200),
            error: (e, _) => HueError(
              error: e,
              onRetry: () => ref.invalidate(studioGroupsProvider),
            ),
            data: (list) => list.isEmpty
                ? HueCard(
                    child: Text(
                      'Host one of your live trips with a fixed date and seats.',
                      style: Hue.body(13, color: Hue.muted),
                    ),
                  )
                : Column(
                    children: [
                      for (final g in list) ...[
                        HueCard(
                          onTap: () =>
                              context.push('/creator/groups/${g.s('id')}'),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      g.s('title'),
                                      style: Hue.body(
                                        15,
                                        weight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  HueBadge(
                                    _status(g.s('status')),
                                    bg: Hue.mint,
                                    fg: Hue.green,
                                  ),
                                ],
                              ),
                              Text(
                                '${g.s('startsOn')} to ${g.s('endsOn')} · ${formatInr(g.d('price'))} a person',
                                style: Hue.body(12, color: Hue.muted),
                              ),
                              const SizedBox(height: 8),
                              HueProgress(
                                g.i('seats') == 0
                                    ? 0
                                    : g.i('filled') / g.i('seats'),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${g.i('filled')} of ${g.i('seats')} seats',
                                style: Hue.body(11, color: Hue.muted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ),
          ),
      ],
    );
  }
}

// ───────────────────────────── Trip detail ─────────────────────────────

class StudioTripScreen extends ConsumerWidget {
  const StudioTripScreen({super.key, required this.id});
  final String id;

  Future<void> _patch(
    BuildContext context,
    WidgetRef ref,
    Json body,
    String done,
  ) async {
    try {
      await ref.read(studioApiProvider).patchTrip(id, body);
      ref.invalidate(studioTripProvider(id));
      ref.invalidate(studioTripsProvider);
      if (context.mounted) hueToast(context, done);
    } catch (e) {
      if (context.mounted) hueToast(context, hueError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(studioTripProvider(id));
    return trip.when(
      loading: () => const HuePage(
        back: true,
        title: 'Trip',
        children: [HueLoading(height: 260)],
      ),
      error: (e, _) => HuePage(
        back: true,
        title: 'Trip',
        children: [
          HueError(
            error: e,
            onRetry: () => ref.invalidate(studioTripProvider(id)),
          ),
        ],
      ),
      data: (t) {
        final live = t.s('status') == 'live';
        final tally = t.m('tally');
        return HuePage(
          back: true,
          title: t.s('title'),
          sub:
              '${_status(t.s('status'))} · ${_n(t.l('days').length, 'day')} · ${t.strs('places').join(', ')}',
          footer: live
              ? HueButton(
                  'Run as group trip',
                  onPressed: () => context.push('/creator/group?trip=$id'),
                )
              : HueButton(
                  'Publish',
                  onPressed: () => context.push('/creator/trips/$id/publish'),
                ),
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(height: 150, child: StockArt(t.s('cover'))),
            ),
            _EditDays(id: id),
            if (t.b('unpublished'))
              HueCard(
                color: Hue.blush,
                onTap: () => context.push('/creator/trips/$id/publish'),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'The days in your planner are not the ones travellers see. Publish them when they are ready.',
                        style: Hue.body(13, color: Hue.rust, height: 1.4),
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: Hue.rust),
                  ],
                ),
              ),
            Row(
              children: [
                for (final x in [
                  (l: 'Views', v: '${t.i('views')}'),
                  (l: 'Unlocks', v: '${t.i('unlocks')}'),
                  (l: 'You made', v: formatInr(t.d('planSales'))),
                ]) ...[
                  Expanded(
                    child: HueCard(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        children: [
                          Text(x.v, style: Hue.display(19)),
                          Text(x.l, style: Hue.body(12, color: Hue.muted)),
                        ],
                      ),
                    ),
                  ),
                  if (x.l != 'You made') const SizedBox(width: 8),
                ],
              ],
            ),
            Text('PRICE', style: Hue.label()),
            HueChipWrap(
              options: const ['Free', '₹299', '₹499', '₹699'],
              isSelected: (v) =>
                  v ==
                  (t.d('price') == 0 ? 'Free' : '₹${t.d('price').round()}'),
              onTap: (v) => _patch(context, ref, {
                'price': v == 'Free' ? 0 : int.parse(v.substring(1)),
              }, 'Price updated'),
            ),
            HueCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('BOOKING LINKS', style: Hue.label()),
                  const SizedBox(height: 6),
                  Text(
                    tally.i('bookLinks') == 0
                        ? 'None of your own yet. Add them on a stay or an activity, under Change the days.'
                        : '${_n(tally.i('bookLinks'), 'link')} of your own, ${_n(t.i('linkClicks'), 'tap')} from travellers',
                    style: Hue.body(14, height: 1.4),
                  ),
                  Text(
                    '${tally.i('bookable')} bookable activities · ${tally.i('toBuy')} things to buy',
                    style: Hue.body(14),
                  ),
                  Text(
                    '${t.strs('reels').length} reels · ${t.i('reelsOpening')} reels on your page open this trip',
                    style: Hue.body(14),
                  ),
                ],
              ),
            ),
            HueCard(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('SHARE LINK', style: Hue.label()),
                        Text(
                          t.s('link'),
                          style: Hue.body(14, weight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy link',
                    onPressed: () => _copy(context, t.s('link')),
                    icon: const Icon(Icons.copy_rounded),
                  ),
                ],
              ),
            ),
            TripVideos(tripId: id),
            StudioNotes(trip: t),
            Text('DAYS', style: Hue.label()),
            for (final (i, d) in t.l('days').indexed)
              HueCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Day ${i + 1} · ${d.s('title').isEmpty ? d.s('place') : d.s('title')}',
                      style: Hue.body(14, weight: FontWeight.w700),
                    ),
                    Text(
                      [
                        d.l('items').isEmpty
                            ? 'Nothing planned yet'
                            : _n(d.l('items').length, 'item'),
                        d.s('stay'),
                      ].where((e) => e.isNotEmpty).join(' · '),
                      style: Hue.body(12, color: Hue.muted),
                    ),
                  ],
                ),
              ),
            if (live)
              TextButton(
                onPressed: () => _patch(context, ref, {
                  'status': 'draft',
                }, 'Moved to drafts'),
                child: Text(
                  'Unpublish',
                  style: Hue.body(
                    13,
                    weight: FontWeight.w700,
                    color: Hue.orange,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

String _n(int n, String word) => '$n $word${n == 1 ? '' : 's'}';

/// Opens the planner on the days of this trip.
class _EditDays extends ConsumerStatefulWidget {
  const _EditDays({required this.id});
  final String id;

  @override
  ConsumerState<_EditDays> createState() => _EditDaysState();
}

class _EditDaysState extends ConsumerState<_EditDays> {
  bool _busy = false;

  Future<void> _open() async {
    setState(() => _busy = true);
    try {
      final plan = await ref.read(studioApiProvider).tripPlan(widget.id);
      if (!mounted) return;
      setState(() => _busy = false);
      await context.push('/trips/plan/$plan');
      if (mounted) refreshStudioTrips(ref);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      hueToast(context, hueError(e));
    }
  }

  @override
  Widget build(BuildContext context) => HueButton(
    'Change the days',
    icon: Icons.edit_outlined,
    secondary: true,
    busy: _busy,
    onPressed: _open,
  );
}

// ───────────────────────────── Group form ─────────────────────────────

class GroupFormScreen extends ConsumerStatefulWidget {
  const GroupFormScreen({super.key, this.tripId = ''});
  final String tripId;

  @override
  ConsumerState<GroupFormScreen> createState() => _GroupFormScreenState();
}

class _GroupFormScreenState extends ConsumerState<GroupFormScreen> {
  late String tripId = widget.tripId;
  DateTimeRange? dates;
  int seats = 12;
  int price = 45000;
  int deposit = 30;
  String cancel = 'Moderate';
  final Set<String> included = {'Stays', 'Transfers', 'Breakfast'};
  final Set<String> excluded = {'Flights', 'Visa'};
  final Set<String> needs = {'Passport valid 6 months'};
  bool busy = false;

  static const _inc = [
    'Stays',
    'Transfers',
    'Breakfast',
    'Activities',
    'Guide',
    'Dinners',
  ];
  static const _exc = ['Flights', 'Visa', 'Insurance', 'Lunches', 'Tips'];
  static const _needs = [
    'Passport valid 6 months',
    'Travel insurance',
    'Basic fitness',
    'Vaccinations',
  ];

  String _d(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _create(Json trip) async {
    if (dates == null) {
      hueToast(context, 'Pick the dates');
      return;
    }
    setState(() => busy = true);
    try {
      final g = await ref.read(studioApiProvider).createGroup({
        'templateId': trip.s('id'),
        'title': trip.s('title'),
        'startsOn': _d(dates!.start),
        'endsOn': _d(dates!.end),
        'seats': seats,
        'price': price,
        'depositPct': deposit,
        'included': included.toList(),
        'excluded': excluded.toList(),
        'needs': needs.toList(),
        'cancellation': cancel,
      });
      ref.invalidate(studioGroupsProvider);
      ref.invalidate(studioSummaryProvider);
      if (mounted) context.pushReplacement('/creator/groups/${g.s('id')}');
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final trips = ref.watch(studioTripsProvider);
    final live =
        trips.asData?.value.where((t) => t.s('status') == 'live').toList() ??
        const <Json>[];
    final trip =
        live.where((t) => t.s('id') == tripId).firstOrNull ?? live.firstOrNull;
    final fee = (price * seats * 0.08).round();
    Widget toggles(String label, List<String> opts, Set<String> set) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: Hue.label()),
        const SizedBox(height: 8),
        HueChipWrap(
          options: opts,
          isSelected: set.contains,
          onTap: (v) =>
              setState(() => set.contains(v) ? set.remove(v) : set.add(v)),
        ),
      ],
    );
    return HuePage(
      back: true,
      title: 'Host a group trip',
      sub: 'Fixed dates, a set number of seats, deposits up front',
      footer: trip == null
          ? null
          : HueButton(
              'Open sign-ups',
              busy: busy,
              onPressed: () => _create(trip),
            ),
      children: [
        trips.when(
          loading: () => const HueLoading(height: 80),
          error: (e, _) => HueError(
            error: e,
            onRetry: () => ref.invalidate(studioTripsProvider),
          ),
          data: (_) => live.isEmpty
              ? HueCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Publish a trip first',
                        style: Hue.body(15, weight: FontWeight.w700),
                      ),
                      Text(
                        'A group trip runs one of your live itineraries.',
                        style: Hue.body(13, color: Hue.muted),
                      ),
                      const SizedBox(height: 10),
                      HueButton(
                        'Build a trip',
                        expand: false,
                        onPressed: () =>
                            context.pushReplacement('/creator/build'),
                      ),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('TRIP', style: Hue.label()),
                    const SizedBox(height: 8),
                    HueChipWrap(
                      options: [for (final t in live) t.s('title')],
                      isSelected: (v) => v == trip?.s('title'),
                      onTap: (v) => setState(
                        () => tripId = live
                            .firstWhere((t) => t.s('title') == v)
                            .s('id'),
                      ),
                    ),
                  ],
                ),
        ),
        if (trip != null) ...[
          HueCard(
            onTap: () async {
              final now = DateTime.now();
              final picked = await showHueDates(
                context,
                title: 'When does the group travel?',
                first: now.add(const Duration(days: 14)),
                last: now.add(const Duration(days: 540)),
                value: dates,
              );
              if (picked != null) setState(() => dates = picked);
            },
            child: Row(
              children: [
                Icon(Icons.event_rounded, color: Hue.link),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    dates == null
                        ? 'Pick the dates'
                        : '${_d(dates!.start)} to ${_d(dates!.end)}',
                    style: Hue.body(15, weight: FontWeight.w700),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: Hue.muted),
              ],
            ),
          ),
          HueCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Seats',
                        style: Hue.body(15, weight: FontWeight.w700),
                      ),
                    ),
                    HueCounter(
                      text: '$seats',
                      onLess: seats > 4 ? () => setState(() => seats--) : null,
                      onMore: seats < 24 ? () => setState(() => seats++) : null,
                    ),
                  ],
                ),
                Divider(color: Hue.hair),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Price a person',
                        style: Hue.body(15, weight: FontWeight.w700),
                      ),
                    ),
                    HueCounter(
                      text: formatInr(price),
                      lessLabel: 'Lower price',
                      moreLabel: 'Raise price',
                      onLess: price > 5000
                          ? () => setState(() => price -= 1000)
                          : null,
                      onMore: () => setState(() => price += 1000),
                    ),
                  ],
                ),
              ],
            ),
          ),
          toggles('INCLUDED', _inc, included),
          toggles('NOT INCLUDED', _exc, excluded),
          toggles('TRAVELLERS NEED', _needs, needs),
          Text('DEPOSIT', style: Hue.label()),
          HueSegment(
            options: const ['20%', '30%', '50%'],
            value: '$deposit%',
            onChanged: (v) =>
                setState(() => deposit = int.parse(v.replaceAll('%', ''))),
          ),
          Text('CANCELLATION', style: Hue.label()),
          HueSegment(
            options: const ['Flexible', 'Moderate', 'Strict'],
            value: cancel,
            onChanged: (v) => setState(() => cancel = v),
          ),
          HueCard(
            color: Hue.mint,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('IF EVERY SEAT FILLS', style: Hue.label(color: Hue.green)),
                Text(
                  formatInr(price * seats - fee),
                  style: Hue.display(24, color: Hue.green),
                ),
                Text(
                  '${formatInr(price * seats)} collected, less the 8% TravelHues fee (${formatInr(fee)}). Deposit ${formatInr(price * deposit / 100)} a person; the balance is due 30 days before the trip.',
                  style: Hue.body(12, color: Hue.green),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// ───────────────────────────── Group manage ─────────────────────────────

class GroupManageScreen extends ConsumerWidget {
  const GroupManageScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final group = ref.watch(studioGroupProvider(id));
    return group.when(
      loading: () => const HuePage(
        back: true,
        title: 'Group trip',
        children: [HueLoading(height: 260)],
      ),
      error: (e, _) => HuePage(
        back: true,
        title: 'Group trip',
        children: [
          HueError(
            error: e,
            onRetry: () => ref.invalidate(studioGroupProvider(id)),
          ),
        ],
      ),
      data: (g) {
        final filled = g.i('filled');
        final seats = g.i('seats');
        Future<void> setStatus(String s) async {
          try {
            await ref.read(studioApiProvider).patchGroup(id, {'status': s});
            ref.invalidate(studioGroupProvider(id));
            ref.invalidate(studioGroupsProvider);
          } catch (e) {
            if (context.mounted) hueToast(context, hueError(e));
          }
        }

        return HuePage(
          back: true,
          title: g.s('title'),
          sub:
              '${g.s('startsOn')} to ${g.s('endsOn')} · ${_status(g.s('status'))}',
          onRefresh: () async => ref.invalidate(studioGroupProvider(id)),
          children: [
            HueCard(
              color: Hue.brick,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${seats == 0 ? 0 : (filled * 100 / seats).round()}% FILLED',
                    style: Hue.label(color: Hue.peach),
                  ),
                  Text(
                    '$filled of $seats seats',
                    style: Hue.display(26, color: Colors.white),
                  ),
                  const SizedBox(height: 8),
                  HueProgress(
                    seats == 0 ? 0 : filled / seats,
                    track: Colors.white24,
                    fill: Hue.peach,
                  ),
                ],
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: HueCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          formatInr(g.d('collected')),
                          style: Hue.display(20),
                        ),
                        Text(
                          'Collected',
                          style: Hue.body(12, color: Hue.muted),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: HueCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${g.i('balancesDue')}', style: Hue.display(20)),
                        Text(
                          'Balances due ${g.s('balanceDueOn')}',
                          style: Hue.body(12, color: Hue.muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            HueCard(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('SIGN-UP LINK', style: Hue.label()),
                        Text(
                          g.s('link'),
                          style: Hue.body(14, weight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy link',
                    onPressed: () => _copy(context, g.s('link')),
                    icon: const Icon(Icons.copy_rounded),
                  ),
                ],
              ),
            ),
            Text('PEOPLE', style: Hue.label()),
            HueCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: g.l('people').isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Text(
                        'No sign-ups yet. Share the link.',
                        style: Hue.body(13, color: Hue.muted),
                      ),
                    )
                  : Column(
                      children: [
                        for (final (i, p) in g.l('people').indexed)
                          Container(
                            decoration: BoxDecoration(
                              border: i == 0
                                  ? null
                                  : Border(
                                      top: BorderSide(color: Hue.hair),
                                    ),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              children: [
                                HueAvatar(name: p.s('name'), size: 36),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    '${p.s('name')}${p.i('seats') > 1 ? ' · ${p.i('seats')} seats' : ''}',
                                    style: Hue.body(
                                      14,
                                      weight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                HueBadge(
                                  p.s('status') == 'paid' ? 'Paid' : 'Deposit',
                                  bg: p.s('status') == 'paid'
                                      ? Hue.mint
                                      : Hue.blush,
                                  fg: p.s('status') == 'paid'
                                      ? Hue.green
                                      : Hue.rust,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  formatInr(p.d('paid')),
                                  style: Hue.body(13, weight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
            for (final l in [
              ('INCLUDED', 'included'),
              ('NOT INCLUDED', 'excluded'),
              ('TRAVELLERS NEED', 'needs'),
            ])
              if (g.strs(l.$2).isNotEmpty)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.$1, style: Hue.label()),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final x in g.strs(l.$2))
                          HueBadge(x, bg: Hue.white),
                      ],
                    ),
                  ],
                ),
            if (g.s('status') == 'open' || g.s('status') == 'full')
              HueButton(
                'Close sign-ups',
                secondary: true,
                onPressed: () => setStatus('closed'),
              )
            else if (g.s('status') == 'closed')
              HueButton(
                'Reopen sign-ups',
                secondary: true,
                onPressed: () => setStatus('open'),
              ),
          ],
        );
      },
    );
  }
}
