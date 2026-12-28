import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import 'booking_card.dart';
import 'found_bookings.dart';
import 'planner_models.dart';
import 'planner_repository.dart';

/// What was in one forwarded email: check it, pick the trip, add it.
class FoundBookingScreen extends ConsumerStatefulWidget {
  const FoundBookingScreen({super.key, required this.id, this.planId = ''});
  final String id;

  /// The trip they came from.
  final String planId;

  @override
  ConsumerState<FoundBookingScreen> createState() => _FoundBookingScreenState();
}

class _FoundBookingScreenState extends ConsumerState<FoundBookingScreen> {
  FoundMail? _mail;
  Object? _error;
  List<BookingDraft> _rows = const [];
  String _plan = '';
  bool _moveStart = false;
  bool _busy = false;
  String _note = '';

  PlannerRepository get _repo => ref.read(plannerRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load(widget.planId);
  }

  /// With the days worked out for [planId]; what was typed already stays.
  Future<void> _load(String planId) async {
    setState(() {
      _error = null;
      _busy = _mail != null;
    });
    try {
      final mail = await _repo.foundMail(widget.id, planId: planId);
      if (!mounted) return;
      final typed = _rows;
      final all = mail.bookings.every((b) => b.duplicate);
      setState(() {
        _busy = false;
        _note = '';
        _mail = mail;
        _plan = mail.planId;
        _moveStart = mail.startDate.isNotEmpty && _flexible(mail.planId);
        _rows = [
          for (final b in mail.bookings)
            BookingDraft(b)..keep = !b.duplicate || all,
        ];
        for (final (i, old) in typed.indexed) {
          if (i >= _rows.length) break;
          final now = _rows[i];
          now.edit = old.edit;
          if (!now.booking.duplicate) now.keep = old.keep;
          now.booking
            ..title = old.booking.title
            ..time = old.booking.time
            ..endTime = old.booking.endTime
            ..nights = old.booking.nights
            ..reference = old.booking.reference;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (_mail == null) {
          _error = e;
        } else {
          _note = hueError(e);
        }
      });
    }
  }

  /// A trip without dates gets them from the booking, unless they say no.
  bool _flexible(String planId) =>
      ref
          .read(myPlansProvider)
          .value
          ?.where((p) => p.id == planId)
          .firstOrNull
          ?.flexible ??
      false;

  /// The day a booking lands on. -1: its date decides. 0: they have to say.
  int _dayOf(BookingDraft r) =>
      _plan.isEmpty || (_moveStart && !r.ownDay && r.booking.date.isNotEmpty)
      ? -1
      : r.booking.day;

  OnTrip? _replaces(BookingDraft r) {
    final old = r.booking.existing;
    return _mail?.change == 'changed' && old?.planId == _plan ? old : null;
  }

  void _refresh(ProviderContainer app, Iterable<String> plans) {
    app
      ..invalidate(foundInboxProvider)
      ..invalidate(myPlansProvider);
    for (final id in plans) {
      if (id.isNotEmpty) app.invalidate(planProvider(id));
    }
  }

  /// Goes on to the trip, or back, and offers to take it back from there.
  void _leave(String message, {String plan = '', String token = ''}) {
    // This page is gone when they tap Undo.
    final app = ProviderScope.containerOf(context, listen: false);
    final root = Navigator.of(context, rootNavigator: true).context;
    final repo = _repo;
    final id = widget.id;
    _refresh(app, [plan]);
    if (plan.isNotEmpty && plan != widget.planId) {
      context.pushReplacement('/trips/plan/$plan?tab=bookings');
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go('/trips');
    }
    hueToast(
      root,
      message,
      action: 'Undo',
      onAction: () async {
        try {
          if (token.isNotEmpty) await repo.undo(plan, token);
          await repo.reopenFound(id);
        } catch (e) {
          if (root.mounted) hueToast(root, hueError(e));
        }
        _refresh(app, [plan]);
      },
    );
  }

  Future<void> _add() async {
    final kept = _rows.where((r) => r.keep).toList();
    final lost = kept.where((r) => _dayOf(r) == 0).firstOrNull;
    if (lost != null) {
      setState(() {
        lost.edit = true;
        _note =
            'Pick the day for ${lost.booking.title.isEmpty ? 'this booking' : lost.booking.title}.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _note = '';
    });
    try {
      final done = await _repo.confirmFound(widget.id, _plan, [
        for (final r in kept)
          {
            ...r.booking.toJson(),
            // The date decides unless the traveler said otherwise.
            if (_dayOf(r) < 0) 'day': 0 else 'date': '',
            'itemId': ?_replaces(r)?.itemId,
          },
      ], startDate: _moveStart ? _mail!.startDate : '');
      if (!mounted) return;
      _leave(
        kept.length == 1
            ? (_replaces(kept.first) == null
                  ? 'Booking added'
                  : 'Booking updated')
            : '${kept.length} bookings added',
        plan: _plan,
        token: done.undo,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _note = hueError(e);
      });
    }
  }

  Future<void> _dismiss(String message) async {
    setState(() => _busy = true);
    try {
      await _repo.dismissFound(widget.id);
      if (mounted) _leave(message);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _note = hueError(e);
      });
    }
  }

  /// Takes cancelled bookings off their trips. Codes and tickets go along, so
  /// it asks first.
  Future<void> _remove(List<OnTrip> items) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          items.length == 1
              ? 'Remove ${items.first.title}?'
              : 'Remove ${items.length} bookings?',
        ),
        content: const Text(
          'The booking code and files are deleted from your trip and cannot be brought back.',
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
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final app = ProviderScope.containerOf(context, listen: false);
    final root = Navigator.of(context, rootNavigator: true).context;
    try {
      for (final i in items) {
        await _repo.removeItem(i.planId, i.itemId);
      }
      await _repo.dismissFound(widget.id);
      if (!mounted) return;
      _refresh(app, {for (final i in items) i.planId});
      context.canPop() ? context.pop() : context.go('/trips');
      if (!root.mounted) return;
      hueToast(
        root,
        items.length == 1
            ? 'Removed ${items.first.title}'
            : 'Removed ${items.length} bookings',
      );
    } catch (e) {
      if (!mounted) return;
      _refresh(app, {for (final i in items) i.planId});
      setState(() {
        _busy = false;
        _note = hueError(e);
      });
      await _load(_plan);
    }
  }

  void _newTrip() {
    final t = _mail?.newTrip;
    context.push(
      Uri(
        path: '/trips/new',
        queryParameters: {
          if (t != null) ...{
            'to': t.countries,
            'from': t.startDate,
            'until': t.endDate,
            if (_been(_mail!)) 'past': '1',
          },
          'found': widget.id,
        },
      ).toString(),
    );
  }

  Future<void> _change() async {
    final picked = await showHueSheet<String>(
      context,
      title: 'Which trip is it for?',
      builder: (sheet, _) => _Trips(
        mail: _mail!,
        picked: _plan,
        onPick: (id) => Navigator.pop(sheet, id),
      ),
    );
    if (!mounted || picked == null || picked == _plan) return;
    picked.isEmpty ? _newTrip() : await _load(picked);
  }

  @override
  Widget build(BuildContext context) {
    final mail = _mail;
    if (mail == null) {
      return HuePage(
        back: true,
        title: 'Your booking',
        children: [
          if (_error case final e?)
            HueError(error: e, onRetry: () => _load(widget.planId))
          else ...const [HueLoading(height: 90), HueLoading(height: 130)],
        ],
      );
    }
    return HuePage(
      back: true,
      title: switch (mail) {
        FoundMail(unreadable: true) => 'We could not read this one',
        FoundMail(cancelled: true) => 'Cancelled',
        FoundMail(change: 'changed') => 'Your booking changed',
        _ =>
          mail.bookings.length == 1
              ? 'Check your booking'
              : 'Check your bookings',
      },
      sub: [
        if (mail.receivedAt case final at?)
          'From the email you sent on ${shortDate(at)}',
      ].join(),
      footer: _asks(mail) ? _footer(mail) : null,
      children: [
        if (mail.unreadable)
          ..._unreadable(mail)
        else if (mail.cancelled)
          ..._cancelled(mail)
        else if (_onTrip)
          ..._already(mail)
        else
          ..._review(mail),
        if (_note.isNotEmpty && !_asks(mail)) _problem(),
      ],
    );
  }

  /// There is something to add.
  bool _asks(FoundMail mail) => !mail.unreadable && !mail.cancelled && !_onTrip;

  Widget _problem() => Semantics(
    liveRegion: true,
    child: Text(_note, style: Hue.body(14, color: Hue.warn, height: 1.4)),
  );

  /// It is about a trip that is over, and not in the app yet.
  bool _been(FoundMail mail) {
    final end = mail.newTrip?.endDate ?? '';
    return end.isNotEmpty && end.compareTo(ymd(DateTime.now())) < 0;
  }

  /// Every booking in it is on a trip, just like this.
  bool get _onTrip =>
      _rows.isNotEmpty && _rows.every((r) => r.booking.duplicate);

  Widget _footer(FoundMail mail) {
    final kept = _rows.where((r) => r.keep).toList();
    final fresh = _plan.isEmpty && mail.newTrip != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_note.isNotEmpty) ...[_problem(), const SizedBox(height: 10)],
        if (fresh)
          HueButton(
            '${_been(mail) ? 'Add your past' : 'Start a'} ${joinNames(mail.newTrip!.countries)} trip',
            icon: Icons.add_rounded,
            onPressed: _busy ? null : _newTrip,
          )
        else
          HueButton(
            _plan.isEmpty
                ? 'Pick a trip first'
                : mail.change == 'changed' &&
                      kept.any((r) => _replaces(r) != null)
                ? 'Update my trip'
                : 'Add to trip',
            busy: _busy,
            onPressed:
                _plan.isNotEmpty &&
                    kept.isNotEmpty &&
                    kept.every((r) => r.booking.title.trim().isNotEmpty)
                ? _add
                : null,
          ),
        TextButton(
          onPressed: _busy ? null : () => _dismiss('Dismissed'),
          child: Text(
            'Not mine, dismiss',
            style: Hue.body(14, weight: FontWeight.w700, color: Hue.ink2),
          ),
        ),
      ],
    );
  }

  List<Widget> _review(FoundMail mail) {
    final plan = _plan.isEmpty ? null : ref.watch(planProvider(_plan)).value;
    final days = plan?.days ?? const <PlanDay>[];
    return [
      if (_plan.isEmpty) _which(mail),
      if (_plan.isNotEmpty)
        HueCard(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          onTap: _busy ? null : _change,
          child: Row(
            children: [
              Icon(Icons.luggage_outlined, color: Hue.green),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Trip', style: Hue.body(13, color: Hue.muted)),
                    Text(
                      plan?.summary.title ?? mail.tripTitle,
                      style: Hue.body(16, weight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: _busy ? null : _change,
                child: Text(
                  'Change',
                  style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
                ),
              ),
            ],
          ),
        ),
      if (_plan.isNotEmpty && mail.startDate.isNotEmpty && plan != null)
        HueCard(
          color: Hue.blush,
          padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
          child: HueSwitchRow(
            title: 'Start the trip on ${mail.startLabel}',
            sub: plan.summary.flexible
                ? 'Your trip has no dates yet. This sets them.'
                : 'This booking is before your trip starts.',
            value: _moveStart,
            onChanged: (v) => setState(() => _moveStart = v),
          ),
        ),
      if (mail.change == 'changed' &&
          _plan.isNotEmpty &&
          _rows.every((r) => _replaces(r) == null))
        Text(
          'We could not find the old booking on this trip, so this is added as a new one.',
          style: Hue.body(14, color: Hue.ink2, height: 1.4),
        ),
      for (final r in _rows)
        BookingCard(
          key: ObjectKey(r.booking),
          row: r,
          many: _rows.length > 1,
          // While the trip loads its days are not known yet.
          day: days.isEmpty ? -1 : _dayOf(r),
          days: days,
          note: switch (_replaces(r)) {
            final old? => 'Replaces ${old.title} on day ${old.day}',
            _ => r.booking.duplicate ? 'Already on your trip' : '',
          },
          onChanged: () => setState(() => _note = ''),
        ),
      if (mail.fileName.isNotEmpty)
        Row(
          children: [
            Icon(Icons.attach_file_rounded, size: 20, color: Hue.link),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${mail.fileName}, saved with the booking',
                style: Hue.body(13, color: Hue.ink2, height: 1.4),
              ),
            ),
          ],
        ),
    ];
  }

  /// The trips that fit, or the first few; the rest are one tap away.
  Widget _which(FoundMail mail) {
    final fits = mail.trips.where((t) => t.fits).toList();
    final near = fits.isNotEmpty
        ? fits
        : mail.newTrip == null
        ? mail.trips.take(3).toList()
        : const <TripOption>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          mail.newTrip != null
              ? 'You have no trip for this yet'
              : mail.trips.isEmpty
              ? 'Make a trip first, then add it'
              : 'Which trip is it for?',
          style: Hue.display(20),
        ),
        const SizedBox(height: 10),
        for (final t in near)
          _TripRow(trip: t, picked: false, onTap: () => _load(t.id)),
        if (mail.trips.isEmpty && mail.newTrip == null)
          HueButton(
            'Make a new trip',
            icon: Icons.add_rounded,
            secondary: true,
            onPressed: _newTrip,
          )
        else if (mail.trips.length > near.length)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: _busy ? null : _change,
              child: Text(
                near.isEmpty ? 'Put it on one of my trips' : 'Another trip',
                style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
              ),
            ),
          ),
      ],
    );
  }

  List<Widget> _already(FoundMail mail) => [
    Text(
      mail.bookings.length == 1
          ? 'This is on your trip already. There is nothing to do.'
          : 'These are on your trip already. There is nothing to do.',
      style: Hue.body(15, height: 1.45),
    ),
    for (final b in mail.bookings) _Plain(booking: b),
    HueButton('Got it', busy: _busy, onPressed: () => _dismiss('Dismissed')),
  ];

  List<Widget> _cancelled(FoundMail mail) {
    final on = [for (final b in mail.bookings) ?b.existing];
    return [
      Text(
        on.isEmpty
            ? 'We could not find it on your trips, so there is nothing to change.'
            : 'The email says this is cancelled. Take it off your trip?',
        style: Hue.body(15, height: 1.45),
      ),
      for (final b in mail.bookings) _Plain(booking: b),
      if (on.isNotEmpty)
        HueButton(
          'Remove from my trip',
          busy: _busy,
          onPressed: () => _remove(on),
        ),
      if (on.isEmpty)
        HueButton('Got it', busy: _busy, onPressed: () => _dismiss('Dismissed'))
      else
        TextButton(
          onPressed: _busy ? null : () => _dismiss('Kept on your trip'),
          child: Text(
            'Keep it on my trip',
            style: Hue.body(14, weight: FontWeight.w700, color: Hue.ink2),
          ),
        ),
    ];
  }

  List<Widget> _unreadable(FoundMail mail) {
    void add(String id) => id.isEmpty
        ? _newTrip()
        : context.push('/trips/plan/$id?tab=bookings&add=1');
    return [
      Text(
        'We found no booking in the email. Upload the ticket or type it in instead.',
        style: Hue.body(15, height: 1.45),
      ),
      if (widget.planId.isNotEmpty)
        HueButton('Add it myself', onPressed: () => add(widget.planId))
      else ...[
        Text('Which trip is it for?', style: Hue.display(20)),
        _Trips(mail: mail, picked: '', onPick: add),
      ],
      TextButton(
        onPressed: _busy ? null : () => _dismiss('Dismissed'),
        child: Text(
          'Dismiss this email',
          style: Hue.body(14, weight: FontWeight.w700, color: Hue.ink2),
        ),
      ),
    ];
  }
}

