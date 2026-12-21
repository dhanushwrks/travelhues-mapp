import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_widgets.dart';

/// The answers to the five questions. Kept alive so they survive sign-in
/// and the hop to a creator trip.
final newTripProvider = NotifierProvider<NewTripController, Answers>(
  NewTripController.new,
);

class NewTripController extends Notifier<Answers> {
  @override
  Answers build() => const Answers();

  void set(Answers next) => state = next;
}

const _months = [
  'Jan 2027',
  'Feb 2027',
  'Mar 2027',
  'Apr 2027',
  'May 2027',
  'Jun 2027',
];
const _lengths = [
  '3 to 4 days',
  '5 to 7 days',
  '8 to 10 days',
  '11 days or more',
];
const _whos = ['Solo', 'Couple', 'Friends', 'Family'];
const _questions = ['Place', 'Dates', 'People', 'Style', 'How'];
const _presetNames = {
  'Vietnam',
  'Japan',
  'Bali',
  'Thailand',
  'Andaman',
  'Kerala',
  'Korea',
};

/// Creates a plan, asking the guest to sign in first. Returns the plan id.
Future<String?> createPlan(
  BuildContext context,
  WidgetRef ref, {
  required String mode,
  String? templateId,
  List<int>? nights,
  String? flights,
  List<int> attachedStays = const [],
}) async {
  if (ref.read(sessionProvider).value == null) {
    final here = GoRouterState.of(context).uri.toString();
    context.push('/login/user?next=${Uri.encodeComponent(here)}');
    return null;
  }
  try {
    final plan = await ref
        .read(plannerRepositoryProvider)
        .create(
          answers: ref.read(newTripProvider),
          mode: mode,
          templateId: templateId,
          nights: nights,
          flights: flights,
          attachedStays: attachedStays,
        );
    ref.invalidate(myPlansProvider);
    return plan.summary.id;
  } catch (e) {
    if (context.mounted) hueToast(context, hueError(e));
    return null;
  }
}

class NewTripScreen extends ConsumerStatefulWidget {
  const NewTripScreen({super.key, this.destination = ''});
  final String destination;

  @override
  ConsumerState<NewTripScreen> createState() => _NewTripScreenState();
}

class _NewTripScreenState extends ConsumerState<NewTripScreen> {
  int step = 0;
  final _place = TextEditingController();

