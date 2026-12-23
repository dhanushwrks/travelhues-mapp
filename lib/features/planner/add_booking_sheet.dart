import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_pickers.dart';
import '../trips/attachment_picker.dart';
import 'airport_ride.dart';
import 'plan_sheets.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'travel_booking.dart';

/// One way in for every booking: paste the email, give us the ticket, or type
/// it. What we read is shown first, on the day it belongs to.
Future<void> showAddBooking(
  BuildContext context,
  WidgetRef ref,
  PlanView plan, {
  String text = '',
  PendingAttachment? file,
  String kind = '',
  int day = 1,
}) async {
  final done = await showHueSheet<_Done>(
    context,
    title: 'Add a booking',
    sub: 'Flights, stays, trains, tours. We put each on the right day.',
    builder: (_, _) =>
        _AddBooking(plan: plan, text: text, file: file, kind: kind, day: day),
  );
  if (done == null || !context.mounted) return;
  if (done.stay) {
    final stay = await showBookedStaySheet(
      context,
      answers: plan.answers,
      route: routeOf(plan),
      day: day,
    );
    if (stay == null || !context.mounted) return;
    try {
      await saveBookings(ref, plan.summary.id, [stay]);
      if (context.mounted) hueToast(context, 'Stay added');
    } catch (e) {
      if (context.mounted) hueToast(context, hueError(e));
    }
    return;
  }
  // A new flight: offer the way to the airport while they think of it.
  final known = {
    for (final d in plan.days) ...d.items.map((i) => i.id),
  };
  final flight = ref
      .read(planProvider(plan.summary.id))
      .value
      ?.days
      .expand((d) => d.items)
      .where((i) => !known.contains(i.id) && i.ride?.itemId == '')
      .firstOrNull;
  if (flight != null) {
    final added = await showAirportRide(
      context,
      ref,
      plan.summary.id,
      flight,
      justSaved: true,
    );
    if (added || !context.mounted) return;
  }
  toastUndo(context, ref, plan.summary.id, done.message, done.undo);
}

/// "Saved" with an Undo that puts the trip back as it was.
void toastUndo(
  BuildContext context,
  WidgetRef ref,
  String planId,
  String message,
  String token,
) {
  final plan = ref.read(planProvider(planId).notifier);
  hueToast(
    context,
    message,
    action: token.isEmpty ? null : 'Undo',
    onAction: () async {
      try {
        await plan.undo(token);
      } catch (e) {
        if (context.mounted) hueToast(context, hueError(e));
      }
    },
  );
}

typedef _Done = ({String message, String undo, bool stay});

const _kinds = [
  'Flight',
  'Stay',
  'Train',
  'Ferry',
  'Commute',
  'Activity',
  'Food',
];

String _kindName(String kind) => switch (kind) {
  'Commute' => 'Transfer',
  'Activity' => 'Tour or ticket',
  'Food' => 'Restaurant',
  _ => kind,
};

/// A booking on the review step: in or out, and open for changes or not.
class _Row {
  _Row(this.booking, {this.edit = false});
  final FoundBooking booking;
  bool keep = true;
  bool edit;

  /// The traveler picked the day, so the date on the ticket no longer decides.
  bool ownDay = false;
}

class _AddBooking extends ConsumerStatefulWidget {
  const _AddBooking({
    required this.plan,
    required this.text,
    required this.file,
    required this.kind,
    required this.day,
  });
  final PlanView plan;
  final String text;
  final PendingAttachment? file;
  final String kind;
  final int day;

  @override
  ConsumerState<_AddBooking> createState() => _AddBookingState();
}

class _AddBookingState extends ConsumerState<_AddBooking> {
  final _text = TextEditingController();
  bool _pasting = false;
  bool _typing = false;
  bool _reading = false;
  bool _saving = false;
  String _note = '';
  PendingAttachment? _file;
  ReadBookings? _read;
  List<_Row> _rows = const [];
  bool _moveStart = false;

  String get _id => widget.plan.summary.id;

