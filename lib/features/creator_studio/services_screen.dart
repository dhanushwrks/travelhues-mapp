import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_pickers.dart';
import 'service_forms.dart';
import 'studio_api.dart';

/// `/creator/services`: what a creator sells, for how much, and the switch
/// that opens or pauses bookings.
class ServicesScreen extends ConsumerStatefulWidget {
  const ServicesScreen({super.key});

  @override
  ConsumerState<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends ConsumerState<ServicesScreen> {
  ServicesDraft? draft;
  bool saving = false;

  @override
  void dispose() {
    draft?.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final d = draft!;
    if (d.problem.isNotEmpty) return hueToast(context, d.problem);
    setState(() => saving = true);
    try {
      final api = ref.read(studioApiProvider);
      await d.save(api);
      final rows = await api.services();
      ref.invalidate(studioSetupProvider);
      ref.invalidate(studioServicesProvider);
      if (!mounted) return;
      setState(() => draft = ServicesDraft(rows));
      WidgetsBinding.instance.addPostFrameCallback((_) => d.dispose());
      hueToast(context, 'Services saved');
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _setLive(bool live) async {
    try {
      await ref.read(studioApiProvider).patchSettings({
        'status': live ? 'live' : 'paused',
      });
      ref.invalidate(studioSetupProvider);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = ref.watch(studioServicesProvider);
    final setup = ref.watch(studioSetupProvider).asData?.value;
    final rows = services.asData?.value;
    if (rows != null) draft ??= ServicesDraft(rows);
    final d = draft;
    return HuePage(
      back: true,
      title: 'Services',
      sub: 'What travellers can book with you',
      footer: d == null
          ? null
          : ListenableBuilder(
              listenable: d,
              builder: (_, _) => HueButton(
                'Save',
                busy: saving,
                onPressed: d.changed ? _save : null,
              ),
            ),
      children: [
        if (setup != null)
          HueCard(
            color: setup.s('status') == 'live' ? Hue.mint : Hue.blush,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: HueSwitchRow(
              title: 'Take bookings',
              sub: setup.s('status') != 'live'
                  ? 'Off. Your services are hidden from your page.'
                  : setup.b('paymentsOpen')
                  ? 'On. Travellers can book the services below.'
                  : 'On. Travellers see your prices, and can book when payments open.',
              value: setup.s('status') == 'live',
              onChanged: _setLive,
            ),
          ),
        if (d != null)
          ServicesForm(
            draft: d,
            feePercent: setup?.d('platformFeePercent') ?? 15,
          )
        else
          services.when(
            loading: () => const HueLoading(height: 300),
            error: (e, _) => HueError(
              error: e,
              onRetry: () => ref.invalidate(studioServicesProvider),
            ),
            data: (_) => const SizedBox.shrink(),
          ),
        HueButton(
          'Set call hours',
          secondary: true,
          icon: Icons.schedule_rounded,
          onPressed: () => context.push('/creator/hours'),
        ),
        Text(
          'Priority DMs come straight to you. Calls, itineraries and reviews wait for you to accept, for 24 hours. If you decline or run out of time, the traveller gets all their money back.',
          style: Hue.body(12, color: Hue.muted),
        ),
      ],
    );
  }
}

/// `/creator/hours`: weekly call hours and time off.
class HoursScreen extends ConsumerStatefulWidget {
  const HoursScreen({super.key});

  @override
  ConsumerState<HoursScreen> createState() => _HoursScreenState();
}

class _HoursScreenState extends ConsumerState<HoursScreen> {
  HoursDraft? draft;
  bool saving = false;

  Future<void> _save() async {
    final d = draft!;
    if (d.problem.isNotEmpty) return hueToast(context, d.problem);
    setState(() => saving = true);
    try {
      final saved = await d.save(ref.read(studioApiProvider));
      ref.invalidate(studioHoursProvider);
      ref.invalidate(studioSetupProvider);
      if (!mounted) return;
      setState(() => draft = HoursDraft(saved));
      final n = saved.i('weeklyCallEstimate');
      hueToast(
        context,
        n == 0
            ? 'Saved. No calls can be booked.'
            : 'Saved. Room for up to $n calls a week.',
      );
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _timeOff() async {
    final now = DateTime.now();
    final range = await showHueDates(
      context,
      title: 'Days you are away',
      sub: 'Nobody can book a call on these days.',
      first: now,
      last: now.add(const Duration(days: 365)),
    );
    if (range == null || !mounted) return;
    final end = DateTime(range.end.year, range.end.month, range.end.day + 1);
    try {
      final made = await ref.read(studioApiProvider).addBlock({
        'startsAt': range.start.toUtc().toIso8601String(),
        'endsAt': end.toUtc().toIso8601String(),
      });
      ref.invalidate(studioHoursProvider);
      final clashes = made.strs('clashingBookings').length;
      if (mounted) {
        hueToast(
          context,
          clashes == 0
              ? 'Those days are blocked'
              : 'Blocked. You still have $clashes booked ${clashes == 1 ? 'call' : 'calls'} on those days.',
        );
      }
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    }
  }

  Future<void> _removeBlock(String id) async {
    try {
      await ref.read(studioApiProvider).removeBlock(id);
      ref.invalidate(studioHoursProvider);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final hours = ref.watch(studioHoursProvider);
    final row = hours.asData?.value;
    if (row != null) draft ??= HoursDraft(row);
    final d = draft;
    final callsOff =
        ref
            .watch(studioServicesProvider)
            .asData
            ?.value
            .any((s) => s.s('kind') == 'call' && !s.b('enabled')) ??
        false;
    return HuePage(
      back: true,
      title: 'Call hours',
      sub: 'When travellers can book a call',
      footer: d == null
          ? null
          : ListenableBuilder(
              listenable: d,
              builder: (_, _) => HueButton(
                'Save hours',
                busy: saving,
                onPressed: d.changed ? _save : null,
              ),
            ),
      children: [
        if (callsOff)
          HueCard(
            color: Hue.blush,
            child: Text(
              'Calls are switched off in Services, so nobody can book these hours yet.',
              style: Hue.body(13, color: Hue.rust),
            ),
          ),
        if (d == null)
          hours.when(
            loading: () => const HueLoading(height: 300),
            error: (e, _) => HueError(
              error: e,
              onRetry: () => ref.invalidate(studioHoursProvider),
            ),
            data: (_) => const SizedBox.shrink(),
          )
        else ...[
          HoursForm(draft: d),
          HueSectionHeader('Time off', action: 'Add', onAction: _timeOff),
          if (row == null || row.l('blocks').isEmpty)
            Text(
              'Travelling? Block those days and no calls can be booked.',
              style: Hue.body(13, color: Hue.muted),
            )
          else
            for (final b in row.l('blocks'))
              HueCard(
                padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.event_busy_rounded,
                      size: 18,
                      color: Hue.muted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(blockLabel(b), style: Hue.body(14))),
                    IconButton(
                      tooltip: 'Remove time off',
                      onPressed: () => _removeBlock(b.s('id')),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
        ],
      ],
    );
  }
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "24 Dec to 2 Jan". The stored end is the midnight after the last day.
String blockLabel(Json b) {
  final from = DateTime.tryParse(b.s('startsAt'))?.toLocal();
  final to = DateTime.tryParse(b.s('endsAt'))
      ?.toLocal()
      .subtract(const Duration(seconds: 1));
  if (from == null || to == null) return 'Time off';
  String day(DateTime d) => '${d.day} ${_months[d.month - 1]}';
  return day(from) == day(to) ? day(from) : '${day(from)} to ${day(to)}';
}