  @override
  void initState() {
    super.initState();
    final start = widget.destination.isNotEmpty
        ? widget.destination
        : ref.read(newTripProvider).destination;
    if (start.isNotEmpty && !_presetNames.contains(start)) _place.text = start;
    if (widget.destination.isNotEmpty) {
      Future.microtask(
        () => ref
            .read(newTripProvider.notifier)
            .set(
              ref
                  .read(newTripProvider)
                  .copyWith(destination: widget.destination),
            ),
      );
    }
  }

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  void _update(Answers a) => ref.read(newTripProvider.notifier).set(a);

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(newTripProvider);
    final presets = ref.watch(destinationsProvider);
    final canNext = step != 0 || a.destination.trim().isNotEmpty;
    final titles = [
      'Where do you want to go?',
      'When, and for how long?',
      'Who is going?',
      'What kind of trip?',
      'How do you want to plan it?',
    ];
    return HuePage(
      back: true,
      onBack: () => step == 0
          ? (context.canPop() ? context.pop() : context.go('/'))
          : setState(() => step--),
      title: titles[step],
      sub: step == 4
          ? '${a.destination} · ${a.month} · ${a.lengthLabel} · ${a.people}'
          : 'Question ${step + 1} of 5',
      footer: step == 4
          ? null
          : HueButton(
              step == 3 ? 'See ways to plan' : 'Next',
              onPressed: canNext ? () => setState(() => step++) : null,
            ),
      children: [
        HueStepper(steps: _questions, current: step),
        if (step == 0) ...[
          TextField(
            controller: _place,
            onChanged: (v) => _update(a.copyWith(destination: v.trim())),
            style: Hue.body(15),
            decoration: InputDecoration(
              hintText: 'Type a country or a city',
              hintStyle: Hue.body(15, color: Hue.faint),
              filled: true,
              fillColor: Hue.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: Hue.line),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: Hue.line),
              ),
            ),
          ),
          Text('OR PICK ONE', style: Hue.label()),
          presets.when(
            loading: () => const HueLoading(height: 200),
            error: (e, _) => HueError(
              error: e,
              onRetry: () => ref.invalidate(destinationsProvider),
            ),
            data: (list) => GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.15,
              children: [
                for (final d in list)
                  _DestTile(
                    preset: d,
                    selected: a.destination == d.name,
                    onTap: () {
                      _place.clear();
                      _update(a.copyWith(destination: d.name));
                    },
                  ),
              ],
            ),
          ),
        ],
        if (step == 1) ...[
          Text('MONTH', style: Hue.label()),
          HueChipWrap(
            options: _months,
            isSelected: (m) => a.month == m,
            onTap: (m) => _update(a.copyWith(month: m)),
          ),
          Text('LENGTH', style: Hue.label()),
          HueChipWrap(
            options: _lengths,
            isSelected: (m) => a.lengthLabel == m,
            onTap: (m) => _update(a.copyWith(lengthLabel: m)),
          ),
        ],
        if (step == 2) ...[
          HueChipWrap(
            options: _whos,
            isSelected: (m) => a.who == m,
            onTap: (m) => _update(
              a.copyWith(
                who: m,
                travellers: m == 'Solo'
                    ? 1
                    : (m == 'Couple'
                          ? 2
                          : (a.travellers < 3 ? 4 : a.travellers)),
              ),
            ),
          ),
          HueCard(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Travellers',
                    style: Hue.body(15, weight: FontWeight.w700),
                  ),
                ),
                HueCounter(
                  text: '${a.travellers}',
                  lessLabel: 'Fewer travellers',
                  moreLabel: 'More travellers',
                  onLess: a.travellers > 1
                      ? () => _update(a.copyWith(travellers: a.travellers - 1))
                      : null,
                  onMore: a.travellers < 12
                      ? () => _update(a.copyWith(travellers: a.travellers + 1))
                      : null,
                ),
              ],
            ),
          ),
        ],
        if (step == 3) ...[
          Text('BUDGET', style: Hue.label()),
          HueSegment(
            options: const ['Budget', 'Comfort', 'Splurge'],
            value: a.budget,
            onChanged: (v) => _update(a.copyWith(budget: v)),
          ),
          Text('PACE', style: Hue.label()),
          HueSegment(
            options: const ['Relaxed', 'Balanced', 'Packed'],
            value: a.pace,
            onChanged: (v) => _update(a.copyWith(pace: v)),
          ),
          Text('YOU ARE INTO', style: Hue.label()),
          HueChipWrap(
            options: const [
              'Food',
              'Beaches',
              'Culture',
              'Nature',
              'Nightlife',
              'Shopping',
            ],
            isSelected: a.interests.contains,
            onTap: (m) {
              final next = {...a.interests};
              next.contains(m) ? next.remove(m) : next.add(m);
              _update(a.copyWith(interests: next));
            },
          ),
        ],
        if (step == 4) ...[
          _WayCard(
            mark: 'TRIPS',
            title: 'Use a trip for ${a.destination}',
            sub: 'Start from a creator or TravelHues trip and make it yours.',
            bg: Hue.blush,
            fg: Hue.rust,
            onTap: () => context.push('/trips/new/browse'),
          ),
          _WayCard(
            mark: 'AI',
            title: 'Plan with AI',
            sub: 'A day-by-day draft from your answers. Change anything after.',
            bg: Hue.mint,
            fg: Hue.green,
            onTap: () => context.push('/trips/new/ai'),
          ),
          _WayCard(
            mark: 'SELF',
            title: 'Plan it myself',
            sub: 'Flights, then stays, then days. Add bookings you already have.',
            bg: Hue.white,
            fg: Hue.ink,
            onTap: () => context.push('/trips/new/self'),
          ),
        ],
      ],
    );
  }
}

