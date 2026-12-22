import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../onboarding/onboarding_kit.dart' show homeAirports;
import '../trips/attachment_picker.dart';
import 'book_with.dart';
import 'planner_models.dart';
import 'planner_repository.dart';

/// A flight or stay to save with a plan, with the tickets to upload after.
class TripBooking {
  TripBooking(this.body, {this.files = const []});
  final Map<String, dynamic> body;
  final List<PendingAttachment> files;

  String get title => '${body['title']}';
  int get day => body['day'] as int;
  int get nights => (body['details'] as Map?)?['nights'] as int? ?? 1;
  String get code => '${body['confirmation'] ?? ''}';
}

InputDecoration tripInput(String hint, {String? label, Widget? prefix}) =>
    InputDecoration(
      hintText: hint,
      hintStyle: Hue.body(14, color: Hue.faint),
      labelText: label,
      labelStyle: Hue.body(14, color: Hue.muted),
      floatingLabelStyle: Hue.body(14, color: Hue.muted),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Hue.ink, width: 1.5),
      ),
      prefixIcon: prefix,
      filled: true,
      fillColor: Hue.white,
      counterText: '',
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Hue.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Hue.line),
      ),
    );

class InfoNote extends StatelessWidget {
  const InfoNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Icon(Icons.info_outline_rounded, size: 16, color: Hue.warn),
      const SizedBox(width: 6),
      Expanded(
        child: Text(text, style: Hue.body(12, color: Hue.warn, height: 1.4)),
      ),
    ],
  );
}

/// The files picked so far, with a way to drop each.
class _PickedFiles extends StatelessWidget {
  const _PickedFiles({required this.files, required this.onRemove});
  final List<PendingAttachment> files;
  final ValueChanged<PendingAttachment> onRemove;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final f in files)
        Row(
          children: [
            Icon(
              f.isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
              color: Hue.green,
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
            IconButton(
              tooltip: 'Remove ${f.fileName}',
              icon: const Icon(Icons.close_rounded, size: 18, color: Hue.muted),
              onPressed: () => onRemove(f),
            ),
          ],
        ),
    ],
  );
}

Future<List<PendingAttachment>> _pick(BuildContext context) async {
  final picked = await pickAttachments();
  if (picked.skipped > 0 && context.mounted) {
    hueToast(
      context,
      '${picked.skipped} skipped: PDFs and pictures under 8 MB only',
    );
  }
  return picked.files;
}

const _readNote =
    'Google\'s AI reads it to fill in the form. We keep the booking details, not the email.';

/// Asks the API to read a confirmation; explains itself when it cannot.
Future<(ReadBooking?, String)> _readBooking(
  BuildContext context,
  WidgetRef ref,
  String kind, {
  String text = '',
  String? dataUrl,
}) async {
  if (ref.read(sessionProvider).value == null) {
    return (null, 'Sign in and we can read it for you. Or type it below.');
  }
  try {
    final read = await ref
        .read(plannerRepositoryProvider)
        .readBooking(kind, text: text, dataUrl: dataUrl);
    if (read.empty) {
      return (null, 'We could not find a booking in that. Type it below.');
    }
    return (read, 'Filled in below. Check it before you save.');
  } catch (e) {
    return (null, '${hueError(e)} You can type it below.');
  }
}

/// A time as HH:MM, picked with the system clock.
class TimeField extends StatelessWidget {
  const TimeField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: () async {
      final parts = value.split(':');
      final now = await showTimePicker(
        context: context,
        initialTime: parts.length == 2
            ? TimeOfDay(
                hour: int.tryParse(parts[0]) ?? 9,
                minute: int.tryParse(parts[1]) ?? 0,
              )
            : const TimeOfDay(hour: 9, minute: 0),
      );
      if (now == null) return;
      onChanged(
        '${'${now.hour}'.padLeft(2, '0')}:${'${now.minute}'.padLeft(2, '0')}',
      );
    },
    child: InputDecorator(
      isEmpty: value.isEmpty,
      decoration: tripInput('', label: label),
      child: value.isEmpty ? null : Text(value, style: Hue.body(14)),
    ),
  );
}

// ───────────────────────────── Flights to book ─────────────────────────────

final _flightSearchProvider = FutureProvider.autoDispose
    .family<FlightSearch, ({String from, Answers answers})>(
      (ref, key) => ref
          .watch(plannerRepositoryProvider)
          .flightSearch(key.answers, key.from),
    );

