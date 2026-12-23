import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../shared/hue/hue_pickers.dart';
import '../../shared/widgets/motion.dart';
import '../onboarding/onboarding_kit.dart';
import '../studio/studio_kit.dart';
import 'attachment_picker.dart';
import 'reservations_screen.dart';
import 'trip_models.dart';
import 'trip_repository.dart';
import 'trip_widgets.dart';

/// Adds or edits a reservation, and attaches tickets and confirmations.
class ReservationFormScreen extends ConsumerStatefulWidget {
  const ReservationFormScreen({super.key, required this.slug, this.reservationId});

  final String slug;
  final String? reservationId;

  @override
  ConsumerState<ReservationFormScreen> createState() => _ReservationFormScreenState();
}

class _ReservationFormScreenState extends ConsumerState<ReservationFormScreen> {
  final _title = TextEditingController();
  final _provider = TextEditingController();
  final _code = TextEditingController();
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _location = TextEditingController();
  final _cost = TextEditingController();
  final _notes = TextEditingController();
  var _kind = ReservationKind.flight;
  var _status = ReservationStatus.booked;
  var _direction = '';
  var _source = 'manual';
  String _start = '';
  String _end = '';
  var _existing = <TripAttachment>[];
  final _removed = <String>{};
  final _added = <PendingAttachment>[];
  var _filled = false;
  var _pending = false;
  var _error = '';

  bool get _editing => widget.reservationId != null;

