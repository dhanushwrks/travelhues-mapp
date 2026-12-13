import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/models/story.dart';
import '../onboarding/onboarding_kit.dart';
import 'studio_kit.dart';

/// Reservation types a plan can suggest (travelhues-api `ReservationType`).
const reservationTypes = <String, String>{
  'stay': 'Stay',
  'rental': 'Rental',
  'flight': 'Flight',
  'experience': 'Experience',
};

const rentalKinds = <String, String>{
  'car': 'Car',
  'bike': 'Bike',
  'scooter': 'Scooter',
};

const timesOfDay = ['Morning', 'Afternoon', 'Evening'];

IconData reservationIcon(String type) => switch (type) {
  'stay' => Icons.hotel_outlined,
  'rental' => Icons.two_wheeler_outlined,
  'flight' => Icons.flight_outlined,
  _ => Icons.local_activity_outlined,
};

/// Finds a reservation of [type] may link to.
List<Spot> reservationFindOptions(String type, List<Spot> spots) {
  final live = spots.where((s) => !s.archived);
  return switch (type) {
    'stay' => live.where((s) => s.type == 'stay').toList(),
    'rental' => live.where((s) => s.type == 'rental').toList(),
    'experience' =>
      live
          .where((s) => s.type == 'activity' || s.type == 'sightseeing')
          .toList(),
    _ => const <Spot>[],
  };
}

/// Checks a draft the way the web composer does. Returns a message, or null.
String? reservationProblem(Map<String, dynamic> draft, List<Spot> spots) {
  final type = draft['type'] as String? ?? 'stay';
  final title = (draft['title'] as String? ?? '').trim();
  final spotId = draft['spotId'] as String? ?? '';
  final linked = spots.where((s) => s.id == spotId).firstOrNull;
  if (type == 'flight') {
    if (title.isEmpty) return 'Add a title';
  } else if (title.isEmpty && linked == null) {
    return 'Add a title or link a find';
  }
  if ((type == 'stay' || type == 'rental') && linked == null) {
    return type == 'stay' ? 'Link a stay find' : 'Link a rental find';
  }
  final link = (draft['link'] as String? ?? '').trim();
  if (link.isNotEmpty && webAddress(link).isEmpty) {
    return 'The booking link does not look right';
  }
  return null;
}

/// Cleans a draft for the API: day range clamped to [dayCount], empty
/// fields dropped, and fields that do not belong to the type removed.
Map<String, dynamic> normalizeReservation(
  Map<String, dynamic> draft,
  int dayCount,
  List<Spot> spots,
) {
  final type = draft['type'] as String? ?? 'stay';
  final last = dayCount <= 0 ? 0 : dayCount - 1;
  final from = ((draft['fromDay'] as num?)?.toInt() ?? 0).clamp(0, last);
  final singleDay = type == 'flight' || type == 'experience';
  final to = singleDay
      ? from
      : ((draft['toDay'] as num?)?.toInt() ?? from).clamp(from, last);
  final spotId = draft['spotId'] as String? ?? '';
  final linked = spots.where((s) => s.id == spotId).firstOrNull;
  final title = (draft['title'] as String? ?? '').trim();
  String? text(String key) {
    final value = (draft[key] as String? ?? '').trim();
    return value.isEmpty ? null : value;
  }

  final link = text('link');
  final out = <String, dynamic>{
    'id': draft['id'],
    'type': type,
    'title': title.isNotEmpty ? title : (linked?.title ?? 'Suggestion'),
    'fromDay': from,
    'toDay': to,
    'spotId': type == 'flight' ? null : linked?.id,
    'rentalKind': type == 'rental' ? text('rentalKind') : null,
    'estCostThb': (draft['estCostThb'] as num?)?.toInt(),
    'link': link == null ? null : webAddress(link),
    'notes': text('notes'),
    'timeOfDay': singleDay ? text('timeOfDay') : null,
    'airline': type == 'flight' ? text('airline') : null,
    'flightNumber': type == 'flight' ? text('flightNumber') : null,
    'fromPlace': type == 'flight' ? text('fromPlace') : null,
    'toPlace': type == 'flight' ? text('toPlace') : null,
  };
  out.removeWhere((_, v) => v == null);
  return out;
}

/// One line under a reservation's title, e.g. "Days 1–3 · about ₹2,400".
String reservationSummary(Map<String, dynamic> r) {
  final from = ((r['fromDay'] as num?)?.toInt() ?? 0) + 1;
  final to = ((r['toDay'] as num?)?.toInt() ?? from - 1) + 1;
  final parts = <String>[
    to > from ? 'Days $from–$to' : 'Day $from',
    if ((r['timeOfDay'] as String? ?? '').isNotEmpty) r['timeOfDay'] as String,
    if (r['type'] == 'rental' && (r['rentalKind'] as String? ?? '').isNotEmpty)
      rentalKinds[r['rentalKind']] ?? r['rentalKind'] as String,
    if (r['type'] == 'flight' &&
        ((r['airline'] as String? ?? '').isNotEmpty ||
            (r['flightNumber'] as String? ?? '').isNotEmpty))
      [
        r['airline'],
        r['flightNumber'],
      ].whereType<String>().where((e) => e.isNotEmpty).join(' '),
    if (r['estCostThb'] is num && (r['estCostThb'] as num) > 0)
      'about ${formatInr((r['estCostThb'] as num).toInt())}',
  ];
  return parts.join(' · ');
}

