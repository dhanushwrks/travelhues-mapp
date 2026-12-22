import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_pickers.dart';
import '../trips/attachment_picker.dart';
import 'book_with.dart';
import 'nearby_rail.dart';
import 'place_about.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'travel_booking.dart' show planDayOptions;

const plannerItemKinds = {
  'Flight',
  'Train',
  'Ferry',
  'Stay',
  'Activity',
  'Food',
  'Sight',
  'Commute',
  'Note',
};

Future<void> openExternal(BuildContext context, String url) async {
  final ok = await launchUrl(
    Uri.parse(url),
    mode: LaunchMode.externalApplication,
  );
  if (!ok && context.mounted) hueToast(context, 'Could not open that link');
}

String _date(String ymd) {
  final d = DateTime.tryParse(ymd);
  if (d == null) return ymd;
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${d.day} ${months[d.month - 1]}';
}

// ───────────────────────────── Place search ─────────────────────────────

/// Google places for one day of a plan, biased to that day's stop.
class PlaceSearchPanel extends ConsumerStatefulWidget {
  const PlaceSearchPanel({
    super.key,
    required this.planId,
    required this.day,
    required this.place,
    required this.destination,
    this.date,
    required this.onPick,
  });
  final String planId;
  final int day;
  final String place;
  final String destination;

  /// The date of [day], to say if a place is open then.
  final DateTime? date;
  final Future<void> Function(PlaceResult place) onPick;

  @override
  ConsumerState<PlaceSearchPanel> createState() => _PlaceSearchPanelState();
}

class _PlaceSearchPanelState extends ConsumerState<PlaceSearchPanel> {
  Timer? _debounce;
  String _query = '';
  bool _loading = true;
  Object? _error;
  PlaceSearchResult? _result;
  int _seq = 0;

  /// Names being added or already added, so several can go in at once.
  final _adding = <String>{};
  final _added = <String>{};

  @override
  void initState() {
    super.initState();
    _search('');
  }

  Future<void> _pick(PlaceResult p) async {
    if (_adding.contains(p.name) || _added.contains(p.name)) return;
    setState(() {
      _adding.add(p.name);
      _pickError = '';
    });
    try {
      await widget.onPick(p);
      _added.add(p.name);
    } catch (e) {
      _pickError = '${p.name}: ${hueError(e)}';
    }
    _adding.remove(p.name);
    if (mounted) setState(() {});
  }

  String _pickError = '';

  /// What it is like there, before it goes on the plan.
  void _look(PlaceResult p) => showHueSheet<void>(
    context,
    title: p.name,
    sub: p.address,
    builder: (_, _) => PlaceAbout(
      ask: PlaceAsk(
        placeId: p.placeId,
        name: p.name,
        place: widget.place,
        destination: widget.destination,
        kind: p.kind,
      ),
      date: widget.date,
    ),
    footer: _added.contains(p.name)
        ? null
        : (sheetContext) => HueButton(
            'Add to day ${widget.day}',
            icon: Icons.add_rounded,
            onPressed: () {
              Navigator.of(sheetContext).pop();
              _pick(p);
            },
          ),
  );

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _changed(String value) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => _search(value.trim()),
    );
  }

  Future<void> _search(String q) async {
    final seq = ++_seq;
    setState(() {
      _query = q;
      _loading = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(plannerRepositoryProvider)
          .searchPlaces(widget.planId, widget.day, q);
      if (!mounted || seq != _seq) return;
      setState(() {
        _result = result;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          onChanged: _changed,
          textInputAction: TextInputAction.search,
          onSubmitted: (v) => _search(v.trim()),
          style: Hue.body(14),
          decoration: InputDecoration(
            hintText: 'Search places, food, stays in ${widget.place}',
            prefixIcon: const Icon(Icons.search_rounded),
            filled: true,
            fillColor: Hue.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
              borderSide: const BorderSide(color: Hue.line),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(999),
              borderSide: const BorderSide(color: Hue.line),
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (_query.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              'IDEAS FOR ${widget.place.toUpperCase()}',
              style: Hue.label(),
            ),
          ),
        if (_pickError.isNotEmpty)
          Text(_pickError, style: Hue.body(12, color: Hue.warn)),
        if (_loading)
          const HueLoading(height: 120)
        else if (_error != null)
          HueError(error: _error!, onRetry: () => _search(_query))
        else if (result != null) ...[
          if (result.results.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'No places match. Try another name.',
                style: Hue.body(13, color: Hue.muted),
              ),
            ),
          for (final p in result.results)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: KindMark(
                plannerItemKinds.contains(p.kind) ? p.kind : 'Sight',
                size: 36,
              ),
              title: Text(p.name, style: Hue.body(14, weight: FontWeight.w700)),
              subtitle: Text(
                [
                  if (p.rating != null)
                    '★ ${p.rating!.toStringAsFixed(1)}${p.ratingCount != null ? ' (${p.ratingCount})' : ''}',
                  p.address,
                ].where((e) => e.isNotEmpty).join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(12, color: Hue.muted),
              ),
              trailing: _adding.contains(p.name)
                  ? const SizedBox(
                      width: 48,
                      child: Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  : IconButton(
                      tooltip: _added.contains(p.name)
                          ? '${p.name} is added'
                          : 'Add ${p.name}',
                      onPressed: _added.contains(p.name)
                          ? null
                          : () => _pick(p),
                      icon: Icon(
                        _added.contains(p.name)
                            ? Icons.check_circle_rounded
                            : Icons.add_circle_outline_rounded,
                        color: _added.contains(p.name) ? Hue.green : Hue.link,
                      ),
                    ),
              onTap: () => _look(p),
            ),
          if (_query.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                result.fromGoogle ? 'Places and ratings from Google.' : 'Google search is not available right now; showing our own list.',
                style: Hue.body(11, color: Hue.muted),
              ),
            ),
        ],
      ],
    );
  }
}

