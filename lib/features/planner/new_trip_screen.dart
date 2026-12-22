import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_widgets.dart';
import 'travel_booking.dart';

/// The answers to the questions. Kept alive so they survive sign-in
/// and the hop to a creator trip.
final newTripProvider = NotifierProvider<NewTripController, Answers>(
  NewTripController.new,
);

class NewTripController extends Notifier<Answers> {
  @override
  Answers build() => const Answers();

  void set(Answers next) => state = next;
}

const _whos = ['Solo', 'Couple', 'Friends', 'Family'];
const _questions = ['Place', 'Areas', 'Dates', 'People', 'Style', 'How'];

final areasProvider = FutureProvider.autoDispose.family<List<TripArea>, String>(
  (ref, destination) => ref.watch(plannerRepositoryProvider).areas(destination),
);

/// Creates a plan, asking the guest to sign in first. Tickets are uploaded once
/// their item exists. Returns the plan id.
Future<String?> createPlan(
  BuildContext context,
  WidgetRef ref, {
  required String mode,
  String? templateId,
  List<RouteStop>? route,
  List<Map<String, dynamic>> drafted = const [],
  List<TripBooking> bookings = const [],
}) async {
  if (ref.read(sessionProvider).value == null) {
    signInFirst(context);
    return null;
  }
  final repo = ref.read(plannerRepositoryProvider);
  try {
    final plan = await repo.create(
      answers: ref.read(newTripProvider),
      mode: mode,
      templateId: templateId,
      route: route,
      items: templateId != null
          ? null
          : [for (final b in bookings) b.body, ...drafted],
    );
    final id = plan.summary.id;
    var failed = 0;
    for (final b in bookings) {
      final itemId = plan.created['${b.body['key']}'];
      for (final f in b.files) {
        try {
          await repo.addFile(id, itemId!, f.fileName, f.dataUrl);
        } catch (_) {
          failed++;
        }
      }
    }
    ref.invalidate(myPlansProvider);
    if (failed > 0 && context.mounted) {
      hueToast(
        context,
        'Your plan is saved, but $failed ${failed == 1 ? 'file' : 'files'} did not upload. Open the booking to add it again.',
      );
    }
    return id;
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
    _place.text = start;
    if (widget.destination.isNotEmpty) {
      Future.microtask(() {
        if (mounted) _setPlace(widget.destination);
      });
    }
  }

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  void _update(Answers a) => ref.read(newTripProvider.notifier).set(a);

  /// Areas belong to a country, so a new place clears them.
  void _setPlace(String place) {
    final a = ref.read(newTripProvider);
    if (a.destination == place) return;
    _update(a.copyWith(destination: place, areas: const []));
  }

  String get _blocked {
    final a = ref.read(newTripProvider);
    return switch (step) {
      0 when a.destination.isEmpty => 'Pick a place',
      2 when !a.datesReady => a.specific ? 'Pick your dates' : 'Pick a month',
      2 => a.datesProblem,
      3 when a.countsPeople && a.travellers < 2 => 'Add at least two people',
      _ => '',
    };
  }

  Future<void> _pickDates(Answers a) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final keep = a.start != null && !a.start!.isBefore(today);
    final range = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: DateTime(now.year + 2, now.month, now.day),
      initialDateRange: keep && a.end != null
          ? DateTimeRange(start: a.start!, end: a.end!)
          : null,
      helpText: 'First and last day of the trip',
      saveText: 'Done',
    );
    if (range == null || !mounted) return;
    _update(
      ref
          .read(newTripProvider)
          .copyWith(dateMode: 'specific', start: range.start, end: range.end),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(newTripProvider);
    final presets = ref.watch(destinationsProvider);
    final blocked = _blocked;
    final titles = [
      'Where do you want to go?',
      'Which part of ${a.destination}?',
      'When are you going?',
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
      sub: step == 5
          ? '${a.destination} · ${a.when} · ${a.people}'
          : 'Question ${step + 1} of 5',
      footer: step == 5
          ? null
          : SkipFooter(
              label: 'Not sure yet, suggest places',
              onSkip: step == 1 && a.areas.isEmpty
                  ? () => setState(() => step++)
                  : null,
              child: HueButton(
                step == 4 ? 'See ways to plan' : 'Next',
                onPressed: blocked.isEmpty && !(step == 1 && a.areas.isEmpty)
                    ? () {
                        FocusScope.of(context).unfocus();
                        setState(() => step++);
                      }
                    : null,
              ),
            ),
      children: [
        HueStepper(steps: _questions, current: step),
        if (step == 0) ...[
          TextField(
            controller: _place,
            onChanged: (v) => _setPlace(v.trim()),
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
                      _place.text = d.name;
                      _setPlace(d.name);
                    },
                  ),
              ],
            ),
          ),
        ],
        if (step == 1)
          _AreaPicker(
            answers: a,
            onChanged: (areas) =>
                _update(ref.read(newTripProvider).copyWith(areas: areas)),
          ),
        if (step == 2) ...[
          BigChoice(
            value: a.dateMode,
            options: const [
              (
                'specific',
                Icons.event_available_rounded,
                'Specific dates',
                'I know when I leave and come back',
              ),
              (
                'flexible',
                Icons.date_range_rounded,
                'Flexible',
                'I know the month and how many days',
              ),
            ],
            onChanged: (v) {
              _update(a.copyWith(dateMode: v));
              if (v == 'specific' && a.start == null) {
                _pickDates(a.copyWith(dateMode: v));
              }
            },
          ),
          if (a.specific)
            HueCard(
              onTap: () => _pickDates(a),
              child: Row(
                children: [
                  const Icon(Icons.calendar_month_rounded, color: Hue.green),
                  const SizedBox(width: 12),
                  Expanded(
                    child: a.datesReady
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${shortDate(a.start!)} to ${shortDate(a.end!)} ${a.end!.year}',
                                style: Hue.body(15, weight: FontWeight.w700),
                              ),
                              Text(
                                '${a.tripDays} days, ${a.nights} ${a.nights == 1 ? 'night' : 'nights'}',
                                style: Hue.body(12, color: Hue.muted),
                              ),
                            ],
                          )
                        : Text(
                            'Pick your first and last day',
                            style: Hue.body(15, weight: FontWeight.w700),
                          ),
                  ),
                  Text(
                    a.datesReady ? 'Change' : 'Open',
                    style: Hue.body(
                      13,
                      weight: FontWeight.w700,
                      color: Hue.green,
                    ),
                  ),
                ],
              ),
            ),
          if (a.dateMode == 'flexible') ...[
            HueCard(
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'How many days?',
                      style: Hue.body(15, weight: FontWeight.w700),
                    ),
                  ),
                  HueCounter(
                    text: '${a.days} days',
                    lessLabel: 'Fewer days',
                    moreLabel: 'More days',
                    onLess: a.days > 2
                        ? () => _update(a.copyWith(days: a.days - 1))
                        : null,
                    onMore: a.days < Answers.maxDays
                        ? () => _update(a.copyWith(days: a.days + 1))
                        : null,
                  ),
                ],
              ),
            ),
            Text('WHICH MONTH?', style: Hue.label()),
            HueChipWrap(
              options: monthsFrom(DateTime.now()),
              isSelected: (m) => a.month == m,
              onTap: (m) => _update(a.copyWith(month: m)),
            ),
          ],
          if (a.datesProblem.isNotEmpty)
            HueCard(
              color: Hue.blush,
              child: Text(
                a.datesProblem,
                style: Hue.body(13, color: Hue.rust, height: 1.4),
              ),
            ),
        ],
        if (step == 3) ...[
          HueChipWrap(
            options: _whos,
            isSelected: (m) => a.who == m,
            onTap: (m) => _update(a.copyWith(who: m)),
          ),
          if (a.countsPeople) ...[
            HueCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(
                children: [
                  _PeopleRow(
                    title: 'Adults',
                    sub: '12 and older',
                    count: a.adults,
                    min: 1,
                    full: a.travellers >= Answers.maxPeople,
                    onChanged: (n) => _update(a.copyWith(adults: n)),
                  ),
                  _PeopleRow(
                    title: 'Children',
                    sub: '2 to 11 years',
                    count: a.children,
                    full: a.travellers >= Answers.maxPeople,
                    onChanged: (n) => _update(a.copyWith(children: n)),
                  ),
                  _PeopleRow(
                    title: 'Infants',
                    sub: 'Under 2, on a lap in the plane',
                    count: a.infants,
                    // One lap each.
                    full:
                        a.travellers >= Answers.maxPeople ||
                        a.infants >= a.adults,
                    onChanged: (n) => _update(a.copyWith(infants: n)),
                  ),
                ],
              ),
            ),
            Text(
              '${a.travellers} ${a.travellers == 1 ? 'person' : 'people'} in all',
              style: Hue.body(13, color: Hue.muted),
            ),
          ],
        ],
        if (step == 4) ...[
          Text('BUDGET', style: Hue.label()),
          HueSegment(
            options: const ['Budget', 'Comfort', 'Luxury'],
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
        if (step == 5) ...[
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
            sub: 'Tell us the trip you have in mind. You get a day-by-day plan to change as you like.',
            bg: Hue.mint,
            fg: Hue.green,
            onTap: () => context.push('/trips/new/ai'),
          ),
          _WayCard(
            mark: 'SELF',
            title: 'Plan it myself',
            sub: 'Add your flights and stays, then fill the days your way. Ask for ideas any time.',
            bg: Hue.white,
            fg: Hue.ink,
            onTap: () => context.push('/trips/new/self'),
          ),
        ],
      ],
    );
  }
}