  @override
  void initState() {
    super.initState();
    _text.text = widget.text;
    _pasting = widget.text.isNotEmpty;
    _file = widget.file;
    if (widget.text.isNotEmpty || widget.file != null) {
      Future.microtask(_readIt);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _readIt() async {
    final text = _text.text.trim();
    if (!mounted || (text.isEmpty && _file == null)) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _reading = true;
      _note = '';
    });
    try {
      final read = await ref
          .read(plannerRepositoryProvider)
          .readBookings(_id, text: text, dataUrl: _file?.dataUrl);
      if (!mounted) return;
      setState(() {
        _reading = false;
        if (read.bookings.isEmpty) {
          _note = 'We could not find a booking in that. Type it in below.';
          _type(widget.kind.isEmpty ? 'Flight' : widget.kind);
          return;
        }
        _read = read;
        _moveStart = read.startDate.isNotEmpty && widget.plan.summary.flexible;
        _rows = [for (final b in read.bookings) _Row(b)];
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _reading = false;
        _note = hueError(e);
      });
    }
  }

  Future<void> _paste() async {
    setState(() => _pasting = true);
    try {
      final clip = await Clipboard.getData(Clipboard.kTextPlain);
      final text = clip?.text?.trim() ?? '';
      if (!mounted || text.length < 20) return;
      setState(
        () =>
            _text.text = text.length > 20000 ? text.substring(0, 20000) : text,
      );
    } catch (_) {
      // Pasting by hand still works.
    }
  }

  Future<void> _upload() async {
    final picked = await pickAttachments();
    if (!mounted) return;
    if (picked.files.isEmpty) {
      if (picked.skipped > 0) {
        setState(() => _note = 'PDFs and pictures under 8 MB only.');
      }
      return;
    }
    setState(() => _file = picked.files.first);
    await _readIt();
  }

  void _type(String kind) {
    _typing = true;
    _rows = [
      _Row(
        FoundBooking(
          kind: kind,
          day: widget.day,
          nights: kind == 'Stay' ? 1 : 0,
        ),
        edit: true,
      ),
    ];
  }

  /// The day a booking lands on, or 0 when the traveler has to say.
  int _dayOf(_Row r) =>
      _moveStart && !r.ownDay && r.booking.date.isNotEmpty ? -1 : r.booking.day;

  Future<void> _save() async {
    final kept = _rows.where((r) => r.keep).toList();
    final lost = kept.where((r) => _dayOf(r) == 0).firstOrNull;
    if (lost != null) {
      setState(() {
        lost.edit = true;
        _note = 'Pick the day for ${lost.booking.title}.';
      });
      return;
    }
    setState(() {
      _saving = true;
      _note = '';
    });
    try {
      final file = _file;
      final undo = await ref
          .read(planProvider(_id).notifier)
          .saveFound(
            [
              for (final r in kept)
                // The date decides unless the traveler said otherwise.
                _dayOf(r) < 0 ? (r.booking..day = 0) : (r.booking..date = ''),
            ],
            startDate: _moveStart ? _read!.startDate : '',
            file: file == null
                ? null
                : (name: file.fileName, dataUrl: file.dataUrl),
          );
      if (!mounted) return;
      Navigator.of(context).pop<_Done>((
        message: kept.length == 1
            ? 'Booking saved'
            : '${kept.length} bookings saved',
        undo: undo,
        stay: false,
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _note = hueError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_file != null) _fileRow(_file!),
        if (_reading)
          _busy()
        else if (_rows.isNotEmpty)
          ..._review()
        else
          ..._start(),
        if (_note.isNotEmpty) ...[
          const SizedBox(height: 10),
          Semantics(
            liveRegion: true,
            child: Text(
              _note,
              style: Hue.body(13, color: Hue.warn, height: 1.4),
            ),
          ),
        ],
      ],
    );
  }