class _DestTile extends StatelessWidget {
  const _DestTile({
    required this.preset,
    required this.selected,
    required this.onTap,
  });
  final DestinationPreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    label: preset.name,
    child: GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? Hue.ink : Colors.transparent,
            width: 3,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(17),
          child: Stack(
            fit: StackFit.expand,
            children: [
              StockArt(preset.cover),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.center,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xAA191613)],
                  ),
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 8,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      preset.name,
                      style: Hue.display(17, color: Colors.white),
                    ),
                    Text(
                      preset.sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(11, color: Colors.white),
                    ),
                  ],
                ),
              ),
              if (selected)
                const Positioned(
                  right: 8,
                  top: 8,
                  child: Icon(Icons.check_circle_rounded, color: Colors.white),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _WayCard extends StatelessWidget {
  const _WayCard({
    required this.mark,
    required this.title,
    required this.sub,
    required this.bg,
    required this.fg,
    required this.onTap,
  });
  final String mark;
  final String title;
  final String sub;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => HueCard(
    onTap: onTap,
    child: Row(
      children: [
        Container(
          width: 52,
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg == Hue.white ? Hue.hair : bg,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            mark,
            style: Hue.body(11, weight: FontWeight.w800, color: fg),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Hue.body(16, weight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(sub, style: Hue.body(13, color: Hue.muted, height: 1.4)),
            ],
          ),
        ),
        const Icon(Icons.chevron_right_rounded, color: Hue.muted),
      ],
    ),
  );
}

// ───────────────────────────── Browse trips ─────────────────────────────

class BrowseTripsScreen extends ConsumerStatefulWidget {
  const BrowseTripsScreen({super.key});

  @override
  ConsumerState<BrowseTripsScreen> createState() => _BrowseTripsScreenState();
}

