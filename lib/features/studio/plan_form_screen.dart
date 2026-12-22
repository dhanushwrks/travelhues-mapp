import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/maps_repository.dart';
import '../../shared/models/story.dart';
import '../../shared/widgets/motion.dart';
import '../onboarding/onboarding_kit.dart';
import 'plan_reservations.dart';
import 'studio_kit.dart';
import 'studio_providers.dart';
import 'studio_repository.dart';

const commuteModes = <String, String>{
  'walk': 'Walk',
  'cycle': 'Cycle',
  'cab': 'Cab',
  'public': 'Transit',
  'self_drive': 'Drive',
  'flight': 'Flight',
};

const _modeIcons = <String, IconData>{
  'walk': Icons.directions_walk_rounded,
  'cycle': Icons.pedal_bike_rounded,
  'cab': Icons.local_taxi_outlined,
  'public': Icons.directions_bus_outlined,
  'self_drive': Icons.directions_car_outlined,
  'flight': Icons.flight_rounded,
};

/// The longest day title, as on web.
const dayTitleLimit = 150;

/// A find with no pin is stored at 0, 0.
bool _pinned(Spot? spot) =>
    spot != null && (spot.lat.abs() > 0.0001 || spot.lng.abs() > 0.0001);

String _distance(int metres) =>
    metres < 1000 ? '$metres m' : '${(metres / 1000).toStringAsFixed(1)} km';

var _nextId = 0;

/// One row of a day's schedule: a note, or a stop at one of the story's finds
/// with how to get there from the stop before it.
class PlanBlockDraft {
  PlanBlockDraft.note(this.note)
      : id = _nextId++,
        spotId = null;

  PlanBlockDraft.stop(this.spotId, {Map<String, dynamic>? commute})
      : id = _nextId++,
        note = '',
        commute = commute == null ? null : {...commute};

  final int id;
  final String? spotId;
  String note;

  /// Kept whole so maps data survives a save.
  Map<String, dynamic>? commute;

  bool get isNote => spotId == null;
}

class PlanDayDraft {
  PlanDayDraft({String title = '', String brief = '', List<PlanBlockDraft>? blocks})
      : title = TextEditingController(text: title),
        brief = TextEditingController(text: brief),
        blocks = blocks ?? [];

  final TextEditingController title;
  final TextEditingController brief;
  final List<PlanBlockDraft> blocks;

  void dispose() {
    title.dispose();
    brief.dispose();
  }
}

/// The spot id of the last stop before [index] on a day, if any.
String? priorStopId(List<PlanBlockDraft> blocks, int index) {
  for (var i = index - 1; i >= 0; i--) {
    if (!blocks[i].isNote) return blocks[i].spotId;
  }
  return null;
}

/// What a reorder or removal does to each stop's leg, as on web: a stop that
/// is now first loses its leg; a stop whose previous stop changed keeps its
/// mode, cost and notes but drops the old time so it can be estimated again.
/// Flights are left alone. Returns the stops that need a new estimate.
List<PlanBlockDraft> settleCommutesAfterReorder(
  List<PlanBlockDraft> before,
  List<PlanBlockDraft> after,
) {
  final oldIndex = {for (var i = 0; i < before.length; i++) before[i].id: i};
  final stale = <PlanBlockDraft>[];
  for (var i = 0; i < after.length; i++) {
    final block = after[i];
    final leg = block.commute;
    if (block.isNote || leg == null) continue;
    final nextPrior = priorStopId(after, i);
    final was = oldIndex[block.id];
    final prevPrior = was == null ? null : priorStopId(before, was);
    if (nextPrior == null) {
      block.commute = null;
      continue;
    }
    if (nextPrior == prevPrior || leg['mode'] == 'flight') continue;
    block.commute = {
      'mode': leg['mode'],
      if (leg['notes'] != null) 'notes': leg['notes'],
      if (leg['costThb'] != null) 'costThb': leg['costThb'],
    };
    stale.add(block);
  }
  return stale;
}

/// Shifts reservation days after day [removed] is taken out, as on web.
List<Map<String, dynamic>> shiftReservationsAfterRemovingDay(
  List<Map<String, dynamic>> reservations,
  int removed,
  int dayCount,
) {
  final last = math.max(0, dayCount - 1);
  int shift(int value) => value > removed
      ? value - 1
      : value == removed
          ? math.max(0, value - 1)
          : value;
  return [
    for (final r in reservations)
      () {
        final from = math.min(shift((r['fromDay'] as num?)?.toInt() ?? 0), last);
        final to = math.min(math.max(shift((r['toDay'] as num?)?.toInt() ?? from), from), last);
        return {...r, 'fromDay': from, 'toDay': to};
      }(),
  ];
}

