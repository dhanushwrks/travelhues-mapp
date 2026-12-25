import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/private_box.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'trip_offline.dart' show isOffline;

/// A trip somebody wants on this phone: its days, packing list, journal and
/// every ticket, sealed like the other private files. A trip that was only
/// opened keeps a copy too, but without its tickets.
class SavedTrip {
  const SavedTrip({required this.at, this.files = const [], this.missing = 0});
  final DateTime at;

  /// Tickets on this phone.
  final List<String> files;

  /// Tickets that did not come.
  final int missing;

  Map<String, dynamic> toJson() => {
    'at': at.toUtc().toIso8601String(),
    'files': files,
    'missing': missing,
  };
  static SavedTrip? maybe(Object? raw) {
    if (raw is! Map) return null;
    final at = DateTime.tryParse('${raw['at']}');
    if (at == null) return null;
    return SavedTrip(
      at: at.toLocal(),
      files: [for (final f in raw['files'] as List? ?? const []) '$f'],
      missing: raw['missing'] is int ? raw['missing'] as int : 0,
    );
  }

  /// "3 tickets" for under the switch.
  String get tickets => switch (files.length) {
    0 => '',
    1 => '1 ticket',
    final n => '$n tickets',
  };
}

typedef SavedState = ({
  Map<String, SavedTrip> trips,

  /// The trip that is being saved now, and how far it is.
  String busy,
  double done,

  /// Why the last one was not saved.
  String error,
});

final savedTripsProvider = NotifierProvider<SavedTrips, SavedState>(
  SavedTrips.new,
);

String _ticket(String fileId) => 'ticket-$fileId';

class SavedTrips extends Notifier<SavedState> {
  /// Read by the box itself too: what is saved is never thrown away as old.
  static const index = savedTripsFile;

  /// Coming back to the app does not fetch everything again each time.
  static const _again = Duration(hours: 1);

  late Future<void> ready;

  PrivateBox get _box => ref.read(privateBoxProvider);
  PlannerRepository get _repo => ref.read(plannerRepositoryProvider);

  @override
  SavedState build() {
    ready = _load();
    return (trips: const {}, busy: '', done: 0, error: '');
  }

  Future<void> _load() async {
    final raw = await _box.readJson(index);
    if (!ref.mounted || raw is! Map) return;
    _set(
      trips: {
        for (final e in raw.entries) '${e.key}': ?SavedTrip.maybe(e.value),
        ...state.trips,
      },
    );
  }

  void _set({
    Map<String, SavedTrip>? trips,
    String? busy,
    double? done,
    String? error,
  }) {
    if (!ref.mounted) return;
    state = (
      trips: trips ?? state.trips,
      busy: busy ?? state.busy,
      done: done ?? state.done,
      error: error ?? state.error,
    );
  }

  Future<void> _write() => _box.writeJson(index, {
    for (final e in state.trips.entries) e.key: e.value.toJson(),
  });

  /// Fetches everything again. True: it is all on the phone.
  Future<bool> save(String planId, {bool quiet = false}) async {
    await ready;
    if (!ref.mounted || state.busy.isNotEmpty) return false;
    _set(busy: planId, done: 0.05, error: '');
    try {
      final plan = await _repo.saveCopy(planId);
      _set(done: 0.3);
      await _extras(planId, begun: plan.summary.hasBegun());
      _set(done: 0.45);
      final files = {
        for (final d in plan.days)
          for (final i in d.items)
            for (final f in i.files) f.id,
        for (final c in plan.checks)
          for (final f in c.files) f.id,
      }.toList();
      final had = state.trips[planId]?.files ?? const <String>[];
      final got = <String>[];
      for (final (i, id) in files.indexed) {
        // A ticket never changes: another one has another id.
        if (had.contains(id) || await _fetch(planId, id)) got.add(id);
        _set(done: 0.45 + 0.55 * (i + 1) / files.length);
      }
      if (!ref.mounted) return false;
      for (final id in had) {
        if (!got.contains(id)) await _box.remove(_ticket(id));
      }
      _set(
        trips: {
          ...state.trips,
          planId: SavedTrip(
            at: DateTime.now(),
            files: got,
            missing: files.length - got.length,
          ),
        },
      );
      await _write();
      return true;
    } catch (e) {
      if (!quiet) {
        _set(
          error: isOffline(e)
              ? 'Connect to the internet once to save this trip.'
              : hueError(e),
        );
      }
      return false;
    } finally {
      _set(busy: '', done: 0);
    }
  }