  Widget _busy() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28),
    child: Column(
      children: [
        const CircularProgressIndicator(color: Hue.brand, strokeWidth: 3),
        const SizedBox(height: 14),
        Text(
          'Reading your booking',
          style: Hue.body(15, weight: FontWeight.w700),
        ),
        const SizedBox(height: 2),
        Text(
          'This takes a few seconds.',
          style: Hue.body(13, color: Hue.muted),
        ),
      ],
    ),
  );

  Widget _fileRow(PendingAttachment f) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Icon(
          f.isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
          color: Hue.link,
          size: 20,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            f.fileName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Hue.body(13, weight: FontWeight.w600),
          ),
        ),
        Text('Saved with the booking', style: Hue.body(12, color: Hue.muted)),
      ],
    ),
  );

  List<Widget> _start() => [
    if (!_pasting) ...[
      _Way(
        icon: Icons.content_paste_rounded,
        title: 'Paste a confirmation',
        sub: 'Copy the whole email or message first',
        onTap: _paste,
      ),
      const SizedBox(height: 10),
      _Way(
        icon: Icons.upload_file_rounded,
        title: 'Upload a ticket',
        sub: 'PDF, photo or screenshot',
        onTap: _upload,
      ),
      const SizedBox(height: 18),
      Text('OR TYPE IT IN', style: Hue.label()),
      const SizedBox(height: 8),
      HueChipWrap(
        options: [for (final k in _kinds) _kindName(k)],
        isSelected: (_) => false,
        onTap: (name) {
          final kind = _kinds.firstWhere((k) => _kindName(k) == name);
          if (kind == 'Stay') {
            Navigator.of(context)
                .pop<_Done>((message: '', undo: '', stay: true));
            return;
          }
          setState(() => _type(kind));
        },
      ),
    ] else ...[
      TextField(
        controller: _text,
        onChanged: (_) => setState(() {}),
        autofocus: _text.text.isEmpty,
        minLines: 5,
        maxLines: 9,
        maxLength: 20000,
        style: Hue.body(14, height: 1.4),
        decoration: tripInput('Paste the email or message here'),
      ),
      const SizedBox(height: 10),
      HueButton(
        'Read my booking',
        icon: Icons.auto_awesome_rounded,
        onPressed: _text.text.trim().length < 6 ? null : _readIt,
      ),
      const SizedBox(height: 4),
      TextButton(
        onPressed: () => setState(() {
          _pasting = false;
          _note = '';
        }),
        child: Text('Other ways to add', style: Hue.body(13, color: Hue.ink2)),
      ),
    ],
    const SizedBox(height: 12),
    Text(
      'Google\'s AI reads it to fill in the form. We keep the booking details, not the email.',
      style: Hue.body(12, color: Hue.muted, height: 1.4),
    ),
  ];

  List<Widget> _review() {
    final kept = _rows.where((r) => r.keep).length;
    final ready =
        kept > 0 &&
        _rows
            .where((r) => r.keep)
            .every((r) => r.booking.title.trim().isNotEmpty);
    return [
      if (!_typing) ...[
        Text(
          _rows.length == 1
              ? 'We found 1 booking'
              : 'We found ${_rows.length} bookings',
          style: Hue.body(15, weight: FontWeight.w700),
        ),
        Text(
          'Check it before you save.',
          style: Hue.body(13, color: Hue.muted),
        ),
        const SizedBox(height: 10),
      ],
      if (_read?.startDate.isNotEmpty ?? false) ...[
        HueCard(
          color: Hue.blush,
          padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
          child: HueSwitchRow(
            title: 'Start the trip on ${_read!.startLabel}',
            sub: widget.plan.summary.flexible
                ? 'Your trip has no dates yet. This sets them.'
                : 'This booking is before your trip starts.',
            value: _moveStart,
            onChanged: (v) => setState(() => _moveStart = v),
          ),
        ),
        const SizedBox(height: 10),
      ],
      for (final r in _rows) ...[
        _BookingCard(
          key: ObjectKey(r.booking),
          row: r,
          many: _rows.length > 1,
          day: _dayOf(r),
          days: widget.plan.days,
          onChanged: () => setState(() => _note = ''),
        ),
        const SizedBox(height: 10),
      ],
      HueButton(
        kept > 1 ? 'Save $kept bookings' : 'Save booking',
        busy: _saving,
        onPressed: ready ? _save : null,
      ),
      TextButton(
        onPressed: _saving
            ? null
            : () => setState(() {
                _rows = const [];
                _read = null;
                _typing = false;
                _file = null;
                _note = '';
              }),
        child: Text('Start over', style: Hue.body(13, color: Hue.ink2)),
      ),
    ];
  }
}