/// The body for adding a searched place to a day.
Map<String, dynamic> placeItemBody(int day, PlaceResult p) => {
  'day': day,
  'kind': plannerItemKinds.contains(p.kind) ? p.kind : 'Sight',
  'title': p.name,
  'sub': p.address.length > 240 ? p.address.substring(0, 240) : p.address,
  'source': 'search',
  if (p.fromGoogle) 'place': p.toPlace(),
};

// ───────────────────────────── Item and booking ─────────────────────────────

/// Details for one item: what the place is like first, then the traveler's own
/// booking and its files. [booking] opens on the booking.
Future<void> showItemSheet(
  BuildContext context,
  WidgetRef ref,
  String planId,
  String itemId, {
  bool booking = false,
}) {
  final item = ref
      .read(planProvider(planId))
      .asData
      ?.value
      .days
      .expand((d) => d.items)
      .where((i) => i.id == itemId)
      .firstOrNull;
  return showHueSheet<void>(
    context,
    title: item?.title ?? 'Details',
    sub: item?.sub ?? '',
    builder: (sheetContext, _) =>
        _ItemSheet(planId: planId, itemId: itemId, booking: booking),
  );
}

/// A booking takes its code and tickets with it, so it is always asked.
Future<bool> confirmRemoveBooking(BuildContext context, PlanItem item) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remove ${item.title}?'),
        content: const Text(
          'Its booking code and files are deleted from your plan. The booking itself is not cancelled.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    ) ??
    false;

class _ItemSheet extends ConsumerStatefulWidget {
  const _ItemSheet({
    required this.planId,
    required this.itemId,
    required this.booking,
  });
  final String planId;
  final String itemId;
  final bool booking;

  @override
  ConsumerState<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends ConsumerState<_ItemSheet> {
  TextEditingController? _code;
  TextEditingController? _note;
  bool _busy = false;
  late bool _onBooking = widget.booking;

  /// Asked for once: a guide this item does not have yet.
  bool _guideAsked = false;
  bool _guideLoading = false;

  Future<void> _loadGuide(PlanItem item) async {
    _guideAsked = true;
    _guideLoading = true;
    await _plan.loadGuide(item.id);
    if (mounted) setState(() => _guideLoading = false);
  }

  PlanController get _plan => ref.read(planProvider(widget.planId).notifier);

  @override
  void dispose() {
    _code?.dispose();
    _note?.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() call, [String? done]) async {
    setState(() => _busy = true);
    try {
      await call();
      if (done != null && mounted) hueToast(context, done);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _attach(PlanItem item) async {
    final picked = await pickAttachments();
    if (!mounted) return;
    if (picked.skipped > 0) {
      hueToast(
        context,
        '${picked.skipped} file(s) skipped: PDFs and pictures under 8 MB only',
      );
    }
    for (final f in picked.files) {
      await _run(
        () => _plan.addFile(item.id, f.fileName, f.dataUrl),
        'Attached ${f.fileName}',
      );
    }
  }

  Future<void> _remove(PlanItem item, PlanFile file) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove this file?'),
        content: Text('${file.fileName} is deleted from your trip.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(() => _plan.removeFile(item.id, file.id), 'Removed');
  }

  Future<void> _removeItem(PlanItem item) async {
    if (item.done || item.files.isNotEmpty || item.confirmation.isNotEmpty) {
      final ok = await confirmRemoveBooking(context, item);
      if (!ok || !mounted) return;
    }
    final navigator = Navigator.of(context);
    try {
      setState(() => _busy = true);
      await _plan.removeItem(item.id);
      navigator.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      hueToast(context, hueError(e));
    }
  }

  Future<void> _open(PlanFile file) async {
    try {
      final url = await ref
          .read(plannerRepositoryProvider)
          .fileLink(widget.planId, file.id);
      if (!mounted) return;
      await openExternal(context, mediaUrl(url));
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(planProvider(widget.planId)).asData?.value;
    final item = plan?.days
        .expand((d) => d.items)
        .where((i) => i.id == widget.itemId)
        .firstOrNull;
    if (item == null) return const HueLoading(height: 160);
    _code ??= TextEditingController(text: item.confirmation);
    _note ??= TextEditingController(text: item.note);
    final day = plan!.days.where((d) => d.n == item.day).firstOrNull;
    final about = PlaceAsk(
      placeId: item.place?.placeId ?? '',
      name: item.title,
      place: day?.place ?? '',
      destination: plan.summary.destination,
      kind: item.kind,
    );
    // Notes, transport and flights are not places.
    final isPlace = about.hasGuide || item.kind == 'Stay';
    if (about.hasGuide && item.guide == null && !_guideAsked) _loadGuide(item);
    final when = [
      if (day != null) day.date.isEmpty ? 'Day ${day.n}' : day.label,
      item.time,
    ].where((e) => e.isNotEmpty).join(' at ');
    final details = [
      PlaceAbout(
        ask: about,
        guide: item.guide,
        guideLoading: _guideLoading,
        date: DateTime.tryParse(day?.date ?? ''),
        mapsUrl: item.place?.openUrl ?? '',
      ),
    ];
    if (!plan.canEdit) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(when, style: Hue.body(14, weight: FontWeight.w600)),
          const SizedBox(height: 12),
          if (isPlace) ...details,
          if (isPlace && item.bookAt.isNotEmpty) ...[
            const SizedBox(height: 20),
            _bookWith(item),
          ],
          NearbyItem(plan: plan, item: item, surface: 'item-nearby'),
        ],
      );
    }
    if (!isPlace) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _booking(plan, item),
      );
    }
    final second = item.bookable || item.kind == 'Activity'
        ? 'My booking'
        : 'Day and notes';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HueSegment(
          options: ['About', second],
          value: _onBooking ? second : 'About',
          onChanged: (v) => setState(() => _onBooking = v == second),
        ),
        const SizedBox(height: 16),
        if (_onBooking)
          ..._booking(plan, item)
        else ...[
          InkWell(
            onTap: () => setState(() => _onBooking = true),
            child: Row(
              children: [
                Icon(
                  item.done ? Icons.check_circle_rounded : Icons.event_rounded,
                  size: 20,
                  color: item.done ? Hue.green : Hue.muted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    [
                      when,
                      if (item.done) 'booked',
                    ].where((e) => e.isNotEmpty).join(', '),
                    style: Hue.body(14, weight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ...details,
          if (item.bookAt.isNotEmpty) ...[
            const SizedBox(height: 20),
            _bookWith(item),
          ],
          if (item.kind == 'Stay')
            StaysNear(plan: plan, item: item, surface: 'item-nearby'),
          NearbyItem(
            plan: plan,
            item: item,
            surface: 'item-nearby',
            onAdd: (p) => _run(
              () => _plan.addItem(nearbyItemBody(item.day, p)),
              'Added to day ${item.day}',
            ),
          ),
        ],
      ],
    );
  }

  /// When it is, and the traveler's own booking.
  List<Widget> _booking(PlanView plan, PlanItem item) {
    final mine = item.booking == 'attached';
    final status = switch (item.booking) {
      'booked' =>
        item.partner.isEmpty ? 'Booked' : 'Booked with ${item.partner}',
      'attached' => 'Booked by you',
      'to_book' => 'Not booked yet',
      _ => item.kind == 'Activity' ? 'Not booked yet' : 'Nothing to book',
    };
    return [
      HueDayPicker(
        days: planDayOptions(plan.days),
        value: item.day,
        onChanged: _busy
            ? null
            : (n) => n == item.day
                  ? null
                  : _run(
                      () => _plan.patchItem(item.id, {'day': n}),
                      'Moved to day $n',
                    ),
      ),
      const SizedBox(height: 14),
      TimeField(
        label: item.kind == 'Stay' ? 'Check-in time' : 'Time',
        value: item.time,
        onChanged: (v) => _run(() => _plan.patchItem(item.id, {'time': v})),
      ),
      if (item.bookAt.isNotEmpty) ...[
        const SizedBox(height: 18),
        _bookWith(item),
      ],
      if (item.place case final place?) ...[
        const SizedBox(height: 10),
        HueButton(
          'Open in Google Maps',
          icon: Icons.map_outlined,
          secondary: true,
          onPressed: () => openExternal(context, place.openUrl),
        ),
      ],
      if (item.kind != 'Note') ...[
        const SizedBox(height: 14),
        HueCard(
          color: item.done ? Hue.mint : Hue.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                status,
                style: Hue.body(
                  15,
                  weight: FontWeight.w700,
                  color: item.done ? Hue.green : Hue.ink,
                ),
              ),
              Text(
                item.done
                    ? 'Keep tickets and vouchers here. They need a connection to open, so save a copy on your phone too.'
                    : 'Booked it yourself? Add the code or the ticket and we will mark it booked.',
                style: Hue.body(12, color: Hue.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text('TICKETS AND VOUCHERS', style: Hue.label()),
        const SizedBox(height: 6),
        for (final f in item.files)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              f.isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
              color: Hue.link,
            ),
            title: Text(
              f.fileName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Hue.body(14, weight: FontWeight.w600),
            ),
            subtitle: Text(
              '${(f.sizeBytes / 1024).ceil()} KB',
              style: Hue.body(11, color: Hue.muted),
            ),
            onTap: () => _open(f),
            trailing: IconButton(
              tooltip: 'Remove ${f.fileName}',
              icon: const Icon(Icons.delete_outline_rounded, color: Hue.muted),
              onPressed: _busy ? null : () => _remove(item, f),
            ),
          ),
        HueButton(
          item.files.isEmpty
              ? 'Attach a ticket or voucher'
              : 'Attach another file',
          icon: Icons.attach_file_rounded,
          secondary: true,
          onPressed: _busy ? null : () => _attach(item),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _code,
          style: Hue.body(14),
          decoration: _field('Booking code or PNR'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _note,
          maxLines: 2,
          maxLength: 500,
          style: Hue.body(14),
          decoration: _field('Notes: seat, room, pickup time'),
        ),
        HueButton(
          _busy ? 'Saving' : 'Save',
          onPressed: _busy
              ? null
              : () => _run(
                  () => _plan.patchItem(item.id, {
                    'confirmation': _code!.text.trim(),
                    'note': _note!.text.trim(),
                    if (!item.done && (_code!.text.trim().isNotEmpty))
                      'booking': 'attached',
                  }),
                  'Saved',
                ),
        ),
        if (item.done &&
            (mine || item.booking == 'booked') &&
            (item.price > 0 ||
                item.kind == 'Flight' ||
                item.kind == 'Stay')) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy
                ? null
                : () => _run(
                    () => _plan.setBooking(item.id, 'to_book'),
                    'Moved back to book',
                  ),
            child: Text(
              'Mark as not booked',
              style: Hue.body(13, color: Hue.muted),
            ),
          ),
        ],
      ],
      const SizedBox(height: 4),
      TextButton.icon(
        onPressed: _busy ? null : () => _removeItem(item),
        icon: const Icon(
          Icons.delete_outline_rounded,
          size: 18,
          color: Hue.warn,
        ),
        label: Text(
          'Remove from my plan',
          style: Hue.body(13, weight: FontWeight.w600, color: Hue.warn),
        ),
      ),
    ];
  }

  Widget _bookWith(PlanItem item) => BookWith(
    links: item.bookAt,
    title: switch (item.kind) {
      'Activity' => 'Book it on',
      'Flight' => 'Compare on',
      'Stay' => 'Find one on',
      _ => 'Tickets and tours',
    },
    surface: 'item',
    tripId: widget.planId,
    itemId: item.id,
    after: 'Add the code or the ticket below and we keep it with your trip.',
  );

  InputDecoration _field(String hint) => InputDecoration(
    hintText: hint,
    filled: true,
    fillColor: Hue.white,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: Hue.line),
    ),
  );
}