/// A booking to read, not to change.
class _Plain extends StatelessWidget {
  const _Plain({required this.booking});
  final FoundBooking booking;

  @override
  Widget build(BuildContext context) {
    final on = booking.existing;
    return BookingCard(
      row: BookingDraft(booking),
      many: false,
      day: -1,
      days: const [],
      locked: true,
      note: on == null ? '' : 'On your trip, day ${on.day}',
      onChanged: () {},
    );
  }
}

/// Trips to pick from, the ones that fit first. '' means a new one.
class _Trips extends StatelessWidget {
  const _Trips({
    required this.mail,
    required this.picked,
    required this.onPick,
  });
  final FoundMail mail;
  final String picked;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final t in mail.trips)
        _TripRow(trip: t, picked: t.id == picked, onTap: () => onPick(t.id)),
      HueButton(
        'Make a new trip',
        icon: Icons.add_rounded,
        secondary: true,
        onPressed: () => onPick(''),
      ),
    ],
  );
}

class _TripRow extends StatelessWidget {
  const _TripRow({
    required this.trip,
    required this.picked,
    required this.onTap,
  });
  final TripOption trip;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: HueCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Text(
              trip.title,
              style: Hue.body(15, weight: FontWeight.w700),
            ),
          ),
          if (trip.fits)
            HueBadge('Dates fit', bg: Hue.mint, fg: Hue.green),
          const SizedBox(width: 6),
          Icon(
            picked ? Icons.check_rounded : Icons.chevron_right_rounded,
            color: picked ? Hue.green : Hue.muted,
          ),
        ],
      ),
    ),
  );
}