class _BrowseTripsScreenState extends ConsumerState<BrowseTripsScreen> {
  String source = 'All';

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(newTripProvider);
    final trips = ref.watch(
      catalogProvider((
        country: a.destination,
        source: source,
        mood: '',
        q: '',
      )),
    );
    return HuePage(
      back: true,
      title: 'Trips for ${a.destination}',
      sub: 'Pick one. Your dates and people carry over.',
      children: [
        HueSegment(
          options: const ['All', 'TravelHues', 'Creators'],
          value: source,
          onChanged: (v) => setState(() => source = v),
        ),
        trips.when(
          loading: () => const HueLoading(height: 230),
          error: (e, _) => HueError(
            error: e,
            onRetry: () => ref.invalidate(catalogProvider),
          ),
          data: (list) => list.isEmpty
              ? HueCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'No trips for ${a.destination} yet',
                        style: Hue.body(15, weight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Plan it with AI instead, or build it yourself.',
                        style: Hue.body(13, color: Hue.muted),
                      ),
                      const SizedBox(height: 12),
                      HueButton(
                        'Plan with AI',
                        onPressed: () =>
                            context.pushReplacement('/trips/new/ai'),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    for (final t in list) ...[
                      TripListCard(
                        trip: t,
                        onTap: () => context.push('/t/${t.id}?use=1'),
                      ),
                      const SizedBox(height: 14),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

// ───────────────────────────── AI draft ─────────────────────────────

class AiDraftScreen extends ConsumerStatefulWidget {
  const AiDraftScreen({super.key});

  @override
  ConsumerState<AiDraftScreen> createState() => _AiDraftScreenState();
}

class _AiDraftScreenState extends ConsumerState<AiDraftScreen> {
  Draft? draft;
  Object? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load([List<int>? nights]) async {
    setState(() => error = null);
    try {
      final d = await ref
          .read(plannerRepositoryProvider)
          .draft(ref.read(newTripProvider), nights: nights);
      if (mounted) setState(() => draft = d);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = draft;
    return HuePage(
      back: true,
      title: d?.headline ?? 'Drafting your trip',
      sub: d == null ? null : 'Draft from your answers',
      footer: d == null
          ? null
          : HueButton(
              'Use this plan',
              busy: busy,
              onPressed: () async {
                setState(() => busy = true);
                final id = await createPlan(
                  context,
                  ref,
                  mode: 'ai',
                  nights: d.nights,
                );
                if (!mounted) return;
                setState(() => busy = false);
                if (id != null && context.mounted) {
                  context.go('/trips/plan/$id');
                }
              },
            ),
      children: [
        if (error != null) HueError(error: error!, onRetry: _load),
        if (d == null && error == null) const HueLoading(height: 300),
        if (d != null) ...[
          HueCard(
            color: Hue.mint,
            child: Text(
              d.summary,
              style: Hue.body(14, color: Hue.green, height: 1.5),
            ),
          ),
          Text('NIGHTS IN EACH PLACE', style: Hue.label()),
          HueCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                for (var i = 0; i < d.stops.length; i++)
                  Container(
                    decoration: BoxDecoration(
                      border: i == 0
                          ? null
                          : const Border(top: BorderSide(color: Hue.hair)),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                d.stops[i].place,
                                style: Hue.body(15, weight: FontWeight.w700),
                              ),
                              Text(
                                d.stops[i].stay,
                                style: Hue.body(12, color: Hue.muted),
                              ),
                            ],
                          ),
                        ),
                        HueCounter(
                          text:
                              '${d.nights[i]} ${d.nights[i] == 1 ? 'night' : 'nights'}',
                          lessLabel: 'Fewer nights in ${d.stops[i].place}',
                          moreLabel: 'More nights in ${d.stops[i].place}',
                          onLess: d.nights[i] > 1
                              ? () => _load([
                                  for (var k = 0; k < d.nights.length; k++)
                                    k == i ? d.nights[k] - 1 : d.nights[k],
                                ])
                              : null,
                          onMore: d.nights[i] < 10
                              ? () => _load([
                                  for (var k = 0; k < d.nights.length; k++)
                                    k == i ? d.nights[k] + 1 : d.nights[k],
                                ])
                              : null,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Text('DAY BY DAY', style: Hue.label()),
          for (final day in d.days) _DraftDayRow(day: day),
        ],
      ],
    );
  }
}

class _DraftDayRow extends StatelessWidget {
  const _DraftDayRow({required this.day});
  final DraftDay day;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.all(14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 48,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: Hue.hair,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Text(
                day.dow.toUpperCase(),
                style: Hue.body(10, weight: FontWeight.w700, color: Hue.muted),
              ),
              Text(day.num, style: Hue.display(19)),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Day ${day.n} · ${day.place}',
                style: Hue.body(14, weight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(day.what, style: Hue.body(13, color: Hue.ink2, height: 1.4)),
              const SizedBox(height: 4),
              Text(day.stay, style: Hue.body(12, color: Hue.muted)),
            ],
          ),
        ),
      ],
    ),
  );
}

// ───────────────────────────── Plan it myself ─────────────────────────────

class SelfPlanScreen extends ConsumerStatefulWidget {
  const SelfPlanScreen({super.key});

  @override
  ConsumerState<SelfPlanScreen> createState() => _SelfPlanScreenState();
}

class _SelfPlanScreenState extends ConsumerState<SelfPlanScreen> {
  int step = 0;
  String flights = '';
  String attachHow = 'Email';
  String fare = '';
  final Set<int> attached = {};
  Draft? draft;
  Object? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load([List<int>? nights]) async {
    try {
      final d = await ref
          .read(plannerRepositoryProvider)
          .draft(ref.read(newTripProvider), nights: nights);
      if (mounted) setState(() => draft = d);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  String get _flightState => switch (flights) {
    'yes' => 'attached',
    'no' => 'to_book',
    _ => 'skip',
  };

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(newTripProvider);
    final d = draft;
    final airports = d?.airports ?? const ['', ''];
    final canNext = step != 0 || flights.isNotEmpty;
    return HuePage(
      back: true,
      onBack: () => step == 0 ? context.pop() : setState(() => step--),
      title: const ['Your flights', 'Where you stay', 'Your days'][step],
      sub: '${a.destination} · ${a.month} · ${a.people}',
      footer: HueButton(
        step == 2 ? 'Create my plan' : 'Next',
        busy: busy,
        onPressed: !canNext || d == null
            ? null
            : step < 2
            ? () => setState(() => step++)
            : () async {
                setState(() => busy = true);
                final id = await createPlan(
                  context,
                  ref,
                  mode: 'self',
                  nights: d.nights,
                  flights: _flightState,
                  attachedStays: attached.toList(),
                );
                if (!mounted) return;
                setState(() => busy = false);
                if (id != null && context.mounted) {
                  context.go('/trips/plan/$id');
                }
              },
      ),
      children: [
        HueStepper(steps: const ['Flights', 'Stays', 'Days'], current: step),
        if (error != null) HueError(error: error!, onRetry: _load),
        if (step == 0) ...[
          Text(
            'Have you booked flights to ${a.destination}?',
            style: Hue.body(15, weight: FontWeight.w700),
          ),
          HueSegment(
            options: const ['Yes, booked', 'Not yet', 'Skip'],
            value: switch (flights) {
              'yes' => 'Yes, booked',
              'no' => 'Not yet',
              'skip' => 'Skip',
              _ => '',
            },
            onChanged: (v) => setState(
              () => flights = v == 'Yes, booked'
                  ? 'yes'
                  : (v == 'Not yet' ? 'no' : 'skip'),
            ),
          ),
          if (flights == 'yes') ...[
            Text('ADD YOUR BOOKING', style: Hue.label()),
            HueChipWrap(
              options: const ['Email', 'Upload', 'Booking code'],
              isSelected: (v) => v == attachHow,
              onTap: (v) => setState(() => attachHow = v),
            ),
            HueCard(
              color: Hue.mint,
              child: Text(
                'Your flights are marked as attached. Forward the airline email or add the PDF later from Bookings.',
                style: Hue.body(13, color: Hue.green, height: 1.4),
              ),
            ),
          ],
          if (flights == 'no') ...[
            Text(
              'PARTNER FARES · ${airports.first} RETURN',
              style: Hue.label(),
            ),
            for (final f in const [
              ('Flight partner A', 'Cheapest, 1 stop', 18400),
              ('Flight partner B', 'Fastest, non-stop', 23900),
              ('Flight partner C', 'Free date change', 21200),
            ])
              HueCard(
                border: fare == f.$1 ? Hue.ink : null,
                onTap: () => setState(() => fare = f.$1),
                child: Row(
                  children: [
                    const KindMark('Flight'),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            f.$1,
                            style: Hue.body(14, weight: FontWeight.w700),
                          ),
                          Text(f.$2, style: Hue.body(12, color: Hue.muted)),
                        ],
                      ),
                    ),
                    Text(
                      '${formatInr(f.$3 * a.travellers)}*',
                      style: Hue.body(14, weight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            Text(
              '*Sample fares for ${a.people}. You book on the partner\'s site from your plan.',
              style: Hue.body(12, color: Hue.muted),
            ),
          ],
        ],
        if (step == 1 && d != null)
          for (var i = 0; i < d.stops.length; i++)
            HueCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(d.stops[i].place, style: Hue.display(19)),
                      ),
                      HueCounter(
                        text:
                            '${d.nights[i]} ${d.nights[i] == 1 ? 'night' : 'nights'}',
                        lessLabel: 'Fewer nights in ${d.stops[i].place}',
                        moreLabel: 'More nights in ${d.stops[i].place}',
                        onLess: d.nights[i] > 1
                            ? () => _load([
                                for (var k = 0; k < d.nights.length; k++)
                                  k == i ? d.nights[k] - 1 : d.nights[k],
                              ])
                            : null,
                        onMore: d.nights[i] < 10
                            ? () => _load([
                                for (var k = 0; k < d.nights.length; k++)
                                  k == i ? d.nights[k] + 1 : d.nights[k],
                              ])
                            : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    attached.contains(i)
                        ? 'Your own booking'
                        : '${d.stops[i].stay} · from ${formatInr(d.stops[i].nightly)} a night',
                    style: Hue.body(13, color: Hue.ink2),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      HueChip(
                        'I booked it',
                        selected: attached.contains(i),
                        onTap: () => setState(
                          () => attached.contains(i)
                              ? attached.remove(i)
                              : attached.add(i),
                        ),
                      ),
                      const SizedBox(width: 8),
                      HueChip(
                        'Partner deals',
                        selected: !attached.contains(i),
                        onTap: () => setState(() => attached.remove(i)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        if (step == 2 && d != null) ...[
          HueCard(
            color: Hue.blush,
            child: Text(
              'You can add places, food and transfers to each day once the plan is made.',
              style: Hue.body(13, color: Hue.rust),
            ),
          ),
          for (final day in d.days) _DraftDayRow(day: day),
        ],
      ],
    );
  }
}