/// "Cab · 25 min · ₹200 · 3.4 km" for a leg.
String commuteSummary(Map<String, dynamic> leg) {
  final minutes = (leg['minutes'] as num?)?.toInt() ?? (leg['mapsMinutes'] as num?)?.toInt() ?? 0;
  final cost = (leg['costThb'] as num?)?.toInt() ?? 0;
  final distance = (leg['mapsDistanceM'] as num?)?.toInt() ?? 0;
  return [
    commuteModes[leg['mode']] ?? 'Commute',
    if (minutes > 0) formatDuration(minutes),
    if (cost > 0) formatInr(cost),
    if (distance > 0 && leg['minutesSource'] != 'manual') _distance(distance),
  ].join(' · ');
}

/// The create and edit itinerary page, ported from web `plan-form.tsx`:
/// reservations, day tabs, each day's schedule of finds and notes, and how
/// to get from one find to the next. Creators use it for a story's plans and
/// travelers for a trip's itinerary.
class PlanFormScreen extends ConsumerStatefulWidget {
  const PlanFormScreen({
    super.key,
    required this.storySlug,
    this.planSlug,
    this.trip = false,
    this.initialDays = 1,
  });

  final String storySlug;
  final String? planSlug;
  final bool trip;

  /// Days a new plan starts with, such as the length of a trip just set up.
  final int initialDays;

  @override
  ConsumerState<PlanFormScreen> createState() => _PlanFormScreenState();
}

class _PlanFormScreenState extends ConsumerState<PlanFormScreen> {
  final _title = TextEditingController();
  final _summary = TextEditingController();
  final _price = TextEditingController(text: '99');
  final _days = <PlanDayDraft>[];
  String _cover = '';
  var _purchaseOnly = false;
  var _reservations = <Map<String, dynamic>>[];
  var _active = 0;
  var _filled = false;
  var _pending = false;
  var _error = '';

  bool get _editing => widget.planSlug != null;
  String get _noun => widget.trip ? 'itinerary' : 'plan';
  int get _activeIndex => _active.clamp(0, _days.length - 1);
  PlanDayDraft get _day => _days[_activeIndex];

  @override
  void dispose() {
    _title.dispose();
    _summary.dispose();
    _price.dispose();
    for (final d in _days) {
      d.dispose();
    }
    super.dispose();
  }

  void _prefill(Itinerary plan) {
    _title.text = plan.title;
    _summary.text = plan.summary;
    _cover = plan.coverUrl;
    _purchaseOnly = plan.purchaseOnly;
    _price.text = '${plan.priceInr}';
    _reservations = [
      for (final r in (plan.raw['reservations'] as List? ?? const []).whereType<Map>())
        r.cast<String, dynamic>(),
    ];
    for (final raw in (plan.raw['days'] as List? ?? const []).whereType<Map>()) {
      final day = raw.cast<String, dynamic>();
      final blocks = <PlanBlockDraft>[];
      for (final b in (day['blocks'] as List? ?? const []).whereType<Map>()) {
        final block = b.cast<String, dynamic>();
        if (block['kind'] == 'note') {
          blocks.add(PlanBlockDraft.note(block['body'] as String? ?? ''));
        } else if (block['kind'] == 'spot' || block['kind'] == 'stop') {
          blocks.add(PlanBlockDraft.stop(
            block['spotId'] as String? ?? '',
            commute: (block['commute'] as Map?)?.cast<String, dynamic>(),
          ));
        }
      }
      _days.add(PlanDayDraft(
        title: day['title'] as String? ?? '',
        brief: day['brief'] as String? ?? '',
        blocks: blocks,
      ));
    }
    if (_days.isEmpty) _days.add(PlanDayDraft());
  }

  List<Spot> _finds(Story story) => story.spots.where((s) => !s.archived).toList();

  Spot? _spot(Story story, String? id) =>
      id == null ? null : story.spots.where((s) => s.id == id).firstOrNull;