/// Flight searches with this trip's route, dates and people filled in.
class FindFlights extends ConsumerWidget {
  const FindFlights({
    super.key,
    required this.answers,
    required this.from,
    required this.onFrom,
    this.tripId = '',
  });
  final Answers answers;
  final String from;
  final ValueChanged<String> onFrom;
  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (from: from, answers: answers);
    final start = answers.start;
    final dates = answers.specific && start != null
        ? '${answers.dayLabel(1)} to ${answers.dayLabel(answers.tripDays)}'
        : 'Pick the dates on their site';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('FLYING FROM', style: Hue.label()),
        const SizedBox(height: 8),
        HueChipWrap(
          options: [
            for (final a in homeAirports) a.$2,
            if (!homeAirports.any((a) => a.$1 == from)) from,
          ],
          isSelected: (v) =>
              v == from || homeAirports.any((a) => a.$2 == v && a.$1 == from),
          onTap: (v) =>
              onFrom(homeAirports.where((a) => a.$2 == v).firstOrNull?.$1 ?? v),
        ),
        const SizedBox(height: 16),
        ref
            .watch(_flightSearchProvider(key))
            .when(
              loading: () => const HueLoading(height: 220),
              error: (e, _) => HueError(
                error: e,
                onRetry: () => ref.invalidate(_flightSearchProvider(key)),
              ),
              data: (all) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SearchFor(
                    kind: 'Flight',
                    title: all.to.isEmpty
                        ? '${all.from} to ${answers.destination}'
                        : '${all.from} to ${all.to} and back',
                    lines: [
                      dates,
                      answers.people,
                      if (all.back.isNotEmpty && all.back != all.to)
                        'Your trip ends closer to ${all.back} airport. Search multi-city to fly home from there.',
                    ],
                  ),
                  const SizedBox(height: 14),
                  BookWith(
                    links: all.links,
                    title: 'Compare on',
                    surface: 'find-flights',
                    tripId: tripId,
                    after:
                        'Add the tickets below so the times are in your plan.',
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

/// What the partner will be asked for.
class _SearchFor extends StatelessWidget {
  const _SearchFor({
    required this.kind,
    required this.title,
    required this.lines,
  });
  final String kind;
  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.all(14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KindMark(kind, size: 40),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Hue.body(16, weight: FontWeight.w700)),
              for (final line in lines)
                Text(line, style: Hue.body(13, color: Hue.muted, height: 1.45)),
            ],
          ),
        ),
      ],
    ),
  );
}

// ───────────────────────────── Booked stays ─────────────────────────────

/// Search the stay, set its nights, add the reservation. Returns null when closed.
Future<TripBooking?> showBookedStaySheet(
  BuildContext context, {
  required Answers answers,
  required List<RouteStop> route,
  int day = 1,
  int? nights,
}) => showHueSheet<TripBooking>(
  context,
  title: 'Add your stay',
  sub: 'Find it, then add the nights and your reservation.',
  builder: (_, _) =>
      _BookedStayForm(answers: answers, route: route, day: day, nights: nights),
);

/// Where the trip is on a night.
String placeOnDay(List<RouteStop> route, int day) {
  var left = day;
  for (final s in route) {
    if (left <= s.nights) return s.place;
    left -= s.nights;
  }
  return route.isEmpty ? '' : route.last.place;
}

/// The first day at each stop.
int firstDayOf(List<RouteStop> route, int index) =>
    1 + route.take(index).fold(0, (a, s) => a + s.nights);

class _BookedStayForm extends ConsumerStatefulWidget {
  const _BookedStayForm({
    required this.answers,
    required this.route,
    required this.day,
    this.nights,
  });
  final Answers answers;
  final List<RouteStop> route;
  final int day;
  final int? nights;

  @override
  ConsumerState<_BookedStayForm> createState() => _BookedStayFormState();
}

class _BookedStayFormState extends ConsumerState<_BookedStayForm> {
  final _search = TextEditingController();
  final _code = TextEditingController();
  final _email = TextEditingController();
  Timer? _debounce;
  int _seq = 0;
  bool _searching = false;
  List<PlaceResult> _results = const [];
  PlaceResult? _picked;
  String _name = '';
  late int _day = widget.day;
  late int _nights = widget.nights ?? 1;
  List<PendingAttachment> _files = [];
  bool _fromEmail = false;
  bool _busy = false;
  String _note = '';

