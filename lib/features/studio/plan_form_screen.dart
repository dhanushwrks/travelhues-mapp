import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../shared/models/story.dart';
import '../../shared/widgets/motion.dart';
import '../onboarding/onboarding_kit.dart';
import 'commute_estimate.dart';
import 'plan_reservations.dart';
import 'studio_kit.dart';
import 'studio_providers.dart';
import 'studio_repository.dart';

const _modes = <String, String>{
  'walk': 'Walk',
  'cycle': 'Cycle',
  'cab': 'Cab',
  'public': 'Transit',
  'self_drive': 'Drive',
  'flight': 'Flight',
};

/// A find with no pin is stored at 0, 0.
bool _pinned(double lat, double lng) => lat.abs() > 0.0001 || lng.abs() > 0.0001;

var _nextId = 0;

class _Block {
  _Block.note(String text)
      : id = _nextId++,
        spotId = null,
        note = TextEditingController(text: text),
        minutes = TextEditingController(),
        cost = TextEditingController(),
        commuteNotes = TextEditingController();

  _Block.stop(this.spotId, {Map<String, dynamic>? commute})
      : id = _nextId++,
        note = null,
        commute = commute == null ? null : {...commute},
        minutes = TextEditingController(
          text: (commute?['minutes'] as num?)?.toInt().toString() ?? '',
        ),
        cost = TextEditingController(
          text: (commute?['costThb'] as num?)?.toInt().toString() ?? '',
        ),
        commuteNotes = TextEditingController(text: commute?['notes'] as String? ?? '');

  final int id;
  final String? spotId;
  final TextEditingController? note;
  final TextEditingController minutes;
  final TextEditingController cost;
  final TextEditingController commuteNotes;

  /// Kept whole so fields this form does not edit (cost, notes, maps data)
  /// survive a save.
  Map<String, dynamic>? commute;

  bool get isNote => note != null;

  /// Takes a Maps estimate as this leg's time.
  void applyEstimate(int estimate, int distanceM) {
    commute = {
      ...?commute,
      'minutes': estimate,
      'mapsMinutes': estimate,
      'mapsDistanceM': distanceM,
      'minutesSource': 'maps',
    };
    minutes.text = '$estimate';
  }

  void dispose() {
    note?.dispose();
    minutes.dispose();
    cost.dispose();
    commuteNotes.dispose();
  }

  /// The leg to save: this form's fields over the stored one, so maps data
  /// survives. Editing minutes over a maps estimate marks it overridden.
  Map<String, dynamic>? commuteForSave() {
    final leg = commute;
    if (leg == null || leg['mode'] == null) return null;
    final minutesValue = int.tryParse(minutes.text.trim());
    final stored = (leg['minutes'] as num?)?.toInt();
    final hasMaps = leg['mapsMinutes'] is num;
    var source = leg['minutesSource'] as String?;
    if (minutesValue != stored) {
      source = minutesValue == null
          ? (hasMaps ? 'maps' : null)
          : (hasMaps ? 'maps_overridden' : 'manual');
    }
    final notesText = commuteNotes.text.trim();
    return {
      ...leg,
      'minutes': minutesValue,
      'costThb': int.tryParse(cost.text.trim()),
      'notes': notesText.isEmpty ? null : notesText,
      'minutesSource': source,
    }..removeWhere((_, v) => v == null);
  }
}

class _Day {
  _Day({String title = '', String brief = '', List<_Block>? blocks})
      : title = TextEditingController(text: title),
        brief = TextEditingController(text: brief),
        blocks = blocks ?? [];

  final TextEditingController title;
  final TextEditingController brief;
  final List<_Block> blocks;

  void dispose() {
    title.dispose();
    brief.dispose();
    for (final b in blocks) {
      b.dispose();
    }
  }
}