  /// Adds a find at [at], or at the end. With a stop before it, asks how to
  /// get there straight away, as on web.
  Future<void> _addStop(Story story, {int? at}) async {
    final picked = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _SpotPicker(spots: _finds(story)),
    );
    if (!mounted) return;
    if (picked == _SpotPicker.newFind) {
      // Everything typed so far stays on this page while the find is added.
      await context.push('${widget.trip ? '/plans' : '/studio'}/${widget.storySlug}/spots/new');
      return;
    }
    if (picked is! Spot) return;
    HapticFeedback.selectionClick();
    final day = _day;
    final index = (at ?? day.blocks.length).clamp(0, day.blocks.length);
    final before = [...day.blocks];
    final stop = PlanBlockDraft.stop(picked.id);
    setState(() {
      day.blocks.insert(index, stop);
      _estimateAgain(settleCommutesAfterReorder(before, day.blocks), day);
    });
    if (priorStopId(day.blocks, index) != null) await _editCommute(story, day, stop);
  }

  Future<void> _addNote({int? at, PlanBlockDraft? editing}) async {
    final text = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _NoteSheet(
        initial: editing?.note ?? '',
        atEnd: editing == null && (at == null || at >= _day.blocks.length),
        editing: editing != null,
      ),
    );
    if (text == null || !mounted) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (editing != null) {
        editing.note = text;
      } else {
        final day = _day;
        day.blocks.insert((at ?? day.blocks.length).clamp(0, day.blocks.length), PlanBlockDraft.note(text));
      }
    });
  }

  Future<void> _editCommute(Story story, PlanDayDraft day, PlanBlockDraft stop) async {
    final index = day.blocks.indexOf(stop);
    if (index < 0) return;
    final result = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => CommuteSheet(
        initial: stop.commute,
        from: _spot(story, priorStopId(day.blocks, index)),
        to: _spot(story, stop.spotId),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      if (result == CommuteSheet.remove) {
        stop.commute = null;
      } else if (result is Map<String, dynamic>) {
        stop.commute = result;
      }
    });
  }

  Future<void> _removeBlock(PlanDayDraft day, PlanBlockDraft block) async {
    final kind = block.isNote ? 'note' : 'find';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove this $kind?'),
        content: const Text('It will leave this day\'s schedule. You can add it again later if you need it.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      final before = [...day.blocks];
      if (!day.blocks.remove(block)) return;
      _estimateAgain(settleCommutesAfterReorder(before, day.blocks), day);
    });
  }

  void _reorder(PlanDayDraft day, int from, int to) {
    if (to > from) to--;
    if (from == to) return;
    final before = [...day.blocks];
    day.blocks.insert(to, day.blocks.removeAt(from));
    HapticFeedback.selectionClick();
    setState(() => _estimateAgain(settleCommutesAfterReorder(before, day.blocks), day));
  }

  /// Fetches Maps times for legs whose previous stop changed.
  void _estimateAgain(List<PlanBlockDraft> stale, PlanDayDraft day) {
    final story = ref.read(myStoryProvider(widget.storySlug)).value;
    if (story == null) return;
    for (final stop in stale) {
      final index = day.blocks.indexOf(stop);
      final from = _spot(story, priorStopId(day.blocks, index));
      final to = _spot(story, stop.spotId);
      final mode = stop.commute?['mode'] as String?;
      if (mode == null || !_pinned(from) || !_pinned(to)) continue;
      ref
          .read(mapsRepositoryProvider)
          .route([LatLng(from!.lat, from.lng), LatLng(to!.lat, to.lng)], mode: mode)
          .then((result) {
        if (!mounted || result.path.isEmpty || stop.commute?['mode'] != mode) return;
        final minutes = math.max(1, (result.durationSeconds / 60).round());
        setState(() {
          stop.commute = {
            ...?stop.commute,
            'minutes': minutes,
            'mapsMinutes': minutes,
            'mapsDistanceM': result.distanceM,
            'minutesSource': 'maps',
          };
        });
      }).catchError((Object _) {});
    }
  }

  void _addDay() {
    HapticFeedback.selectionClick();
    setState(() {
      _days.add(PlanDayDraft());
      _active = _days.length - 1;
    });
  }

  void _removeDay() {
    if (_days.length < 2) return;
    final removed = _activeIndex;
    setState(() {
      _days.removeAt(removed).dispose();
      _active = math.max(0, removed - 1);
      _reservations = shiftReservationsAfterRemovingDay(_reservations, removed, _days.length);
    });
  }

  /// The checks the web form makes before asking to save.
  String? _problem() {
    if (_title.text.trim().isEmpty) return 'Add a name';
    if (_summary.text.trim().length < 20) return 'About needs at least a sentence';
    for (var i = 0; i < _days.length; i++) {
      final title = _days[i].title.text.trim();
      if (title.isEmpty) {
        _active = i;
        return 'Day ${i + 1} needs a title';
      }
      if (title.length > dayTitleLimit) {
        _active = i;
        return 'A day title can be $dayTitleLimit characters';
      }
    }
    if (_days.every((d) => d.blocks.isEmpty) && _reservations.isEmpty) {
      return 'Add a note, find, or reservation suggestion';
    }
    return null;
  }

  Future<void> _save(Story story) async {
    final problem = _problem();
    if (problem != null) return _fail(problem);
    final days = <Map<String, dynamic>>[];
    for (var i = 0; i < _days.length; i++) {
      final day = _days[i];
      final blocks = <Map<String, dynamic>>[];
      for (var b = 0; b < day.blocks.length; b++) {
        final block = day.blocks[b];
        if (block.isNote) {
          blocks.add({'kind': 'note', 'body': block.note.trim()});
          continue;
        }
        final spot = _spot(story, block.spotId);
        if (spot == null) {
          _active = i;
          return _fail('Day ${i + 1} uses a find that no longer exists');
        }
        final leg = priorStopId(day.blocks, b) == null ? null : block.commute;
        blocks.add({
          'kind': 'spot',
          'spotId': spot.id,
          'body': spot.title,
          if (leg != null && leg['mode'] != null) 'commute': leg,
        });
      }
      final brief = day.brief.text.trim();
      days.add({
        'title': day.title.text.trim(),
        if (brief.isNotEmpty) 'brief': brief,
        'blocks': blocks,
      });
    }

    FocusScope.of(context).unfocus();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_editing ? 'Save $_noun?' : 'Create $_noun?'),
        content: Text(
          _editing
              ? 'This updates the $_noun with your current days, finds, and suggestions.'
              : widget.trip
                  ? 'This adds the itinerary to your trip with your current days, finds, and suggestions.'
                  : 'This publishes the plan to the story with your current days, finds, and suggestions.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(_editing ? 'Save' : 'Create'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _pending = true;
      _error = '';
    });
    final repo = ref.read(studioRepositoryProvider);
    try {
      final uploaded = _cover.isEmpty ? '' : await repo.upload(_cover);
      final body = <String, dynamic>{
        'title': _title.text.trim(),
        'summary': _summary.text.trim(),
        'coverUrl': uploaded.isEmpty ? mediaUrl(story.coverUrl) : uploaded,
        'days': days,
        'reservations': [
          for (final r in _reservations) normalizeReservation(r, _days.length, story.spots),
        ],
        'purchaseOnly': !widget.trip && _purchaseOnly,
        'priceInr': !widget.trip && _purchaseOnly
            ? (parsePositive(_price.text) ?? 99).clamp(1, 1000000)
            : 99,
      };
      var slug = widget.planSlug ?? '';
      if (_editing) {
        await repo.updateItinerary(story.slug, slug, body);
      } else {
        slug = StudioRepository.slugify(_title.text, 'plan');
        await repo.createItinerary(story.slug, {'slug': slug, ...body});
      }
      refreshStudio(ref);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      if (widget.trip && !_editing) {
        // As on web, a new itinerary opens to show what was made.
        context.pushReplacement('/plans/${story.slug}/itineraries/$slug');
      } else {
        context.pop();
      }
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not save the $_noun'));
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  void _fail(String message) {
    HapticFeedback.mediumImpact();
    setState(() => _error = message);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(myStoryProvider(widget.storySlug));
    final heading = _editing ? 'Edit $_noun' : 'New $_noun';
    final story = async.value;
    if (story == null) {
      return Scaffold(
        appBar: AppBar(title: Text(heading)),
        body: async.isLoading
            ? const ThLoading(rows: 3)
            : ThEmptyState(
                icon: Icons.search_off_rounded,
                title: 'Not found',
                message: widget.trip ? 'That trip is not in your plans.' : 'That story is not on your desk.',
              ),
      );
    }
    if (!_filled) {
      if (_editing) {
        final plan = story.itineraries.where((p) => p.slug == widget.planSlug).firstOrNull;
        if (plan == null) {
          return Scaffold(
            appBar: AppBar(title: Text(heading)),
            body: ThEmptyState(
              icon: Icons.search_off_rounded,
              title: 'Not found',
              message: widget.trip ? 'That itinerary is not in this trip.' : 'That plan is not in this story.',
            ),
          );
        }
        _prefill(plan);
      } else {
        for (var i = 0; i < widget.initialDays.clamp(1, 30); i++) {
          _days.add(PlanDayDraft());
        }
        if (widget.trip && story.title.isNotEmpty) _title.text = story.title;
      }
      _filled = true;
    }
    final day = _day;
    final active = _activeIndex;
    final today = [
      for (final r in _reservations)
        if (((r['fromDay'] as num?)?.toInt() ?? 0) <= active &&
            ((r['toDay'] as num?)?.toInt() ?? 0) >= active)
          r,
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(heading),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _pending ? null : () => _save(story),
              icon: const Icon(Icons.save_outlined, size: 18),
              label: Text(_editing ? 'Save' : 'Create'),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                Text(
                  widget.trip
                      ? 'Suggest stays, rentals, and flights for the trip, then line up each day\'s finds and how to move between them.'
                      : 'Suggest stays, rentals, and flights for viewers, then line up each day\'s finds and how to move between them.',
                  style: const TextStyle(color: ThColors.muted, height: 1.45),
                ),
                const SizedBox(height: 16),
                PhotoPickerTile(
                  label: widget.trip
                      ? 'Cover (optional, defaults to the trip cover)'
                      : 'Cover (optional, defaults to the story cover)',
                  dataUrl: _cover.startsWith('data:') ? _cover : '',
                  existingUrl: _cover.startsWith('data:') ? '' : mediaUrl(_cover),
                  height: 130,
                  onChanged: (v) => setState(() => _cover = v),
                ),
                if (!widget.trip) ...[
                  const SizedBox(height: 8),
                  PurchaseAccessFields(
                    purchaseOnly: _purchaseOnly,
                    price: _price,
                    onPurchaseOnlyChanged: (v) => setState(() => _purchaseOnly = v),
                  ),
                ],
                const SizedBox(height: 12),
                StepField(
                  controller: _title,
                  label: 'Name',
                  hint: 'Name of the route',
                  autofocus: false,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 12),
                StepField(
                  controller: _summary,
                  label: 'About it',
                  hint: 'Who this route is for, and the shape of the days',
                  autofocus: false,
                  maxLines: 4,
                  minLines: 3,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  textCapitalization: TextCapitalization.sentences,
                ),
                FormSection(
                  'Reservations',
                  hint: widget.trip ? 'Stays, rentals and flights for these days' : 'Suggest reservations for viewers',
                ),
                if (_reservations.isEmpty) ...[
                  const _EmptyNote('No suggestions yet. Add a stay, rental, or flight for this itinerary.'),
                  const SizedBox(height: 8),
                ],
                ReservationsEditor(
                  reservations: _reservations,
                  dayCount: _days.length,
                  spots: story.spots,
                  onChanged: (next) => setState(() => _reservations = next),
                ),
                const FormSection('Days'),
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _days.length + 1,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      if (i == _days.length) {
                        return ActionChip(
                          avatar: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Day'),
                          tooltip: 'Add a day',
                          onPressed: _addDay,
                        );
                      }
                      return ChoiceChip(
                        label: Text('Day ${i + 1}'),
                        selected: i == active,
                        onSelected: (_) => setState(() => _active = i),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 14),
                StepField(
                  key: ValueKey('day-title-${identityHashCode(day)}'),
                  controller: day.title,
                  label: 'Day title',
                  hint: 'Title of the day',
                  autofocus: false,
                  maxLength: dayTitleLimit,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 10),
                StepField(
                  key: ValueKey('day-brief-${identityHashCode(day)}'),
                  controller: day.brief,
                  label: 'Day brief',
                  hint: 'A short note for this day: pace, focus, what to expect',
                  autofocus: false,
                  maxLines: 3,
                  minLines: 2,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  textCapitalization: TextCapitalization.sentences,
                ),
                if (_days.length > 1)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: _removeDay,
                      style: TextButton.styleFrom(foregroundColor: ThColors.muted),
                      child: const Text('Remove this day'),
                    ),
                  ),
                if (today.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _OnThisDay(reservations: today),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    const Expanded(
                      child: Text('Schedule', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    ),
                    if (day.blocks.length > 1)
                      const Text('Hold the handle to reorder', style: TextStyle(color: ThColors.muted, fontSize: 12)),
                  ],
                ),
                const SizedBox(height: 10),
                if (day.blocks.isEmpty)
                  const _EmptyNote('Nothing on this day yet. Add a find or a note.')
                else
                  ReorderableListView.builder(
                    key: ValueKey('schedule-${identityHashCode(day)}'),
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    buildDefaultDragHandles: false,
                    itemCount: day.blocks.length,
                    proxyDecorator: (child, _, _) => Material(color: Colors.transparent, child: child),
                    onReorder: (from, to) => _reorder(day, from, to),
                    itemBuilder: (context, i) {
                      final block = day.blocks[i];
                      final bridge = !block.isNote && priorStopId(day.blocks, i) != null;
                      return Column(
                        key: ValueKey(block.id),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (bridge)
                            _Bridge(
                              commute: block.commute,
                              onCommute: () => _editCommute(story, day, block),
                              onText: () => _addNote(at: i),
                              onSpot: () => _addStop(story, at: i),
                            )
                          else if (i > 0)
                            _Bridge(
                              onText: () => _addNote(at: i),
                              onSpot: () => _addStop(story, at: i),
                            ),
                          _BlockCard(
                            block: block,
                            index: i,
                            spot: _spot(story, block.spotId),
                            onTap: block.isNote ? () => _addNote(editing: block) : null,
                            onRemove: () => _removeBlock(day, block),
                          ),
                        ],
                      );
                    },
                  ),
                const SizedBox(height: 16),
                const Text('Add an item to the day\'s schedule', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                        onPressed: () => _addNote(),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Text'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                        onPressed: () => _addStop(story),
                        icon: const Icon(Icons.terrain_outlined, size: 18),
                        label: const Text('Add a spot'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SaveBar(
            label: _editing ? 'Save $_noun' : 'Create $_noun',
            pendingLabel: 'Saving',
            pending: _pending,
            onPressed: () => _save(story),
            error: _error,
          ),
        ],
      ),
    );
  }
}