// ───────────────────────────── Entry rules ─────────────────────────────

const _passportNames = {
  'IN': 'an Indian',
  'AE': 'a UAE',
  'GB': 'a British',
  'US': 'a US',
  'SG': 'a Singapore',
  'AU': 'an Australian',
  'CA': 'a Canadian',
};

String _passportName(String code) => _passportNames[code] ?? 'a $code';

/// Headline, summary, passport and sources for a destination's entry rules.
class EntryHeader extends StatelessWidget {
  const EntryHeader({super.key, required this.entry});
  final EntryInfo entry;

  @override
  Widget build(BuildContext context) {
    return HueCard(
      color: entry.specific ? Hue.mint : Hue.blush,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            entry.headline,
            style: Hue.display(
              20,
              color: entry.specific ? Hue.green : Hue.rust,
            ),
          ),
          const SizedBox(height: 4),
          Text(entry.summary, style: Hue.body(13, height: 1.45)),
          const SizedBox(height: 8),
          Text(
            entry.passportAssumed
                ? 'Shown for an Indian passport. Set your passport country in Me if yours is different.'
                : 'For ${_passportName(entry.passport)} passport.',
            style: Hue.body(12, color: Hue.muted),
          ),
          Text(
            'Checked on ${_date(entry.checkedOn)}. Rules change: confirm on the official sites.',
            style: Hue.body(12, color: Hue.muted),
          ),
          for (final s in entry.sources)
            TextButton.icon(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                alignment: Alignment.centerLeft,
              ),
              onPressed: () => openExternal(context, s.url),
              icon: const Icon(
                Icons.open_in_new_rounded,
                size: 16,
                color: Hue.link,
              ),
              label: Text(
                s.label,
                style: Hue.body(13, weight: FontWeight.w600, color: Hue.link),
              ),
            ),
        ],
      ),
    );
  }
}

