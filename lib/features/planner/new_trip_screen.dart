import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/voice.dart';
import '../../shared/hue/hue_pickers.dart';
import 'found_bookings.dart';
import 'getting_there.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_widgets.dart';
import 'travel_booking.dart';

/// The answers to the questions. Kept alive so they survive sign-in
/// and the hop to a creator trip. Cleared when the traveler leaves the page
/// or the trip is saved, so the next new trip starts empty.
final newTripProvider = NotifierProvider<NewTripController, Answers>(
  NewTripController.new,
);

class NewTripController extends Notifier<Answers> {
  @override
  Answers build() => const Answers();

  void set(Answers next) => state = next;
  void clear() => state = const Answers();
}

const _whos = ['Solo', 'Couple', 'Friends', 'Family'];
final areasProvider = FutureProvider.autoDispose.family<List<TripArea>, String>(
  (ref, destination) => ref.watch(plannerRepositoryProvider).areas(destination),
);

/// Creates a plan, asking the guest to sign in first. Tickets are uploaded once
/// their item exists. Returns the plan id.
Future<String?> createPlan(
  BuildContext context,
  WidgetRef ref, {
  required String mode,
  Answers? answers,
  String? templateId,
  List<RouteStop>? route,
  List<Map<String, dynamic>> drafted = const [],
  Map<String, dynamic> journey = const {},
  List<TripBooking> bookings = const [],
}) async {
  if (ref.read(sessionProvider).value == null) {
    signInFirst(context);
    return null;
  }
  final repo = ref.read(plannerRepositoryProvider);
  try {
    final plan = await repo.create(
      answers: answers ?? ref.read(newTripProvider),
      mode: mode,
      templateId: templateId,
      route: route,
      items: templateId != null
          ? null
          : [for (final b in bookings) b.body, ...drafted],
      journey: journey,
    );
    final id = plan.summary.id;
    ref.read(newTripProvider.notifier).clear();
    ref.read(foundWaitingProvider.notifier).made(id);
    var failed = 0;
    for (final b in bookings) {
      final itemId = plan.created['${b.body['key']}'];
      for (final f in b.files) {
        try {
          await repo.addFile(id, 'items/${itemId!}', f.fileName, f.dataUrl);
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

/// Plan a trip on one page: say it in a sentence, or tap through a few short
/// answers. The first missing answer is open; the rest show what is chosen.
class NewTripScreen extends ConsumerStatefulWidget {
  const NewTripScreen({
    super.key,
    this.destination = '',
    this.wish = '',
    this.budget = '',
    this.from,
    this.until,
    this.found = '',
  });
  final String destination;

  /// A forwarded email whose bookings go on this trip.
  final String found;

  /// Suggested dates, from a season card.
  final DateTime? from;
  final DateTime? until;

  /// The comfort picked next to the place.
  final String budget;

  /// Typed on Home: read into the answers right away.
  final String wish;

  @override
  ConsumerState<NewTripScreen> createState() => _NewTripScreenState();
}

class _NewTripScreenState extends ConsumerState<NewTripScreen> {
  /// `where`, `when`, `travel`, `who`, `style`, or '' when all are closed.
  String open = '';
  bool reading = false;
  bool creating = false;
  bool filled = false;
  final _wish = TextEditingController();
  final _place = TextEditingController();
  final _keys = {
    for (final k in const ['where', 'when', 'travel', 'who', 'style'])
      k: GlobalKey(),
  };

  /// Asked once by itself. After that it opens when tapped.
  bool askedTravel = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(foundWaitingProvider.notifier).wait(widget.found);
    });
    Future.microtask(_startFromHome);
    final a = ref.read(newTripProvider);
    _wish.text = a.brief;
    open = widget.destination.isNotEmpty ? 'where' : _missing(a);
    if (widget.destination.isNotEmpty) {
      Future.microtask(() {
        if (!mounted) return;
        _setPlace(widget.destination);
        if (const ['Budget', 'Comfort', 'Luxury'].contains(widget.budget)) {
          _update(ref.read(newTripProvider).copyWith(budget: widget.budget));
        }
        final (from, until) = (widget.from, widget.until);
        if (from != null && until != null && !until.isBefore(from)) {
          _update(
            ref
                .read(newTripProvider)
                .copyWith(dateMode: 'specific', start: from, end: until),
          );
          // Open on the dates: they are ours, not yet theirs.
          setState(() => open = 'when');
        }
      });
    } else if (widget.wish.isNotEmpty && a.brief.isEmpty) {
      _wish.text = widget.wish;
      Future.microtask(() {
        if (mounted) _fill();
      });
    }
  }

  @override
  void dispose() {
    _wish.dispose();
    _place.dispose();
    super.dispose();
  }

  void _update(Answers a) => ref.read(newTripProvider.notifier).set(a);

  /// The town from their profile, unless they said another.
  Future<void> _startFromHome() async {
    if (!mounted || ref.read(sessionProvider).value == null) return;
    final town = await homeTown(ref);
    if (!mounted || town.isEmpty) return;
    final a = ref.read(newTripProvider);
    if (a.getting.from.isEmpty) {
      _update(a.copyWith(getting: a.getting.copyWith(from: town)));
    }
  }

  /// Areas belong to a country, so a new place clears them.
  void _setPlace(String place) {
    final a = ref.read(newTripProvider);
    if (a.destination == place) return;
    // So does the way to get there: no driving abroad.
    _update(
      a.copyWith(
        destination: place,
        areas: const [],
        getting: a.getting.copyWith(mode: ''),
      ),
    );
  }

  /// The first answer still needed.
  static String _missing(Answers a) => a.destination.isEmpty
      ? 'where'
      : !a.datesReady || a.datesProblem.isNotEmpty
      ? 'when'
      : a.countsPeople && a.travellers < 2
      ? 'who'
      : '';

  void _show(String section) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => open = open == section ? '' : section);
    if (open.isEmpty) return;
    Future.delayed(const Duration(milliseconds: 260), () {
      final at = _keys[section]?.currentContext;
      if (!mounted || at == null || !at.mounted) return;
      Scrollable.ensureVisible(
        at,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
        alignment: 0.05,
      );
    });
  }

  /// Closes [section] and opens the next one that still needs an answer.
  void _next(String section) {
    final missing = _missing(ref.read(newTripProvider));
    if (missing == section) return;
    open = section;
    // The trip starts with the arrival: ask for it right after the dates.
    if (missing.isEmpty && section != 'travel' && !askedTravel) {
      askedTravel = true;
      return _show('travel');
    }
    _show(missing.isEmpty ? section : missing);
  }

  /// Reads the sentence into the answers below.
  Future<void> _fill() async {
    final text = _wish.text.trim();
    if (text.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => reading = true);
    try {
      final wish = await ref.read(plannerRepositoryProvider).wish(text);
      var known = const <TripArea>[];
      if (wish.areas.isNotEmpty) {
        try {
          known = await ref.read(areasProvider(wish.destination).future);
        } catch (_) {
          // The places still work without their usual nights.
        }
      }
      if (!mounted) return;
      final a = wish
          .fill(ref.read(newTripProvider), known)
          .copyWith(brief: text);
      _update(a);
      setState(() {
        filled = !wish.empty;
        open = _missing(a);
        if (open.isEmpty && !askedTravel) {
          askedTravel = true;
          open = 'travel';
        }
      });
      if (wish.empty) {
        hueToast(context, 'Got it. Now pick where and when below.');
      }
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    } finally {
      if (mounted) setState(() => reading = false);
    }
  }

  /// False when something is missing: then its card opens instead.
  bool _ready() {
    final a = ref.read(newTripProvider);
    final missing = _missing(a);
    if (missing.isEmpty) return true;
    if (open != missing) _show(missing);
    hueToast(context, switch (missing) {
      'where' => 'Pick where you are going',
      'when' =>
        a.datesProblem.isNotEmpty ? a.datesProblem : 'Pick when you are going',
      _ => 'Add at least two people',
    });
    return false;
  }

  void _keepBrief() =>
      _update(ref.read(newTripProvider).copyWith(brief: _wish.text.trim()));

  /// A sentence nobody read yet is read first, so typing it is enough.
  Future<void> _readFirst() async {
    // Dropped here, or coming back to this page opens the keyboard again.
    FocusManager.instance.primaryFocus?.unfocus();
    final waiting =
        !filled &&
        _wish.text.trim().isNotEmpty &&
        _missing(ref.read(newTripProvider)).isNotEmpty;
    if (waiting) await _fill();
  }

  Future<void> _withAi() async {
    await _readFirst();
    if (!mounted) return;
    _keepBrief();
    if (_ready()) context.push('/trips/new/ai');
  }

  Future<void> _empty() async {
    await _readFirst();
    if (!mounted) return;
    _keepBrief();
    if (!_ready()) return;
    setState(() => creating = true);
    final id = await createPlan(
      context,
      ref,
      mode: 'self',
      route: ref.read(newTripProvider).route,
    );
    if (!mounted) return;
    setState(() => creating = false);
    if (id != null) context.go('/trips/plan/$id');
  }

  Future<void> _pickDates(Answers a) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final keep = a.start != null && !a.start!.isBefore(today);
    final range = await showHueDates(
      context,
      title: 'When are you going?',
      first: today,
      last: DateTime(now.year + 2, now.month, now.day),
      value: keep && a.end != null
          ? DateTimeRange(start: a.start!, end: a.end!)
          : null,
    );
    if (range == null || !mounted) return;
    _update(
      ref
          .read(newTripProvider)
          .copyWith(dateMode: 'specific', start: range.start, end: range.end),
    );
    _next('when');
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(newTripProvider);
    final answers = ref.read(newTripProvider.notifier);
    return PopScope(
      // Only a real way back ends the trip: sign-in and the pages opened from
      // here return to the same answers.
      onPopInvokedWithResult: (left, _) {
        if (left) Future.microtask(answers.clear);
      },
      child: HuePage(
        back: true,
        onBack: () {
          if (context.canPop()) return context.pop();
          answers.clear();
          context.go('/');
        },
        title: 'Plan a trip',
        sub: 'A few quick answers. You can change everything later.',
        footer: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            HueButton(
              'Plan it with Niya, our AI',
              icon: Icons.auto_awesome_rounded,
              busy: reading,
              onPressed: creating ? null : _withAi,
            ),
            const SizedBox(height: 8),
            HueButton(
              'Start with empty days',
              secondary: true,
              busy: creating,
              onPressed: reading ? null : _empty,
            ),
          ],
        ),
        children: [
          _WishBox(
            controller: _wish,
            busy: reading,
            filled: filled,
            onChanged: () => setState(() => filled = false),
            onFill: _fill,
          ),
          Column(
            children: [
              _Section(
                key: _keys['where'],
                icon: Icons.place_outlined,
                title: 'Where',
                value: a.destination.isEmpty
                    ? ''
                    : a.areas.isEmpty
                    ? a.destination
                    : '${a.destination}: ${a.areas.map((x) => x.name).join(', ')}',
                hint: 'Pick a country',
                open: open == 'where',
                onTap: () => _show('where'),
                child: _where(a),
              ),
              const SizedBox(height: 10),
              _Section(
                key: _keys['when'],
                icon: Icons.calendar_month_outlined,
                title: 'When',
                value: !a.datesReady
                    ? ''
                    : a.specific
                    ? '${a.when}, ${a.tripDays} days'
                    : a.when,
                hint: 'Dates, or just a month',
                warn: a.datesProblem.isNotEmpty,
                open: open == 'when',
                onTap: () => _show('when'),
                child: _when(a),
              ),
              const SizedBox(height: 10),
              _Section(
                key: _keys['travel'],
                icon: Icons.commute_rounded,
                title: 'Getting there',
                value: gettingText(a.getting),
                hint: 'Arrival and departure',
                open: open == 'travel',
                onTap: () => _show('travel'),
                child: GettingForm(
                  destination: a.destination,
                  value: a.getting,
                  onChanged: (g) =>
                      _update(ref.read(newTripProvider).copyWith(getting: g)),
                  onDone: () => _next('travel'),
                ),
              ),
              const SizedBox(height: 10),
              _Section(
                key: _keys['who'],
                icon: Icons.group_outlined,
                title: 'Who',
                value: a.countsPeople ? '${a.who}, ${a.people}' : a.who,
                hint: '',
                open: open == 'who',
                onTap: () => _show('who'),
                child: _who(a),
              ),
              const SizedBox(height: 10),
              _Section(
                key: _keys['style'],
                icon: Icons.tune_rounded,
                title: 'Style',
                value: [
                  a.budget,
                  a.pace.toLowerCase(),
                  ...a.interests.map((i) => i.toLowerCase()),
                ].join(', '),
                hint: '',
                open: open == 'style',
                onTap: () => _show('style'),
                child: _style(a),
              ),
            ],
          ),
          if (a.destination.isNotEmpty)
            TextButton.icon(
              onPressed: () => context.push('/trips/new/browse'),
              icon: const Icon(Icons.auto_stories_outlined, size: 18),
              style: TextButton.styleFrom(foregroundColor: Hue.link),
              label: Text(
                'Or start from a ready-made trip for ${a.destination}',
                style: Hue.body(13, weight: FontWeight.w700, color: Hue.link),
              ),
            ),
        ],
      ),
    );
  }

  Widget _where(Answers a) {
    if (a.destination.isEmpty) {
      final presets = ref.watch(destinationsProvider);
      void type() {
        final name = _place.text.trim();
        if (name.isEmpty) return;
        FocusManager.instance.primaryFocus?.unfocus();
        _setPlace(name);
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          presets.when(
            loading: () => const HueLoading(height: 120),
            error: (e, _) => HueError(
              error: e,
              onRetry: () => ref.invalidate(destinationsProvider),
            ),
            data: (list) => SizedBox(
              height: 120,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, i) => SizedBox(
                  width: 132,
                  child: _DestTile(
                    preset: list[i],
                    onTap: () => _setPlace(list[i].name),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _place,
            maxLength: 80,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.words,
            onSubmitted: (_) => type(),
            style: Hue.body(14),
            decoration: tripInput('Or type a country or a city').copyWith(
              suffixIcon: IconButton(
                tooltip: 'Use this place',
                icon: const Icon(Icons.arrow_forward_rounded, color: Hue.link),
                onPressed: type,
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Which part of ${a.destination}? Tap in the order you want to visit.',
                style: Hue.body(13, color: Hue.ink2, height: 1.4),
              ),
            ),
            TextButton(
              onPressed: () {
                _place.clear();
                _setPlace('');
              },
              child: Text(
                'Change',
                style: Hue.body(13, weight: FontWeight.w700, color: Hue.link),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _AreaPicker(
          destination: a.destination,
          onChanged: (areas) =>
              _update(ref.read(newTripProvider).copyWith(areas: areas)),
        ),
        const SizedBox(height: 14),
        HueButton(
          a.areas.isEmpty ? 'Not sure yet, suggest places' : 'Done',
          secondary: a.areas.isEmpty,
          onPressed: () => _next('where'),
        ),
      ],
    );
  }

  Widget _when(Answers a) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      HueSegment(
        options: const ['Specific dates', 'Flexible'],
        value: a.dateMode.isEmpty
            ? ''
            : a.specific
            ? 'Specific dates'
            : 'Flexible',
        onChanged: (v) {
          final next = a.copyWith(
            dateMode: v == 'Flexible' ? 'flexible' : 'specific',
          );
          _update(next);
          if (next.specific && a.start == null) _pickDates(next);
        },
      ),
      if (a.dateMode.isEmpty) ...[
        const SizedBox(height: 10),
        Text(
          'Know the dates? Pick them. Only know the month? Choose Flexible.',
          style: Hue.body(13, color: Hue.muted, height: 1.4),
        ),
      ],
      if (a.specific) ...[
        const SizedBox(height: 12),
        HueButton(
          a.start == null || a.end == null
              ? 'Pick your first and last day'
              : '${shortDate(a.start!)} to ${shortDate(a.end!)} ${a.end!.year}',
          icon: Icons.edit_calendar_outlined,
          secondary: true,
          onPressed: () => _pickDates(a),
        ),
      ],
      if (a.dateMode == 'flexible') ...[
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                'How many days?',
                style: Hue.body(14, weight: FontWeight.w700),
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
        const SizedBox(height: 12),
        HueChipWrap(
          options: monthsFrom(DateTime.now()),
          isSelected: (m) => a.month == m,
          onTap: (m) {
            _update(a.copyWith(month: m));
            _next('when');
          },
        ),
      ],
      if (a.datesProblem.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text(a.datesProblem, style: Hue.body(13, color: Hue.warn, height: 1.4)),
      ],
    ],
  );

  Widget _who(Answers a) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      HueChipWrap(
        options: _whos,
        isSelected: (m) => a.who == m,
        onTap: (m) {
          final next = a.copyWith(who: m);
          _update(next);
          if (!next.countsPeople) _next('who');
        },
      ),
      if (a.countsPeople) ...[
        const SizedBox(height: 8),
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
          full: a.travellers >= Answers.maxPeople || a.infants >= a.adults,
          onChanged: (n) => _update(a.copyWith(infants: n)),
        ),
      ],
    ],
  );

  Widget _style(Answers a) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      HueSegment(
        options: const ['Budget', 'Comfort', 'Luxury'],
        value: a.budget,
        onChanged: (v) => _update(a.copyWith(budget: v)),
      ),
      const SizedBox(height: 10),
      HueSegment(
        options: const ['Relaxed', 'Balanced', 'Packed'],
        value: a.pace,
        onChanged: (v) => _update(a.copyWith(pace: v)),
      ),
      const SizedBox(height: 12),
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
  );
}