/// Builds or edits a day-by-day plan from a story's finds.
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
  final _days = <_Day>[];
  String _cover = '';
  var _purchaseOnly = false;
  var _reservations = <Map<String, dynamic>>[];
  var _filled = false;
  var _pending = false;
  var _error = '';

  bool get _editing => widget.planSlug != null;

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
      final blocks = <_Block>[];
      for (final b in (day['blocks'] as List? ?? const []).whereType<Map>()) {
        final block = b.cast<String, dynamic>();
        if (block['kind'] == 'note') {
          blocks.add(_Block.note(block['body'] as String? ?? ''));
        } else if (block['kind'] == 'spot') {
          blocks.add(
            _Block.stop(
              block['spotId'] as String? ?? '',
              commute: (block['commute'] as Map?)?.cast<String, dynamic>(),
            ),
          );
        }
      }
      _days.add(_Day(
        title: day['title'] as String? ?? '',
        brief: day['brief'] as String? ?? '',
        blocks: blocks,
      ));
    }
  }

  Future<void> _addStop(_Day day, Story story) async {
    final picked = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _SpotPicker(spots: story.spots.where((s) => !s.archived).toList()),
    );
    if (!mounted) return;
    if (picked is Spot) {
      HapticFeedback.selectionClick();
      setState(() => day.blocks.add(_Block.stop(picked.id)));
    } else if (picked == _SpotPicker.newFind) {
      // Same as the web builder: add a find without leaving the plan. It is
      // in the list the next time a stop is added.
      await context.push('${widget.trip ? '/plans' : '/studio'}/${widget.storySlug}/spots/new');
    }
  }

  Future<void> _save(Story story) async {
    if (_title.text.trim().isEmpty) return _fail('Give the plan a title');
    if (_summary.text.trim().isEmpty) return _fail('Add a short summary');
    if (_days.isEmpty) return _fail('Add at least one day');
    final days = <Map<String, dynamic>>[];
    for (var i = 0; i < _days.length; i++) {
      final day = _days[i];
      final blocks = <Map<String, dynamic>>[];
      for (final block in day.blocks) {
        if (block.isNote) {
          final text = block.note!.text.trim();
          if (text.isEmpty) return _fail('Day ${i + 1} has an empty note');
          blocks.add({'kind': 'note', 'body': text});
        } else {
          final spot = story.spots.where((s) => s.id == block.spotId).firstOrNull;
          if (spot == null) return _fail('Day ${i + 1} uses a find that no longer exists');
          final commute = block.commuteForSave();
          blocks.add({
            'kind': 'spot',
            'spotId': spot.id,
            'body': spot.title,
            'commute': ?commute,
          });
        }
      }
      final brief = day.brief.text.trim();
      days.add({
        'title': day.title.text.trim().isEmpty ? 'Day ${i + 1}' : day.title.text.trim(),
        if (brief.isNotEmpty) 'brief': brief,
        'blocks': blocks,
      });
    }

    FocusScope.of(context).unfocus();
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
        // Trip plans keep the suggestions they were cloned with; trip-level
        // bookings live under /plans/:slug/reservations instead.
        'reservations': widget.trip
            ? _reservations
            : [for (final r in _reservations) normalizeReservation(r, _days.length, story.spots)],
        'purchaseOnly': !widget.trip && _purchaseOnly,
        'priceInr': _purchaseOnly ? (parsePositive(_price.text) ?? 99).clamp(1, 1000000) : 99,
      };
      if (_editing) {
        await repo.updateItinerary(story.slug, widget.planSlug!, body);
      } else {
        await repo.createItinerary(
          story.slug,
          {'slug': StudioRepository.slugify(_title.text, 'plan'), ...body},
        );
      }
      refreshStudio(ref);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      context.pop();
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e, 'Could not save the plan'));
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
    final noun = widget.trip ? 'itinerary' : 'plan';
    final title = _editing ? 'Edit $noun' : 'New $noun';
    final story = async.value;
    if (story == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: async.isLoading
            ? const ThLoading(rows: 3)
            : const ThEmptyState(
                icon: Icons.search_off_rounded,
                title: 'Not found',
                message: 'That story is not on your desk.',
              ),
      );
    }
    if (!_filled) {
      if (_editing) {
        final plan = story.itineraries.where((p) => p.slug == widget.planSlug).firstOrNull;
        if (plan == null) {
          return Scaffold(
            appBar: AppBar(title: Text(title)),
            body: ThEmptyState(
              icon: Icons.search_off_rounded,
              title: 'Not found',
              message: 'That $noun is not in this story.',
            ),
          );
        }
        _prefill(plan);
      } else {
        for (var i = 0; i < widget.initialDays.clamp(1, 30); i++) {
          _days.add(_Day());
        }
        if (widget.trip && story.title.isNotEmpty) _title.text = story.title;
      }
      _filled = true;
    }

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                StepField(
                  controller: _title,
                  label: 'Title',
                  hint: 'Three days, slow and warm',
                  autofocus: false,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 12),
                StepField(
                  controller: _summary,
                  label: 'Summary',
                  autofocus: false,
                  maxLines: 4,
                  minLines: 2,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 16),
                PhotoPickerTile(
                  label: 'Cover (optional, defaults to the story cover)',
                  dataUrl: _cover.startsWith('data:') ? _cover : '',
                  existingUrl: _cover.startsWith('data:') ? '' : mediaUrl(_cover),
                  height: 130,
                  onChanged: (v) => setState(() => _cover = v),
                ),
                const FormSection('Days', hint: 'Add stops from your finds, drag to reorder.'),
                for (var i = 0; i < _days.length; i++)
                  FadeSlideIn(
                    key: ValueKey(_days[i]),
                    child: _DayCard(
                      index: i,
                      day: _days[i],
                      story: story,
                      canRemove: _days.length > 1,
                      onRemove: () => setState(() => _days.removeAt(i).dispose()),
                      onAddStop: () => _addStop(_days[i], story),
                      onAddNote: () => setState(() => _days[i].blocks.add(_Block.note(''))),
                      onChanged: () => setState(() {}),
                    ),
                  ),
                const SizedBox(height: 4),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _days.add(_Day())),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add a day'),
                ),
                if (!widget.trip) ...[
                  const FormSection(
                    'Reservations',
                    hint: 'Suggest stays, rentals, flights and experiences. Viewers see them on the days you pick.',
                  ),
                  ReservationsEditor(
                    reservations: _reservations,
                    dayCount: _days.length,
                    spots: story.spots,
                    onChanged: (next) => setState(() => _reservations = next),
                  ),
                  const FormSection('Access'),
                  PurchaseAccessFields(
                    purchaseOnly: _purchaseOnly,
                    price: _price,
                    onPurchaseOnlyChanged: (v) => setState(() => _purchaseOnly = v),
                  ),
                ],
              ],
            ),
          ),
          SaveBar(
            label: _editing ? 'Save $noun' : 'Create $noun',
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

class _DayCard extends StatelessWidget {
  const _DayCard({
    required this.index,
    required this.day,
    required this.story,
    required this.canRemove,
    required this.onRemove,
    required this.onAddStop,
    required this.onAddNote,
    required this.onChanged,
  });

  final int index;
  final _Day day;
  final Story story;
  final bool canRemove;
  final VoidCallback onRemove;
  final VoidCallback onAddStop;
  final VoidCallback onAddNote;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: ThColors.card,
        borderRadius: BorderRadius.circular(24),
        boxShadow: ThShadows.soft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: ThColors.primary, shape: BoxShape.circle),
                child: Text('${index + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Day ${index + 1}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              ),
              if (canRemove)
                IconButton(
                  tooltip: 'Remove day',
                  onPressed: onRemove,
                  icon: const Icon(Icons.delete_outline_rounded, color: ThColors.muted),
                ),
            ],
          ),
          const SizedBox(height: 8),
          StepField(
            controller: day.title,
            label: 'Day title',
            hint: 'Day ${index + 1}',
            autofocus: false,
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 10),
          StepField(
            controller: day.brief,
            label: 'Brief (optional)',
            autofocus: false,
            maxLines: 3,
            minLines: 1,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 10),
          if (day.blocks.isNotEmpty)
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: day.blocks.length,
              proxyDecorator: (child, _, _) => Material(color: Colors.transparent, child: child),
              onReorder: (from, to) {
                if (to > from) to--;
                day.blocks.insert(to, day.blocks.removeAt(from));
                HapticFeedback.selectionClick();
                onChanged();
              },
              itemBuilder: (context, i) {
                final block = day.blocks[i];
                return Padding(
                  key: ValueKey(block.id),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _BlockTile(
                    block: block,
                    index: i,
                    story: story,
                    fromSpotId: day.blocks.take(i).where((b) => !b.isNote).lastOrNull?.spotId,
                    onRemove: () {
                      day.blocks.removeAt(i).dispose();
                      onChanged();
                    },
                    onChanged: onChanged,
                  ),
                );
              },
            ),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                  onPressed: onAddStop,
                  icon: const Icon(Icons.place_outlined, size: 18),
                  label: const Text('Add a stop'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                  onPressed: onAddNote,
                  icon: const Icon(Icons.notes_rounded, size: 18),
                  label: const Text('Add a note'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BlockTile extends StatelessWidget {
  const _BlockTile({
    required this.block,
    required this.index,
    required this.story,
    required this.fromSpotId,
    required this.onRemove,
    required this.onChanged,
  });

  /// The stop before this one on the same day, where the leg starts.
  final String? fromSpotId;
  final _Block block;
  final int index;
  final Story story;
  final VoidCallback onRemove;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final handle = ReorderableDragStartListener(
      index: index,
      child: const Padding(
        padding: EdgeInsets.all(6),
        child: Icon(Icons.drag_indicator_rounded, color: ThColors.muted),
      ),
    );

    if (block.isNote) {
      return Container(
        padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
        decoration: BoxDecoration(
          color: ThColors.background,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.only(top: 6), child: handle),
            Expanded(
              child: TextField(
                controller: block.note,
                maxLines: null,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'A note for this part of the day',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Remove note',
              onPressed: onRemove,
              icon: const Icon(Icons.close_rounded, size: 20, color: ThColors.muted),
            ),
          ],
        ),
      );
    }

    final spot = story.spots.where((s) => s.id == block.spotId).firstOrNull;
    final mode = block.commute?['mode'] as String?;
    final from = story.spots.where((s) => s.id == fromSpotId).firstOrNull;
    final canEstimate = mode != null &&
        mode != 'flight' &&
        spot != null &&
        _pinned(spot.lat, spot.lng) &&
        from != null &&
        _pinned(from.lat, from.lng);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
      decoration: BoxDecoration(
        color: ThColors.background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              handle,
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: spot == null || spot.images.isEmpty
                      ? Container(color: ThColors.border, child: const Icon(Icons.place_outlined, size: 20))
                      : CachedNetworkImage(imageUrl: mediaUrl(spot.images.first), fit: BoxFit.cover),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  spot?.title ?? 'Missing find',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: 'Remove stop',
                onPressed: onRemove,
                icon: const Icon(Icons.close_rounded, size: 20, color: ThColors.muted),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 8, top: 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Getting here', style: TextStyle(color: ThColors.muted, fontSize: 12)),
                for (final entry in _modes.entries)
                  ChoiceChip(
                    label: Text(entry.value, style: const TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                    selected: mode == entry.key,
                    onSelected: (on) {
                      block.commute = on ? {...?block.commute, 'mode': entry.key} : null;
                      if (!on) {
                        block.minutes.clear();
                        block.cost.clear();
                        block.commuteNotes.clear();
                      }
                      onChanged();
                    },
                  ),
              ],
            ),
          ),
          if (mode != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: block.minutes,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: const InputDecoration(labelText: 'Minutes', hintText: '25', isDense: true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: block.cost,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: const InputDecoration(
                            labelText: 'Est. cost (₹)',
                            hintText: 'Amount',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (canEstimate)
                    CommuteEstimateButton(
                      from: LatLng(from.lat, from.lng),
                      to: LatLng(spot.lat, spot.lng),
                      mode: mode,
                      onEstimate: (minutes, distanceM) {
                        block.applyEstimate(minutes, distanceM);
                        onChanged();
                      },
                    ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: block.commuteNotes,
                    maxLines: 2,
                    minLines: 1,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'How to get there (optional)',
                      hintText: 'Meet at the bus stand, buy tickets at the counter',
                      isDense: true,
                    ),
                  ),
                  if (block.commute?['minutesSource'] == 'maps' ||
                      block.commute?['minutesSource'] == 'maps_overridden')
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        block.commute?['minutesSource'] == 'maps'
                            ? 'Time from Maps'
                            : 'Maps estimate · you edited the time',
                        style: const TextStyle(color: ThColors.muted, fontSize: 11),
                      ),
                    ),
                ],
              ),
            ),
        ],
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
                  const Text(
                    'No finds yet. Add a place, then put it on a day.',
                    textAlign: TextAlign.center,
                  ),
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
                final i = index - 1;
                final spot = spots[i];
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
                  subtitle: Text(spot.type, style: const TextStyle(color: ThColors.muted)),
                  trailing: const Icon(Icons.add_circle_outline_rounded, color: ThColors.primary),
                );
              },
            ),
    );
  }
}