/// Parts of the country, numbered in the order they are tapped.
class _AreaPicker extends ConsumerStatefulWidget {
  const _AreaPicker({required this.answers, required this.onChanged});
  final Answers answers;
  final ValueChanged<List<TripArea>> onChanged;

  @override
  ConsumerState<_AreaPicker> createState() => _AreaPickerState();
}

class _AreaPickerState extends ConsumerState<_AreaPicker> {
  final _own = TextEditingController();

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  /// Read fresh, so two quick taps both count.
  List<TripArea> get _picked => ref.read(newTripProvider).areas;

  void _toggle(TripArea area) {
    final at = _picked.indexWhere((a) => a.name == area.name);
    if (at >= 0) return widget.onChanged([..._picked]..removeAt(at));
    if (_picked.length == 8) return hueToast(context, 'Up to 8 places a trip');
    widget.onChanged([..._picked, area]);
  }

  void _addOwn() {
    final name = _own.text.trim();
    if (name.isEmpty) return;
    if (!_picked.any((a) => a.name.toLowerCase() == name.toLowerCase())) {
      _toggle(TripArea(name: name));
    }
    _own.clear();
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final destination = widget.answers.destination;
    final areas = ref.watch(areasProvider(destination));
    final known = areas.asData?.value ?? const <TripArea>[];
    final own = _picked.where((p) => !known.any((k) => k.name == p.name));
    final regions = <String, List<TripArea>>{};
    for (final a in known) {
      regions.putIfAbsent(a.region, () => []).add(a);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tap the places in the order you want to visit them.',
          style: Hue.body(14, color: Hue.ink2, height: 1.4),
        ),
        const SizedBox(height: 14),
        if (areas.isLoading) const HueLoading(height: 260),
        for (final r in regions.entries) ...[
          Text(r.key.toUpperCase(), style: Hue.label()),
          const SizedBox(height: 8),
          for (final a in r.value) ...[
            _AreaRow(
              area: a,
              order: _picked.indexWhere((p) => p.name == a.name) + 1,
              onTap: () => _toggle(a),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 10),
        ],
        if (own.isNotEmpty) ...[
          Text('YOUR OWN', style: Hue.label()),
          const SizedBox(height: 8),
          for (final a in own) ...[
            _AreaRow(
              area: a,
              order: _picked.indexOf(a) + 1,
              onTap: () => _toggle(a),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 10),
        ],
        if (!areas.isLoading)
          TextField(
            controller: _own,
            maxLength: 80,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _addOwn(),
            style: Hue.body(14),
            decoration:
                tripInput(
                  known.isEmpty
                      ? 'Type a town, city or island'
                      : 'Somewhere else? Type it here',
                ).copyWith(
                  suffixIcon: IconButton(
                    tooltip: 'Add this place',
                    icon: const Icon(Icons.add_rounded, color: Hue.green),
                    onPressed: _addOwn,
                  ),
                ),
          ),
      ],
    );
  }
}