/// The trip in the traveler's own words. Fills in the answers, and goes to
/// the AI planner with them.
class _WishBox extends StatelessWidget {
  const _WishBox({
    required this.controller,
    required this.busy,
    required this.filled,
    required this.onChanged,
    required this.onFill,
  });
  final TextEditingController controller;
  final bool busy;
  final bool filled;
  final VoidCallback onChanged;
  final VoidCallback onFill;

  @override
  Widget build(BuildContext context) => HueCard(
    color: Hue.mint,
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Say it in your own words',
          style: Hue.body(15, weight: FontWeight.w700, color: Hue.green),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          onChanged: (_) => onChanged(),
          minLines: 2,
          maxLines: 5,
          maxLength: 1500,
          textCapitalization: TextCapitalization.sentences,
          style: Hue.body(14, height: 1.45),
          decoration:
              tripInput(
                'A week in Krabi and Phuket in March with my wife. Beaches, good food, nothing rushed.',
              ).copyWith(
                hintMaxLines: 3,
                suffixIcon: VoiceButton(
                  controller: controller,
                  maxLength: 1500,
                  onChanged: onChanged,
                ),
              ),
        ),
        if (controller.text.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          if (filled)
            Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: Hue.green,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Filled in below. Change anything that is off.',
                    style: Hue.body(13, color: Hue.link),
                  ),
                ),
              ],
            )
          else
            HueButton(
              'Fill in my answers',
              secondary: true,
              busy: busy,
              onPressed: onFill,
            ),
        ],
      ],
    ),
  );
}