  @override
  void dispose() {
    for (final c in [_title, _provider, _code, _from, _to, _location, _cost, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  void _prefill(Reservation r) {
    _kind = r.kind;
    _status = r.status;
    _direction = r.direction;
    _source = r.source;
    _title.text = r.title;
    _provider.text = r.provider;
    _code.text = r.confirmationCode;
    _from.text = r.fromPlace;
    _to.text = r.toPlace;
    _location.text = r.location;
    _cost.text = r.costInr == null ? '' : _plain(r.costInr!);
    _notes.text = r.notes;
    _start = r.startAt;
    _end = r.endAt;
    _existing = [...r.attachments];
  }

  String _plain(double value) => value == value.roundToDouble() ? value.round().toString() : value.toStringAsFixed(2);

  /// A date, then an optional time. Backing out of the time keeps just the date.
  Future<String?> _pick(String current) async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(current) ?? now;
    final day = await showHueDate(
      context,
      title: 'Which day?',
      first: DateTime(now.year - 1),
      last: DateTime(now.year + 5),
      value: initial,
    );
    if (day == null || !mounted) return null;
    String two(int n) => '$n'.padLeft(2, '0');
    final time = await showHueTime(
      context,
      title: 'What time? Close to keep just the date',
      value: '${two(initial.hour)}:${two(initial.minute)}',
    );
    final parts = (time ?? '').split(':');
    final timed = parts.length == 2;
    return isoMoment(
      DateTime(day.year, day.month, day.day, timed ? int.parse(parts[0]) : 0, timed ? int.parse(parts[1]) : 0),
      withTime: timed,
    );
  }

  Future<void> _attach() async {
    final room = 8 - (_existing.length - _removed.length) - _added.length;
    if (room <= 0) {
      showNote(context, 'Up to 8 files per reservation');
      return;
    }
    try {
      final picked = await pickAttachments();
      if (!mounted) return;
      setState(() => _added.addAll(picked.files.take(room)));
      if (picked.skipped > 0) {
        showNote(context, '${picked.skipped} skipped. Use a PDF or picture under 8 MB.');
      }
    } catch (_) {
      if (mounted) showNote(context, 'Could not open files');
    }
  }

  Future<void> _save(Reservation? current) async {
    final routed = _kind == ReservationKind.flight ||
        _kind == ReservationKind.bus ||
        _kind == ReservationKind.train ||
        _kind == ReservationKind.drive;
    String? problem;
    if (_title.text.trim().isEmpty) {
      problem = 'Add a title, like "Flight to Goa"';
    } else if (_start.isNotEmpty && _end.isNotEmpty && DateTime.parse(_end).isBefore(DateTime.parse(_start))) {
      problem = 'The end is before the start';
    } else if (_cost.text.trim().isNotEmpty && double.tryParse(_cost.text.trim()) == null) {
      problem = 'Cost must be a number';
    }
    if (problem != null) {
      setState(() => _error = problem!);
      return;
    }
    setState(() {
      _pending = true;
      _error = '';
    });
    final repo = ref.read(tripRepositoryProvider);
    var stage = 'save';
    String? savedId;
    try {
      final saved = await repo.saveReservation(
        widget.slug,
        {
          'kind': _kind.name,
          'title': _title.text.trim(),
          'provider': _provider.text.trim(),
          'confirmationCode': _code.text.trim(),
          'startAt': _start,
          'endAt': _end,
          'fromPlace': routed ? _from.text.trim() : '',
          'toPlace': routed ? _to.text.trim() : '',
          'location': _kind == ReservationKind.flight ? '' : _location.text.trim(),
          'status': _status.wire,
          'direction': _direction,
          'source': _source,
          'details': current?.details ?? const {},
          'costInr': _cost.text.trim().isEmpty ? null : double.parse(_cost.text.trim()),
          'notes': _notes.text.trim(),
        },
        id: current?.id,
      );
      savedId = saved.id;
      stage = 'files';
      for (final id in _removed) {
        await repo.deleteAttachment(widget.slug, saved.id, id);
      }
      for (final file in _added) {
        await repo.addAttachment(widget.slug, saved.id, fileName: file.fileName, dataUrl: file.dataUrl);
      }
      ref.invalidate(reservationsProvider(widget.slug));
      if (!mounted) return;
      context.pop();
    } catch (e) {
      ref.invalidate(reservationsProvider(widget.slug));
      if (!mounted) return;
      if (stage == 'files' && savedId != null) {
        // The reservation exists now. Reopen it as an edit so a retry
        // cannot create a second copy.
        showNote(context, 'Saved, but a file did not upload: ${apiErrorMessage(e, 'try again')}');
        context.pushReplacement('/plans/${widget.slug}/reservations/$savedId');
        return;
      }
      setState(() {
        _pending = false;
        _error = apiErrorMessage(e, 'Could not save that');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(reservationsProvider(widget.slug));
    final info = ref.watch(tripInfoProvider(widget.slug));
    final title = _editing ? 'Edit reservation' : 'New reservation';

    if (info.value != null && !info.value!.canEdit) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const ThEmptyState(
          icon: Icons.visibility_outlined,
          title: 'View-only access',
          message: 'Ask the trip owner to make you an editor.',
        ),
      );
    }

    Reservation? current;
    if (_editing) {
      current = list.value?.where((r) => r.id == widget.reservationId).firstOrNull;
      if (current == null) {
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: list.isLoading
              ? const ThLoading(rows: 3)
              : const ThEmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Reservation not found',
                  message: 'It may have been deleted.',
                ),
        );
      }
      if (!_filled) {
        _filled = true;
        _prefill(current);
      }
    }

    final isFlight = _kind == ReservationKind.flight ||
        _kind == ReservationKind.bus ||
        _kind == ReservationKind.train ||
        _kind == ReservationKind.drive;
    final isStay = _kind == ReservationKind.stay;
    final files = _existing.where((f) => !_removed.contains(f.id)).toList();

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final kind in ReservationKind.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 8, top: 4, bottom: 4),
                          child: ChoiceChip(
                            avatar: Icon(reservationIcon(kind), size: 18, color: _kind == kind ? Colors.white : ThColors.muted),
                            label: Text(reservationKindLabel(kind)),
                            selected: _kind == kind,
                            onSelected: (_) => setState(() => _kind = kind),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                StepField(
                  controller: _title,
                  label: 'Title',
                  hint: switch (_kind) {
                    ReservationKind.flight => 'AI 301 Delhi to Goa',
                    ReservationKind.stay => 'Beach hut, Palolem',
                    ReservationKind.event => 'Sunset cruise',
                    ReservationKind.other => 'Airport transfer',
                    ReservationKind.bus => 'VRL to Goa',
                    ReservationKind.train => '12951 Rajdhani',
                    ReservationKind.drive => 'Drive down',
                  },
                  autofocus: false,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 12),
                if (isFlight)
                  Row(
                    children: [
                      Expanded(
                        child: StepField(controller: _from, label: 'From', hint: 'DEL', autofocus: false, textCapitalization: TextCapitalization.characters),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: StepField(controller: _to, label: 'To', hint: 'GOI', autofocus: false, textCapitalization: TextCapitalization.characters),
                      ),
                    ],
                  )
                else
                  StepField(
                    controller: _location,
                    label: isStay ? 'Address' : 'Where',
                    autofocus: false,
                    textCapitalization: TextCapitalization.words,
                  ),
                const FormSection('When'),
                Row(
                  children: [
                    Expanded(
                      child: _DateTile(
                        label: isStay ? 'Check-in' : (isFlight ? 'Departs' : 'Starts'),
                        value: _start,
                        onTap: () async {
                          final v = await _pick(_start);
                          if (v != null) setState(() => _start = v);
                        },
                        onClear: () => setState(() => _start = ''),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _DateTile(
                        label: isStay ? 'Check-out' : (isFlight ? 'Arrives' : 'Ends'),
                        value: _end,
                        onTap: () async {
                          final v = await _pick(_end.isEmpty ? _start : _end);
                          if (v != null) setState(() => _end = v);
                        },
                        onClear: () => setState(() => _end = ''),
                      ),
                    ),
                  ],
                ),
                const FormSection('Booking'),
                StepField(
                  controller: _provider,
                  label: isFlight ? 'Airline' : (isStay ? 'Hotel or host' : 'Booked with'),
                  autofocus: false,
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 12),
                StepField(
                  controller: _code,
                  label: 'Confirmation code',
                  autofocus: false,
                  textCapitalization: TextCapitalization.characters,
                ),
                const SizedBox(height: 12),
                StepField(
                  controller: _cost,
                  label: 'Total cost (optional)',
                  prefixText: '₹ ',
                  autofocus: false,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                ),
                const SizedBox(height: 12),
                StepField(
                  controller: _notes,
                  label: 'Notes (optional)',
                  hint: 'Terminal, baggage, check-in time',
                  autofocus: false,
                  maxLines: 5,
                  minLines: 2,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const FormSection('Tickets and confirmations', hint: 'PDFs or pictures, up to 8 MB each. Only people on this trip can open them.'),
                for (final file in files)
                  _FileRow(
                    name: file.fileName,
                    detail: fileSize(file.sizeBytes),
                    pdf: file.isPdf,
                    onRemove: () => setState(() => _removed.add(file.id)),
                  ),
                for (final (i, file) in _added.indexed)
                  _FileRow(
                    name: file.fileName,
                    detail: '${fileSize(file.bytes)} · uploads when you save',
                    pdf: file.isPdf,
                    onRemove: () => setState(() => _added.removeAt(i)),
                  ),
                const SizedBox(height: 4),
                OutlinedButton.icon(
                  onPressed: _pending ? null : _attach,
                  icon: const Icon(Icons.attach_file_rounded),
                  label: const Text('Attach a file'),
                ),
              ],
            ),
          ),
          SaveBar(
            label: _editing ? 'Save changes' : 'Save reservation',
            pendingLabel: _added.isEmpty ? 'Saving' : 'Saving and uploading',
            pending: _pending,
            onPressed: () => _save(current),
            error: _error,
          ),
        ],
      ),
    );
  }
}