class _Way extends StatelessWidget {
  const _Way({
    required this.icon,
    required this.title,
    required this.sub,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.all(14),
    onTap: onTap,
    child: Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Hue.mint,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: Hue.green),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Hue.body(15, weight: FontWeight.w700)),
              Text(sub, style: Hue.body(12, color: Hue.muted)),
            ],
          ),
        ),
        const Icon(Icons.chevron_right_rounded, color: Hue.muted),
      ],
    ),
  );
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({
    super.key,
    required this.row,
    required this.many,
    required this.day,
    required this.days,
    required this.onChanged,
  });
  final _Row row;
  final bool many;

  /// -1: the date on the ticket decides. 0: not known.
  final int day;
  final List<PlanDay> days;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final b = row.booking;
    final on = days.where((d) => d.n == day).firstOrNull;
    final when = day < 0
        ? b.dateLabel
        : on == null
        ? (b.dateLabel.isEmpty
              ? 'Pick a day'
              : days.first.date.isEmpty
              ? '${b.dateLabel}: pick a day'
              : '${b.dateLabel} is not on this trip: pick a day')
        : on.date.isEmpty
        ? 'Day ${on.n}'
        : on.label;
    final facts = [
      when,
      if (b.time.isNotEmpty)
        b.endTime.isEmpty ? b.time : '${b.time} to ${b.endTime}',
      if (b.kind == 'Stay')
        '${b.nights < 1 ? 1 : b.nights} ${b.nights > 1 ? 'nights' : 'night'}',
    ].where((e) => e.isNotEmpty).join(' · ');
    void set(VoidCallback change) {
      change();
      onChanged();
    }

    return HueCard(
      padding: const EdgeInsets.all(12),
      border: row.keep && day == 0 ? Hue.warn : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              KindMark(b.kind, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.title.isEmpty ? _kindName(b.kind) : b.title,
                      style: Hue.body(15, weight: FontWeight.w700),
                    ),
                    Text(
                      facts,
                      style: Hue.body(
                        13,
                        color: day == 0 ? Hue.warn : Hue.ink2,
                        height: 1.35,
                      ),
                    ),
                    if (b.reference.isNotEmpty && !row.edit)
                      Text(
                        'Code ${b.reference}',
                        style: Hue.body(13, color: Hue.link),
                      ),
                  ],
                ),
              ),
              if (!row.edit)
                IconButton(
                  tooltip: 'Change ${b.title}',
                  icon: const Icon(
                    Icons.edit_outlined,
                    size: 20,
                    color: Hue.ink2,
                  ),
                  onPressed: () => set(() => row.edit = true),
                ),
              if (many)
                Checkbox(
                  value: row.keep,
                  activeColor: Hue.brand,
                  semanticLabel: 'Save ${b.title}',
                  onChanged: (v) => set(() => row.keep = v ?? true),
                ),
            ],
          ),
          if (row.edit) ...[
            const SizedBox(height: 12),
            TextFormField(
              initialValue: b.title,
              maxLength: 160,
              textCapitalization: TextCapitalization.sentences,
              style: Hue.body(14),
              decoration: tripInput(switch (b.kind) {
                'Flight' => 'Bengaluru to Bangkok, 6E 1055',
                'Train' => 'Bangkok to Hua Hin',
                'Ferry' => 'Krabi to Koh Phi Phi',
                'Commute' => 'Airport pickup',
                'Food' => 'Table at a restaurant',
                _ => 'Name of the booking',
              }, label: 'What is it?'),
              onChanged: (v) => set(() => b.title = v),
            ),
            const SizedBox(height: 10),
            HueDayPicker(
              days: planDayOptions(days),
              value: day,
              hint: b.dateLabel.isEmpty
                  ? 'Pick the day'
                  : day < 0
                  ? b.dateLabel
                  : '${b.dateLabel}, pick the day',
              onChanged: (n) => set(() {
                row.ownDay = true;
                b.day = n;
              }),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TimeField(
                    label: switch (b.kind) {
                      'Flight' || 'Train' || 'Ferry' => 'Departs',
                      'Stay' => 'Check-in time',
                      _ => 'Starts',
                    },
                    value: b.time,
                    onChanged: (v) => set(() => b.time = v),
                  ),
                ),
                if (const {'Flight', 'Train', 'Ferry'}.contains(b.kind)) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: TimeField(
                      label: 'Arrives',
                      value: b.endTime,
                      onChanged: (v) => set(() => b.endTime = v),
                    ),
                  ),
                ],
              ],
            ),
            if (b.kind == 'Stay') ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Nights',
                      style: Hue.body(14, weight: FontWeight.w700),
                    ),
                  ),
                  HueCounter(
                    text: '${b.nights < 1 ? 1 : b.nights}',
                    lessLabel: 'Fewer nights',
                    moreLabel: 'More nights',
                    onLess: b.nights > 1 ? () => set(() => b.nights--) : null,
                    onMore: b.nights < 30
                        ? () => set(
                            () => b.nights = b.nights < 1 ? 2 : b.nights + 1,
                          )
                        : null,
                  ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            TextFormField(
              initialValue: b.reference,
              maxLength: 60,
              textCapitalization: TextCapitalization.characters,
              style: Hue.body(14),
              decoration: tripInput('Optional', label: 'Booking code or PNR'),
              onChanged: (v) => set(() => b.reference = v),
            ),
          ],
        ],
      ),
    );
  }
}