/// How much money to take. The amount a day is ours to start with and the
/// traveler's to change; nothing here is a price or a rate.
class SpendingGuide extends StatefulWidget {
  const SpendingGuide({
    super.key,
    required this.perDay,
    required this.days,
    required this.people,
  });
  final double perDay;
  final int days;
  final int people;

  @override
  State<SpendingGuide> createState() => _SpendingGuideState();
}

class _SpendingGuideState extends State<SpendingGuide> {
  static const _step = 500.0;
  late double _perDay = widget.perDay;

  @override
  Widget build(BuildContext context) {
    final total = _perDay * widget.days * widget.people;
    // Rounded: this is a guide, not a sum to the rupee.
    final cash = (total * 0.4 / 1000).ceil() * 1000.0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Hue.mint,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'About ${formatInr(total)} to spend',
            style: Hue.body(16, weight: FontWeight.w700, color: Hue.green),
          ),
          const SizedBox(height: 2),
          Text(
            '${widget.days} ${widget.days == 1 ? 'day' : 'days'}, ${widget.people} ${widget.people == 1 ? 'person' : 'people'}. Try ${formatInr(cash)} in cash and the rest on a card.',
            style: Hue.body(13, color: Hue.green, height: 1.4),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Each person, each day',
                  style: Hue.body(13, color: Hue.link),
                ),
              ),
              HueCounter(
                text: formatInr(_perDay),
                lessLabel: 'Spend less a day',
                moreLabel: 'Spend more a day',
                onLess: _perDay > _step
                    ? () => setState(() => _perDay -= _step)
                    : null,
                onMore: _perDay < 50000
                    ? () => setState(() => _perDay += _step)
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Our rough guide for food, getting around and tickets. Flights and stays are not in it.',
            style: Hue.body(12, color: Hue.link, height: 1.4),
          ),
        ],
      ),
    );
  }
}