class _DateTile extends StatelessWidget {
  const _DateTile({required this.label, required this.value, required this.onTap, required this.onClear});

  final String label;
  final String value;
  final VoidCallback onTap;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final set = value.isNotEmpty;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        decoration: BoxDecoration(
          color: ThColors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: set ? ThColors.primary.withValues(alpha: 0.5) : ThColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(color: ThColors.muted, fontSize: 12)),
                  const SizedBox(height: 2),
                  Text(
                    set ? formatWhen(value) : 'Set date',
                    style: TextStyle(fontWeight: FontWeight.w600, color: set ? ThColors.foreground : ThColors.muted, fontSize: 13.5),
                  ),
                ],
              ),
            ),
            if (set)
              IconButton(
                onPressed: onClear,
                icon: const Icon(Icons.close_rounded, size: 18),
                visualDensity: VisualDensity.compact,
                tooltip: 'Clear',
              ),
          ],
        ),
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({required this.name, required this.detail, required this.pdf, required this.onRemove});

  final String name;
  final String detail;
  final bool pdf;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
        decoration: BoxDecoration(
          color: ThColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: ThColors.border),
        ),
        child: Row(
          children: [
            Icon(pdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined, color: ThColors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(detail, style: const TextStyle(color: ThColors.muted, fontSize: 12)),
                ],
              ),
            ),
            IconButton(onPressed: onRemove, icon: const Icon(Icons.close_rounded), tooltip: 'Remove'),
          ],
        ),
      ),
    );
  }
}