/// One answer: closed it shows the choice, open it shows the options.
class _Section extends StatelessWidget {
  const _Section({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.hint,
    required this.open,
    required this.onTap,
    required this.child,
    this.warn = false,
  });
  final IconData icon;
  final String title;
  final String value;
  final String hint;
  final bool open;
  final bool warn;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 15, 12, 15),
              child: Row(
                children: [
                  Icon(icon, size: 22, color: Hue.link),
                  const SizedBox(width: 12),
                  Text(title, style: Hue.body(15, weight: FontWeight.w700)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      value.isEmpty ? hint : value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: Hue.body(
                        14,
                        weight: value.isEmpty
                            ? FontWeight.w500
                            : FontWeight.w600,
                        color: warn
                            ? Hue.warn
                            : value.isEmpty
                            ? Hue.muted
                            : Hue.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(
                      Icons.expand_more_rounded,
                      color: Hue.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: open
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: child,
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    ),
  );
}

/// Parts of the country, numbered in the order they are tapped.
class _AreaPicker extends ConsumerStatefulWidget {
  const _AreaPicker({required this.destination, required this.onChanged});
  final String destination;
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
    if (_picked.length == 8) {
      hueToast(context, 'Up to 8 places a trip');
      return;
    }
    widget.onChanged([..._picked, area]);
  }

  void _addOwn() {
    final name = _own.text.trim();
    if (name.isEmpty) return;
    if (!_picked.any((a) => a.name.toLowerCase() == name.toLowerCase())) {
      _toggle(TripArea(name: name));
    }
    _own.clear();
    FocusManager.instance.primaryFocus?.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final areas = ref.watch(areasProvider(widget.destination));
    final known = areas.asData?.value ?? const <TripArea>[];
    final picked = ref.watch(newTripProvider).areas;
    final own = picked.where((p) => !known.any((k) => k.name == p.name));
    int order(TripArea a) => picked.indexWhere((p) => p.name == a.name) + 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (areas.isLoading)
          const HueLoading(height: 96)
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final a in [...known, ...own])
                Tooltip(
                  message: a.sub.isEmpty ? a.name : a.sub,
                  child: HueChip(
                    order(a) > 0 ? '${order(a)}  ${a.name}' : a.name,
                    selected: order(a) > 0,
                    onTap: () => _toggle(a),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 10),
        TextField(
          controller: _own,
          maxLength: 80,
          textInputAction: TextInputAction.done,
          textCapitalization: TextCapitalization.words,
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
                  icon: const Icon(Icons.add_rounded, color: Hue.link),
                  onPressed: _addOwn,
                ),
              ),
        ),
      ],
    );
  }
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
  const _DestTile({required this.preset, required this.onTap});
  final DestinationPreset preset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: preset.name,
    excludeSemantics: true,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Material(
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              StockArt(preset.cover),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.center,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xAA12232A)],
                  ),
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 8,
                child: Text(
                  preset.name,
                  style: Hue.display(17, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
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
      tab: source,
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
                        'Plan it with Niya, our AI, or build it yourself.',
                        style: Hue.body(13, color: Hue.muted),
                      ),
                      const SizedBox(height: 12),
                      HueButton(
                        'Plan with Niya',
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