  int get _lastNight => widget.answers.nights;
  String get _place => placeOnDay(widget.route, _day);

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _code.dispose();
    _email.dispose();
    super.dispose();
  }

  void _typed(String value) {
    _debounce?.cancel();
    setState(() {});
    if (value.trim().length < 2) {
      setState(() => _results = const []);
      return;
    }
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => _find(value.trim()),
    );
  }

  Future<void> _find(String q) async {
    final seq = ++_seq;
    setState(() => _searching = true);
    try {
      final found = await ref
          .read(plannerRepositoryProvider)
          .searchAround(widget.answers.destination, _place, q);
      if (!mounted || seq != _seq) return;
      final stays = found.results.where((r) => r.kind == 'Stay').toList();
      setState(() => _results = found.fromGoogle ? stays : const []);
    } catch (_) {
      // The typed name still works without search.
      if (mounted && seq == _seq) setState(() => _results = const []);
    } finally {
      if (mounted && seq == _seq) setState(() => _searching = false);
    }
  }

  void _choose(PlaceResult? place, String name) => setState(() {
    _debounce?.cancel();
    _seq++;
    _searching = false;
    _picked = place;
    _name = name;
  });

  Future<void> _read({String text = '', String? dataUrl}) async {
    setState(() => _busy = true);
    final (read, message) = await _readBooking(
      context,
      ref,
      'stay',
      text: text,
      dataUrl: dataUrl,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _note = message;
      if (read == null) return;
      if (read.reference.isNotEmpty) _code.text = read.reference;
      if (read.stayName.isNotEmpty && _name.isEmpty) _name = read.stayName;
      final start = widget.answers.start;
      final from = DateTime.tryParse(read.checkIn);
      final to = DateTime.tryParse(read.checkOut);
      if (from == null || to == null) return;
      final nights = to.difference(from).inDays;
      if (widget.answers.specific && start != null) {
        final day =
            DateTime.utc(from.year, from.month, from.day)
                .difference(DateTime.utc(start.year, start.month, start.day))
                .inDays +
            1;
        if (day < 1 || day > _lastNight) {
          _note =
              'This booking is for ${shortDate(from)}, outside your trip dates. Check the dates before you save.';
          return;
        }
        _day = day;
      }
      _nights = nights.clamp(1, _lastNight - _day + 1);
    });
    // Look the hotel up so it lands on the map.
    if (read != null && read.stayName.isNotEmpty && _picked == null) {
      await _find(read.stayName);
      final first = _results.firstOrNull;
      if (mounted &&
          first != null &&
          first.name.toLowerCase().contains(
            read.stayName.toLowerCase().split(' ').first,
          )) {
        setState(() => _picked = first);
      }
    }
  }

  void _save() {
    final p = _picked;
    Navigator.of(context).pop(
      TripBooking({
        'key': 'stay-${DateTime.now().microsecondsSinceEpoch}',
        'day': _day,
        'kind': 'Stay',
        'title': _name,
        'sub': p != null && p.address.isNotEmpty
            ? (p.address.length > 240 ? p.address.substring(0, 240) : p.address)
            : _place,
        'booking': 'attached',
        'confirmation': _code.text.trim(),
        'details': {'nights': _nights},
        if (p != null && p.fromGoogle) 'place': p.toPlace(),
      }, files: _files),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.answers;
    final typed = _search.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_name.isEmpty) ...[
          TextField(
            controller: _search,
            onChanged: _typed,
            autofocus: !_fromEmail,
            style: Hue.body(15),
            decoration: tripInput(
              'Hotel, hostel or apartment in $_place',
              prefix: const Icon(Icons.search_rounded),
            ),
          ),
          if (_searching) const LinearProgressIndicator(minHeight: 2),
          for (final r in _results)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const KindMark('Stay', size: 36),
              title: Text(r.name, style: Hue.body(14, weight: FontWeight.w700)),
              subtitle: Text(
                r.address,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(12, color: Hue.muted),
              ),
              onTap: () => _choose(r, r.name),
            ),
          if (typed.length >= 2)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.edit_outlined, color: Hue.green),
              title: Text(
                'Use "$typed"',
                style: Hue.body(14, weight: FontWeight.w700, color: Hue.green),
              ),
              subtitle: Text(
                'If it is not in the list, such as an Airbnb',
                style: Hue.body(12, color: Hue.muted),
              ),
              onTap: () => _choose(null, typed),
            ),
          if (!_fromEmail)
            TextButton.icon(
              onPressed: () => setState(() => _fromEmail = true),
              icon: const Icon(
                Icons.auto_awesome_rounded,
                size: 18,
                color: Hue.green,
              ),
              label: Text(
                'Fill it from my confirmation instead',
                style: Hue.body(13, weight: FontWeight.w700, color: Hue.green),
              ),
            ),
        ] else
          HueCard(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const KindMark('Stay', size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_name, style: Hue.body(15, weight: FontWeight.w700)),
                      if (_picked != null)
                        Text(
                          _picked!.address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Hue.body(12, color: Hue.muted),
                        ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => _choose(null, ''),
                  child: Text(
                    'Change',
                    style: Hue.body(
                      13,
                      weight: FontWeight.w700,
                      color: Hue.green,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_fromEmail && _name.isEmpty) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _email,
            onChanged: (_) => setState(() {}),
            minLines: 3,
            maxLines: 6,
            maxLength: 20000,
            style: Hue.body(14),
            decoration: tripInput('Paste the confirmation email here'),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: HueButton(
                  'Read it',
                  secondary: true,
                  busy: _busy,
                  onPressed: _email.text.trim().length < 6
                      ? null
                      : () => _read(text: _email.text.trim()),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: HueButton(
                  'Upload it',
                  secondary: true,
                  icon: Icons.upload_file_rounded,
                  onPressed: _busy
                      ? null
                      : () async {
                          final files = await _pick(context);
                          if (files.isEmpty || !mounted) return;
                          setState(() => _files = [..._files, ...files]);
                          await _read(dataUrl: files.first.dataUrl);
                        },
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _note.isEmpty ? _readNote : _note,
            style: Hue.body(12, color: Hue.muted, height: 1.4),
          ),
        ] else if (_note.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(_note, style: Hue.body(12, color: Hue.green, height: 1.4)),
        ],
        if (_name.isNotEmpty) ...[
          const SizedBox(height: 14),
          HueCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              children: [
                _row(
                  'Check in',
                  HueCounter(
                    text: a.dayLabel(_day),
                    lessLabel: 'Earlier check-in',
                    moreLabel: 'Later check-in',
                    onLess: _day > 1 ? () => setState(() => _day--) : null,
                    onMore: _day < _lastNight
                        ? () => setState(() {
                            _day++;
                            _nights = _nights.clamp(1, _lastNight - _day + 1);
                          })
                        : null,
                  ),
                ),
                const SizedBox(height: 8),
                _row(
                  'Nights',
                  HueCounter(
                    text: '$_nights',
                    lessLabel: 'Fewer nights',
                    moreLabel: 'More nights',
                    onLess: _nights > 1
                        ? () => setState(() => _nights--)
                        : null,
                    onMore: _day + _nights <= _lastNight
                        ? () => setState(() => _nights++)
                        : null,
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'Check out ${a.dayLabel(_day + _nights)}',
                    style: Hue.body(12, color: Hue.muted),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            maxLength: 120,
            style: Hue.body(14),
            decoration: tripInput('', label: 'Reservation ID (optional)'),
          ),
          const SizedBox(height: 10),
          HueButton(
            'Attach the voucher',
            icon: Icons.attach_file_rounded,
            secondary: true,
            onPressed: () async {
              final files = await _pick(context);
              if (mounted) {
                setState(() => _files = [..._files, ...files].take(8).toList());
              }
            },
          ),
          if (_files.isNotEmpty)
            _PickedFiles(
              files: _files,
              onRemove: (f) => setState(() => _files = [..._files]..remove(f)),
            ),
          const SizedBox(height: 14),
          HueButton('Save this stay', onPressed: _save),
        ],
      ],
    );
  }

  Widget _row(String label, Widget child) => Row(
    children: [
      Expanded(
        child: Text(label, style: Hue.body(14, weight: FontWeight.w700)),
      ),
      child,
    ],
  );
}

// ───────────────────────────── Stays to book ─────────────────────────────

final _stayLinksProvider = FutureProvider.autoDispose
    .family<
      List<BookingLink>,
      ({Answers answers, String place, int day, int nights})
    >(
      (ref, k) => ref
          .watch(plannerRepositoryProvider)
          .stayLinks(k.answers, k.place, k.day, k.nights),
    );

/// Stay searches for the nights that have nowhere to sleep yet.
class FindStays extends ConsumerWidget {
  const FindStays({
    super.key,
    required this.answers,
    required this.place,
    required this.day,
    required this.nights,
    this.tripId = '',
  });
  final Answers answers;
  final String place;
  final int day;
  final int nights;
  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (answers: answers, place: place, day: day, nights: nights);
    return ref
        .watch(_stayLinksProvider(key))
        .when(
          loading: () => const HueLoading(height: 160),
          error: (e, _) => HueError(
            error: e,
            onRetry: () => ref.invalidate(_stayLinksProvider(key)),
          ),
          data: (links) => BookWith(
            links: links,
            title: 'Find one on',
            surface: 'find-stay',
            tripId: tripId,
            after: 'Add it below with its confirmation.',
          ),
        );
  }
}

/// Opens sign-in and returns to this screen.
void signInFirst(BuildContext context) {
  final here = GoRouterState.of(context).uri.toString();
  context.push('/login/user?next=${Uri.encodeComponent(here)}');
}