/// The plan's suggested reservations, with add / edit / remove.
class ReservationsEditor extends StatelessWidget {
  const ReservationsEditor({
    super.key,
    required this.reservations,
    required this.dayCount,
    required this.spots,
    required this.onChanged,
  });

  final List<Map<String, dynamic>> reservations;
  final int dayCount;
  final List<Spot> spots;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;

  Future<void> _open(BuildContext context, {int? index}) async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => ReservationSheet(
        initial: index == null ? null : reservations[index],
        dayCount: dayCount,
        spots: spots,
      ),
    );
    if (result == null) return;
    HapticFeedback.selectionClick();
    final next = [...reservations];
    if (index == null) {
      next.add({
        ...result,
        'id': 'reservation-${DateTime.now().microsecondsSinceEpoch}',
      });
    } else {
      next[index] = {...result, 'id': reservations[index]['id']};
    }
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < reservations.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: ThColors.card,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => _open(context, index: i),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: ThColors.border),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: ThColors.background,
                        child: Icon(
                          reservationIcon(
                            reservations[i]['type'] as String? ?? '',
                          ),
                          size: 18,
                          color: ThColors.foreground,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              reservations[i]['title'] as String? ??
                                  'Suggestion',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${reservationTypes[reservations[i]['type']] ?? ''} · ${reservationSummary(reservations[i])}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: ThColors.muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove reservation',
                        onPressed: () =>
                            onChanged([...reservations]..removeAt(i)),
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: ThColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        OutlinedButton.icon(
          onPressed: () => _open(context),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Suggest a reservation'),
        ),
      ],
    );
  }
}

/// Bottom sheet to add or edit one suggested reservation.
class ReservationSheet extends StatefulWidget {
  const ReservationSheet({
    super.key,
    required this.initial,
    required this.dayCount,
    required this.spots,
  });

  final Map<String, dynamic>? initial;
  final int dayCount;
  final List<Spot> spots;

  @override
  State<ReservationSheet> createState() => _ReservationSheetState();
}

class _ReservationSheetState extends State<ReservationSheet> {
  late final Map<String, dynamic> _r = {
    'type': 'stay',
    'fromDay': 0,
    'toDay': 0,
    ...?widget.initial,
  };
  late final _title = TextEditingController(text: _r['title'] as String? ?? '');
  late final _cost = TextEditingController(
    text: (_r['estCostThb'] as num?)?.toInt().toString() ?? '',
  );
  late final _link = TextEditingController(text: _r['link'] as String? ?? '');
  late final _notes = TextEditingController(text: _r['notes'] as String? ?? '');
  late final _airline = TextEditingController(
    text: _r['airline'] as String? ?? '',
  );
  late final _flightNumber = TextEditingController(
    text: _r['flightNumber'] as String? ?? '',
  );
  late final _fromPlace = TextEditingController(
    text: _r['fromPlace'] as String? ?? '',
  );
  late final _toPlace = TextEditingController(
    text: _r['toPlace'] as String? ?? '',
  );
  var _error = '';

  String get _type => _r['type'] as String;
  int get _last => widget.dayCount <= 0 ? 0 : widget.dayCount - 1;
  bool get _singleDay => _type == 'flight' || _type == 'experience';