  /// The trip is worth keeping without these.
  Future<void> _extras(String planId, {required bool begun}) async {
    for (final get in [
      () => _repo.reach(),
      () => _repo.packing(planId),
      if (begun) () => _repo.journal(planId),
    ]) {
      try {
        await get();
      } catch (_) {
        // The next one.
      }
    }
  }

  Future<bool> _fetch(String planId, String fileId) async {
    try {
      final bytes = await _repo.fileBytes(planId, fileId);
      if (bytes.isEmpty) return false;
      await _box.write(_ticket(fileId), bytes);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// A ticket on this phone, or null.
  Future<Uint8List?> ticket(String planId, String fileId) async {
    await ready;
    final has = state.trips[planId]?.files.contains(fileId) ?? false;
    return has ? _box.read(_ticket(fileId)) : null;
  }

  /// Off this phone. The trip itself stays.
  Future<void> forget(String planId) async {
    await ready;
    final trip = state.trips[planId];
    if (trip == null) return;
    _set(
      trips: {
        for (final e in state.trips.entries)
          if (e.key != planId) e.key: e.value,
      },
      error: '',
    );
    await _write();
    for (final id in trip.files) {
      await _box.remove(_ticket(id));
    }
  }

  /// Signed out: the files are already gone.
  void empty() => _set(trips: const {}, error: '');

  /// What was changed or added since, when the app comes to the front.
  Future<void> refresh() async {
    await ready;
    if (!ref.mounted || ref.read(sessionProvider).value == null) return;
    final now = DateTime.now();
    for (final e in state.trips.entries.toList()) {
      if (now.difference(e.value.at) < _again) continue;
      if (!await save(e.key, quiet: true)) return;
    }
  }
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _day(DateTime at) => DateUtils.isSameDay(at, DateTime.now())
    ? 'today'
    : '${at.day} ${_months[at.month - 1]}';

/// "Save for offline" with its progress, for the menu of a trip.
class SaveTripCard extends ConsumerWidget {
  const SaveTripCard({super.key, required this.planId});
  final String planId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(savedTripsProvider);
    final trip = s.trips[planId];
    final busy = s.busy == planId;
    final saved = trip != null;
    final saver = ref.read(savedTripsProvider.notifier);
    final sub = busy
        ? 'Saving to your phone'
        : trip == null
        ? 'Days, tickets and packing list, to open without internet'
        : [
            trip.tickets,
            'Updated ${_day(trip.at)}',
          ].where((t) => t.isNotEmpty).join(' · ');
    return HueCard(
      color: saved && !busy ? Hue.mint : null,
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                saved && !busy
                    ? Icons.download_done_rounded
                    : Icons.download_for_offline_outlined,
                size: 24,
                color: saved ? Hue.green : Hue.link,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      saved && !busy ? 'Saved for offline' : 'Save for offline',
                      style: Hue.body(15, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      style: Hue.body(13, color: Hue.muted, height: 1.35),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                label: 'Save for offline',
                child: Switch.adaptive(
                  value: saved || busy,
                  activeTrackColor: Hue.brand,
                  onChanged: s.busy.isNotEmpty
                      ? null
                      : (on) => on ? saver.save(planId) : saver.forget(planId),
                ),
              ),
            ],
          ),
          HueFold(
            open: busy,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 12, 4, 0),
              child: HueProgress(s.done, fill: Hue.green),
            ),
          ),
          if (s.error.isNotEmpty && !busy)
            _line(s.error, Hue.warn)
          else if (trip != null && trip.missing > 0 && !busy)
            _line(
              '${trip.missing} ${trip.missing == 1 ? 'ticket was' : 'tickets were'} not saved. Turn this off and on to try again.',
              Hue.warn,
            )
          else if (saved && !busy)
            _line(
              'Kept up to date while you are online. Maps, place photos and prices still need a connection.',
              Hue.ink2,
            ),
        ],
      ),
    );
  }

  Widget _line(String text, Color color) => Padding(
    padding: const EdgeInsets.only(top: 10, right: 4),
    child: Text(text, style: Hue.body(12, color: color, height: 1.4)),
  );
}