class _AreaRow extends StatelessWidget {
  const _AreaRow({
    required this.area,
    required this.order,
    required this.onTap,
  });
  final TripArea area;

  /// 1 for the first place picked; 0 when it is not picked.
  final int order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: order > 0,
    child: HueCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: order > 0 ? Hue.ink : null,
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(area.name, style: Hue.body(15, weight: FontWeight.w700)),
                if (area.sub.isNotEmpty)
                  Text(area.sub, style: Hue.body(12, color: Hue.muted)),
              ],
            ),
          ),
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: order > 0 ? Hue.ink : Hue.white,
              shape: BoxShape.circle,
              border: Border.all(color: order > 0 ? Hue.ink : Hue.faint),
            ),
            child: order > 0
                ? Text(
                    '$order',
                    style: Hue.body(
                      13,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  )
                : null,
          ),
        ],
      ),
    ),
  );
}

class _PeopleRow extends StatelessWidget {
  const _PeopleRow({
    required this.title,
    required this.sub,
    required this.count,
    required this.full,
    required this.onChanged,
    this.min = 0,
  });
  final String title;
  final String sub;
  final int count;
  final int min;
  final bool full;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Hue.body(15, weight: FontWeight.w700)),
              Text(sub, style: Hue.body(12, color: Hue.muted)),
            ],
          ),
        ),
        HueCounter(
          text: '$count',
          lessLabel: 'Fewer ${title.toLowerCase()}',
          moreLabel: 'More ${title.toLowerCase()}',
          onLess: count > min ? () => onChanged(count - 1) : null,
          onMore: full ? null : () => onChanged(count + 1),
        ),
      ],
    ),
  );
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