  @override
  void dispose() {
    for (final c in [
      _title,
      _cost,
      _link,
      _notes,
      _airline,
      _flightNumber,
      _fromPlace,
      _toPlace,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final draft = {
      ..._r,
      'title': _title.text,
      'estCostThb': int.tryParse(_cost.text.trim()),
      'link': _link.text,
      'notes': _notes.text,
      'airline': _airline.text,
      'flightNumber': _flightNumber.text,
      'fromPlace': _fromPlace.text,
      'toPlace': _toPlace.text,
    };
    final problem = reservationProblem(draft, widget.spots);
    if (problem != null) {
      HapticFeedback.mediumImpact();
      setState(() => _error = problem);
      return;
    }
    Navigator.pop(
      context,
      normalizeReservation(draft, widget.dayCount, widget.spots),
    );
  }

  Widget _chips<T>(
    Map<T, String> options,
    T? selected,
    ValueChanged<T> onPick,
  ) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final e in options.entries)
          ChoiceChip(
            label: Text(e.value),
            selected: selected == e.key,
            showCheckmark: false,
            onSelected: (_) => onPick(e.key),
          ),
      ],
    );
  }

  Widget _dayPicker(
    String label,
    int value,
    int min,
    ValueChanged<int> onPick,
  ) {
    return DropdownButtonFormField<int>(
      key: ValueKey('$label-$min-$value'),
      initialValue: value.clamp(min, _last),
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (var d = min; d <= _last; d++)
          DropdownMenuItem(value: d, child: Text('Day ${d + 1}')),
      ],
      onChanged: (v) {
        if (v != null) onPick(v);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final options = reservationFindOptions(_type, widget.spots);
    final spotId = _r['spotId'] as String?;
    final linked = options.where((s) => s.id == spotId).firstOrNull;
    final fromDay = ((_r['fromDay'] as num?)?.toInt() ?? 0).clamp(0, _last);
    final toDay = ((_r['toDay'] as num?)?.toInt() ?? fromDay).clamp(
      fromDay,
      _last,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                Text(
                  widget.initial == null
                      ? 'Suggest a reservation'
                      : 'Edit suggestion',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                  ),
                ),
                const Text(
                  'Shown to viewers on the days you pick',
                  style: TextStyle(color: ThColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 16),
                _chips<String>(
                  reservationTypes,
                  _type,
                  (v) => setState(() {
                    _r['type'] = v;
                    _r['spotId'] = null;
                    if (v == 'rental') _r['rentalKind'] ??= 'car';
                    _error = '';
                  }),
                ),
                if (_type == 'rental') ...[
                  const SizedBox(height: 12),
                  _chips<String>(
                    rentalKinds,
                    _r['rentalKind'] as String?,
                    (v) => setState(() => _r['rentalKind'] = v),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _dayPicker(
                        _singleDay ? 'Day' : 'From day',
                        fromDay,
                        0,
                        (v) => setState(() {
                          _r['fromDay'] = v;
                          if (((_r['toDay'] as num?)?.toInt() ?? v) < v) {
                            _r['toDay'] = v;
                          }
                        }),
                      ),
                    ),
                    if (!_singleDay) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: _dayPicker(
                          'To day',
                          toDay,
                          fromDay,
                          (v) => setState(() => _r['toDay'] = v),
                        ),
                      ),
                    ],
                  ],
                ),
                if (_singleDay) ...[
                  const SizedBox(height: 12),
                  _chips<String>(
                    {'': 'Any time', for (final t in timesOfDay) t: t},
                    _r['timeOfDay'] as String? ?? '',
                    (v) => setState(() => _r['timeOfDay'] = v),
                  ),
                ],
                if (_type != 'flight') ...[
                  const SizedBox(height: 16),
                  ChoiceField<String>(
                    key: ValueKey('find-$_type'),
                    label: _type == 'stay'
                        ? 'Link a stay'
                        : _type == 'rental'
                        ? 'Link a rental'
                        : 'Link a find (optional)',
                    value: linked?.id,
                    options: [for (final s in options) s.id],
                    labelOf: (id) =>
                        options.firstWhere((s) => s.id == id).title,
                    emptyLabel: options.isEmpty
                        ? (_type == 'experience'
                              ? 'No activity or sightseeing finds yet'
                              : 'No ${_type == 'stay' ? 'stay' : 'rental'} finds in this story yet')
                        : 'Choose one',
                    onChanged: (v) => setState(() => _r['spotId'] = v),
                  ),
                ],
                const SizedBox(height: 12),
                StepField(
                  controller: _title,
                  label: _type == 'flight'
                      ? 'Title'
                      : 'Title (optional when a find is linked)',
                  hint: switch (_type) {
                    'flight' => 'Delhi to Goa',
                    'rental' => 'Scooter for the coast days',
                    'experience' => 'Sunset kayak',
                    _ => 'Two nights in the old town',
                  },
                  autofocus: false,
                  textCapitalization: TextCapitalization.sentences,
                ),
                if (_type == 'flight') ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: StepField(
                          controller: _fromPlace,
                          label: 'From',
                          hint: 'DEL',
                          autofocus: false,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: StepField(
                          controller: _toPlace,
                          label: 'To',
                          hint: 'GOI',
                          autofocus: false,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: StepField(
                          controller: _airline,
                          label: 'Airline',
                          autofocus: false,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: StepField(
                          controller: _flightNumber,
                          label: 'Flight number',
                          autofocus: false,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                StepField(
                  controller: _cost,
                  label: 'Estimated cost (₹)',
                  hint: _type == 'stay' || _type == 'rental'
                      ? 'About per night / day'
                      : 'Amount',
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  autofocus: false,
                ),
                const SizedBox(height: 12),
                StepField(
                  controller: _link,
                  label: 'Where to book (optional)',
                  hint: 'https://',
                  keyboardType: TextInputType.url,
                  autofocus: false,
                ),
                const SizedBox(height: 12),
                StepField(
                  controller: _notes,
                  label: 'Notes (optional)',
                  hint: 'Book a week ahead on weekends',
                  maxLines: 3,
                  minLines: 2,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  textCapitalization: TextCapitalization.sentences,
                  autofocus: false,
                ),
              ],
            ),
          ),
          SaveBar(
            label: widget.initial == null
                ? 'Add suggestion'
                : 'Update suggestion',
            pendingLabel: 'Saving',
            pending: false,
            onPressed: _submit,
            error: _error,
          ),
        ],
      ),
    );
  }
}