class _EmptyNote extends StatelessWidget {
  const _EmptyNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      decoration: BoxDecoration(color: ThColors.card, borderRadius: BorderRadius.circular(18)),
      child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: ThColors.muted)),
    );
  }
}

class _OnThisDay extends StatelessWidget {
  const _OnThisDay({required this.reservations});

  final List<Map<String, dynamic>> reservations;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: ThColors.card, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ON THIS DAY',
            style: TextStyle(color: ThColors.muted, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.6),
          ),
          for (final r in reservations)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${r['title'] ?? 'Suggestion'}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    TextSpan(
                      text: ' · suggested ${r['type'] ?? 'stay'}'
                          '${r['fromDay'] != r['toDay'] ? ' · Day ${((r['fromDay'] as num?) ?? 0) + 1} to ${((r['toDay'] as num?) ?? 0) + 1}' : ''}',
                      style: const TextStyle(color: ThColors.muted),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The line between two schedule rows: how to get there (for a stop after
/// another stop) and "Add item here?".
class _Bridge extends StatelessWidget {
  const _Bridge({this.commute, this.onCommute, required this.onText, required this.onSpot});

  final Map<String, dynamic>? commute;
  final VoidCallback? onCommute;
  final VoidCallback onText;
  final VoidCallback onSpot;

  @override
  Widget build(BuildContext context) {
    final leg = commute;
    final maps = leg?['minutesSource'] == 'maps' || leg?['minutesSource'] == 'maps_overridden';
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 0, 8),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 1, color: ThColors.border),
            const SizedBox(width: 14),
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (onCommute != null)
                    ActionChip(
                      avatar: Icon(
                        leg == null ? Icons.route_outlined : (_modeIcons[leg['mode']] ?? Icons.route_outlined),
                        size: 16,
                      ),
                      label: Text(
                        leg == null || leg['mode'] == null
                            ? 'How do you get there?'
                            : maps
                                ? '${commuteSummary(leg)} · Maps'
                                : commuteSummary(leg),
                      ),
                      onPressed: onCommute,
                    ),
                  PopupMenuButton<String>(
                    tooltip: 'Add item here',
                    onSelected: (value) => value == 'text' ? onText() : onSpot(),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'text', child: Text('Text')),
                      PopupMenuItem(value: 'spot', child: Text('Spot')),
                    ],
                    child: const Chip(
                      avatar: Icon(Icons.add_rounded, size: 16),
                      label: Text('Add item here?'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BlockCard extends StatelessWidget {
  const _BlockCard({
    required this.block,
    required this.index,
    required this.spot,
    required this.onRemove,
    this.onTap,
  });

  final PlanBlockDraft block;
  final int index;
  final Spot? spot;
  final VoidCallback onRemove;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final find = spot;
    final meta = find == null
        ? ''
        : [
            _typeLabel(find.type),
            if (find.avgMinutes > 0) formatDuration(find.avgMinutes, type: find.type),
            if (find.avgCostThb > 0) formatInr(find.avgCostThb),
          ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: ThColors.card,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ReorderableDragStartListener(
                  index: index,
                  child: const Padding(
                    padding: EdgeInsets.fromLTRB(2, 14, 6, 14),
                    child: Icon(Icons.drag_indicator_rounded, color: ThColors.muted, semanticLabel: 'Drag to reorder'),
                  ),
                ),
                if (!block.isNote) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 64,
                      height: 64,
                      child: find == null || find.images.isEmpty
                          ? Container(
                              color: ThColors.background,
                              alignment: Alignment.center,
                              child: const Text('FIND', style: TextStyle(fontSize: 10, color: ThColors.muted)),
                            )
                          : CachedNetworkImage(
                              imageUrl: mediaUrl(find.images.first),
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) => Container(color: ThColors.border),
                            ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          block.isNote ? 'TEXT' : 'FIND',
                          style: const TextStyle(
                            color: ThColors.muted,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 2),
                        if (block.isNote)
                          Text(block.note, style: const TextStyle(height: 1.35))
                        else ...[
                          Text(find?.title ?? 'Find removed', style: const TextStyle(fontWeight: FontWeight.w600)),
                          if (meta.isNotEmpty) Text(meta, style: const TextStyle(color: ThColors.muted, fontSize: 13)),
                        ],
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: block.isNote ? 'Remove note' : 'Remove find',
                  onPressed: onRemove,
                  icon: const Icon(Icons.delete_outline_rounded, size: 20, color: ThColors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _typeLabel(String type) {
  final words = type.replaceAll('_', ' ').trim();
  if (words.isEmpty) return 'Find';
  return words[0].toUpperCase() + words.substring(1);
}

/// "Add a note": at least a sentence, as on web.
class _NoteSheet extends StatefulWidget {
  const _NoteSheet({required this.initial, required this.atEnd, required this.editing});

  final String initial;
  final bool atEnd;
  final bool editing;

  @override
  State<_NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<_NoteSheet> {
  late final _text = TextEditingController(text: widget.initial);
  var _error = '';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _commit() {
    final text = _text.text.trim();
    if (text.length < 8) {
      setState(() => _error = 'Write a bit more for the note');
      return;
    }
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.editing ? 'Edit note' : 'Add a note',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            widget.editing
                ? 'Changes this note in the day'
                : widget.atEnd
                    ? 'Adds to the end of this day'
                    : 'Inserts into this spot in the day',
            style: const TextStyle(color: ThColors.muted),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _text,
            autofocus: true,
            minLines: 4,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) {
              if (_error.isNotEmpty) setState(() => _error = '');
            },
            decoration: const InputDecoration(hintText: 'A note for this part of the day'),
          ),
          if (_error.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(_error, style: const TextStyle(color: ThColors.primary)),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _commit,
                  child: Text(widget.editing ? 'Save note' : 'Add note'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "Getting there" between two finds, as on web: pick a mode, and the time
/// comes from Maps when both finds are pinned. Pops the new leg, or
/// [remove] to take the leg off.
class CommuteSheet extends ConsumerStatefulWidget {
  const CommuteSheet({super.key, this.initial, this.from, this.to});

  static const remove = 'remove-commute';

  final Map<String, dynamic>? initial;
  final Spot? from;
  final Spot? to;

  @override
  ConsumerState<CommuteSheet> createState() => _CommuteSheetState();
}

class _CommuteSheetState extends ConsumerState<CommuteSheet> {
  late Map<String, dynamic> _leg = {...?widget.initial, 'mode': widget.initial?['mode'] ?? 'cab'};
  late final _minutes = TextEditingController(text: (_leg['minutes'] as num?)?.toInt().toString() ?? '');
  late final _cost = TextEditingController(text: (_leg['costThb'] as num?)?.toInt().toString() ?? '');
  late final _notes = TextEditingController(text: _leg['notes'] as String? ?? '');
  var _busy = false;
  var _mapsError = '';

  bool get _canEstimate => _leg['mode'] != 'flight' && _pinned(widget.from) && _pinned(widget.to);

  @override
  void initState() {
    super.initState();
    if (_canEstimate && _leg['minutes'] == null && _leg['mapsMinutes'] == null) {
      Future.microtask(_estimate);
    }
  }

  @override
  void dispose() {
    _minutes.dispose();
    _cost.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _estimate() async {
    final mode = _leg['mode'] as String;
    if (!_canEstimate) {
      setState(() => _mapsError = 'Both finds need a map place to estimate.');
      return;
    }
    setState(() {
      _busy = true;
      _mapsError = '';
    });
    var error = '';
    try {
      final result = await ref.read(mapsRepositoryProvider).route(
        [LatLng(widget.from!.lat, widget.from!.lng), LatLng(widget.to!.lat, widget.to!.lng)],
        mode: mode,
      );
      if (!mounted || _leg['mode'] != mode) return;
      if (result.path.isEmpty) {
        error = mode == 'public' ? 'No public route found. Enter time yourself.' : 'Could not estimate. Enter time yourself.';
      } else {
        final minutes = math.max(1, (result.durationSeconds / 60).round());
        _leg = {
          ..._leg,
          'minutes': minutes,
          'mapsMinutes': minutes,
          'mapsDistanceM': result.distanceM,
          'minutesSource': 'maps',
        };
        _minutes.text = '$minutes';
      }
    } catch (e) {
      error = apiErrorMessage(e, 'Could not estimate. Enter time yourself.');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _mapsError = error;
        });
      }
    }
  }

  void _pickMode(String mode) {
    setState(() => _leg = {..._leg, 'mode': mode});
    if (mode != 'flight' && _canEstimate) _estimate();
  }

  void _save() {
    final minutes = int.tryParse(_minutes.text.trim());
    final stored = (_leg['minutes'] as num?)?.toInt();
    final hasMaps = _leg['mapsMinutes'] is num;
    var source = _leg['minutesSource'] as String?;
    if (minutes != stored) {
      source = minutes == null ? (hasMaps ? 'maps' : null) : (hasMaps ? 'maps_overridden' : 'manual');
    }
    final notes = _notes.text.trim();
    Navigator.pop(
      context,
      <String, dynamic>{
        ..._leg,
        'minutes': minutes,
        'costThb': int.tryParse(_cost.text.trim()),
        'notes': notes.isEmpty ? null : notes,
        'minutesSource': source,
      }..removeWhere((_, v) => v == null),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mode = _leg['mode'] as String;
    final mapsMinutes = (_leg['mapsMinutes'] as num?)?.toInt();
    final distance = (_leg['mapsDistanceM'] as num?)?.toInt() ?? 0;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Getting there', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            '${widget.from?.title ?? 'Previous stop'} → ${widget.to?.title ?? 'This stop'}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: ThColors.muted),
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.9,
            children: [
              for (final entry in commuteModes.entries)
                _ModeTile(
                  label: entry.value,
                  icon: _modeIcons[entry.key]!,
                  selected: mode == entry.key,
                  onTap: () => _pickMode(entry.key),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _minutes,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: 'Est. time (min)',
                    hintText: '25',
                    helperText: _leg['minutesSource'] == 'maps' ? 'From Maps' : null,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _cost,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Est. cost (₹)', hintText: 'Amount'),
                ),
              ),
            ],
          ),
          if (mapsMinutes != null) ...[
            const SizedBox(height: 6),
            Text(
              [
                'Google · ${formatDuration(mapsMinutes)}',
                if (distance > 0) _distance(distance),
                if (_leg['minutesSource'] == 'maps_overridden') 'you edited time',
              ].join(' · '),
              style: const TextStyle(color: ThColors.muted, fontSize: 12),
            ),
          ],
          if (mode != 'flight')
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: !_canEstimate || _busy ? null : _estimate,
                icon: _busy
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.near_me_outlined, size: 18),
                label: Text(_canEstimate ? 'Refresh from Maps' : 'Needs map places on both finds'),
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'For flights, add a reservation suggestion on the itinerary instead.',
                style: TextStyle(color: ThColors.muted, fontSize: 12),
              ),
            ),
          if (_mapsError.isNotEmpty)
            Text(_mapsError, style: const TextStyle(color: ThColors.primary, fontSize: 12)),
          const SizedBox(height: 8),
          TextField(
            controller: _notes,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Notes', hintText: 'Meet at the cab stand, buy metro tickets'),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
              if (widget.initial?['mode'] != null)
                TextButton(
                  onPressed: () => Navigator.pop(context, CommuteSheet.remove),
                  style: TextButton.styleFrom(foregroundColor: ThColors.muted),
                  child: const Text('Remove'),
                ),
              const Spacer(),
              FilledButton(onPressed: _save, child: const Text('Save commute')),
            ],
          ),
        ],
      ),
    );
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({required this.label, required this.icon, required this.selected, required this.onTap});

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? ThColors.background : ThColors.foreground;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? ThColors.foreground : ThColors.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(height: 4),
              Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SpotPicker extends StatelessWidget {
  const _SpotPicker({required this.spots});

  /// Returned when the person wants to add a new find.
  static const newFind = 'new-find';

  final List<Spot> spots;

  @override
  Widget build(BuildContext context) {
    final addNew = Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: OutlinedButton.icon(
        onPressed: () => Navigator.of(context).pop(newFind),
        icon: const Icon(Icons.add_location_alt_outlined),
        label: const Text('Add a new find'),
      ),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
      child: spots.isEmpty
          ? Padding(
              padding: const EdgeInsets.fromLTRB(32, 16, 32, 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('No finds yet. Add a place, then put it on a day.', textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  addNew,
                ],
              ),
            )
          : ListView.builder(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.paddingOf(context).bottom),
              itemCount: spots.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) return addNew;
                final spot = spots[index - 1];
                return ListTile(
                  onTap: () => Navigator.of(context).pop(spot),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 52,
                      height: 52,
                      child: spot.images.isEmpty
                          ? Container(color: ThColors.border)
                          : CachedNetworkImage(imageUrl: mediaUrl(spot.images.first), fit: BoxFit.cover),
                    ),
                  ),
                  title: Text(spot.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(_typeLabel(spot.type), style: const TextStyle(color: ThColors.muted)),
                  trailing: const Icon(Icons.add_circle_outline_rounded, color: ThColors.primary),
                );
              },
            ),
    );
  }
}