/// The before-you-go list: each rule opens to its steps and official links.
class EntryChecklist extends StatelessWidget {
  const EntryChecklist({
    super.key,
    required this.checks,
    this.onToggle,
    this.tripId = '',
  });
  final String tripId;
  final List<PlanCheck> checks;
  final void Function(PlanCheck check, bool done)? onToggle;

  @override
  Widget build(BuildContext context) {
    return HueCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Column(
        children: [
          for (var i = 0; i < checks.length; i++)
            Container(
              decoration: BoxDecoration(
                border: i == 0
                    ? null
                    : const Border(top: BorderSide(color: Hue.hair)),
              ),
              child: Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  key: PageStorageKey('check-${checks[i].id}'),
                  tilePadding: const EdgeInsets.symmetric(horizontal: 8),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 12, 12),
                  leading: onToggle == null
                      ? Icon(
                          checks[i].urgent
                              ? Icons.priority_high_rounded
                              : Icons.check_circle_outline_rounded,
                          color: checks[i].urgent ? Hue.orange : Hue.link,
                        )
                      : Checkbox(
                          value: checks[i].done,
                          activeColor: Hue.brand,
                          onChanged: (v) => onToggle!(checks[i], v ?? false),
                        ),
                  title: Text(
                    checks[i].title + (checks[i].optional ? ' (optional)' : ''),
                    style: Hue.body(14, weight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    [
                      checks[i].sub,
                      if (checks[i].opensOn.isNotEmpty &&
                          checks[i].dueOn.isNotEmpty)
                        'Do it ${_date(checks[i].opensOn)} to ${_date(checks[i].dueOn)}'
                      else if (checks[i].dueOn.isNotEmpty)
                        'By ${_date(checks[i].dueOn)}',
                    ].join(' · '),
                    style: Hue.body(
                      12,
                      color: checks[i].urgent && !checks[i].done
                          ? Hue.orange
                          : Hue.muted,
                    ),
                  ),
                  children: [
                    for (var s = 0; s < checks[i].steps.length; s++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 22,
                              child: Text(
                                '${s + 1}.',
                                style: Hue.body(13, weight: FontWeight.w700),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                checks[i].steps[s],
                                style: Hue.body(13, height: 1.45),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (checks[i].spending case final money?) ...[
                      const SizedBox(height: 8),
                      SpendingGuide(
                        perDay: money.perDay,
                        days: money.days,
                        people: money.people,
                      ),
                    ],
                    if (checks[i].partners.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      BookWith(
                        links: checks[i].partners,
                        title: 'Get it from',
                        surface: 'before-you-go',
                        tripId: tripId,
                      ),
                    ],
                    for (final link in checks[i].links)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          style: TextButton.styleFrom(padding: EdgeInsets.zero),
                          onPressed: () => openExternal(context, link.url),
                          icon: const Icon(
                            Icons.open_in_new_rounded,
                            size: 16,
                            color: Hue.link,
                          ),
                          label: Text(
                            link.label,
                            style: Hue.body(
                              13,
                              weight: FontWeight.w600,
                              color: Hue.link,
                            ),
                          ),
                        ),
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

/// Visa and entry for a destination, outside a plan (Home's quick action).
Future<void> showEntrySheet(BuildContext context, String destination) {
  final place = destination.isEmpty ? 'Thailand' : destination;
  return showHueSheet<void>(
    context,
    title: 'Visa and entry: $place',
    builder: (sheetContext, _) => Consumer(
      builder: (context, ref, _) => ref
          .watch(entryProvider(place))
          .when(
            loading: () => const HueLoading(height: 200),
            error: (e, _) => HueError(
              error: e,
              onRetry: () => ref.invalidate(entryProvider(place)),
            ),
            data: (entry) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                EntryHeader(entry: entry),
                const SizedBox(height: 12),
                EntryChecklist(checks: entry.rules),
              ],
            ),
          ),
    ),
  );
}