/// Draws the pages of a PDF with what the phone already has.
class PdfPages {
  const PdfPages();
  static const _channel = MethodChannel('travelhues/pdf');

  /// [total] can be more than the pages that were drawn.
  Future<({List<Uint8List> pages, int total})> draw(Uint8List pdf) async {
    final r = await _channel.invokeMapMethod<String, Object?>('pages', pdf);
    return (
      pages: [for (final p in r?['pages'] as List? ?? const []) p as Uint8List],
      total: r?['total'] as int? ?? 0,
    );
  }
}

final pdfPagesProvider = Provider<PdfPages>((_) => const PdfPages());

/// A saved ticket, without a connection and without leaving the app.
class TicketScreen extends ConsumerStatefulWidget {
  const TicketScreen({super.key, required this.file, required this.bytes});
  final PlanFile file;
  final Uint8List bytes;

  static Future<void> open(
    BuildContext context,
    PlanFile file,
    Uint8List bytes,
  ) => Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      builder: (_) => TicketScreen(file: file, bytes: bytes),
    ),
  );

  @override
  ConsumerState<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends ConsumerState<TicketScreen> {
  late final Future<({List<Uint8List> pages, int total})> _pages =
      widget.file.isPdf
      ? ref.read(pdfPagesProvider).draw(widget.bytes)
      : Future.value((pages: [widget.bytes], total: 1));

  Future<void> _share() async {
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(widget.bytes, mimeType: widget.file.mimeType)],
        fileNameOverrides: [widget.file.fileName],
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Hue.ground,
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                HueRoundButton(
                  icon: Icons.arrow_back_ios_new_rounded,
                  label: 'Back',
                  onTap: () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.file.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.body(16, weight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 12),
                HueRoundButton(
                  icon: Icons.ios_share_rounded,
                  label: 'Open in another app',
                  onTap: _share,
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder(
              future: _pages,
              builder: (context, s) {
                final got = s.data;
                if (s.hasError || (got != null && got.pages.isEmpty)) {
                  return _failed();
                }
                if (got == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                return _show(got.pages, got.total);
              },
            ),
          ),
        ],
      ),
    ),
  );

  Widget _show(List<Uint8List> pages, int total) => InteractiveViewer(
    maxScale: 5,
    child: ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        for (final p in pages)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ColoredBox(
                color: Colors.white,
                child: Image.memory(
                  p,
                  fit: BoxFit.fitWidth,
                  errorBuilder: (_, _, _) => _failed(),
                ),
              ),
            ),
          ),
        if (total > pages.length)
          Text(
            'The first ${pages.length} of $total pages. Open it in another app for the rest.',
            textAlign: TextAlign.center,
            style: Hue.body(13, color: Hue.muted, height: 1.4),
          ),
      ],
    ),
  );

  Widget _failed() => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'This file cannot be shown here. It is on your phone, so another app can open it.',
            textAlign: TextAlign.center,
            style: Hue.body(14, color: Hue.ink2, height: 1.5),
          ),
          const SizedBox(height: 16),
          HueButton('Open in another app', onPressed: _share),
        ],
      ),
    ),
  );
}
