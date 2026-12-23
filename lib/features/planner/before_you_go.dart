import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_pickers.dart' show longDate;
import 'apps_to_download.dart';
import 'attachments.dart';
import 'book_with.dart';
import 'packing.dart';
import 'plan_extras.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'travelers.dart';
import 'visas.dart';

/// The before-you-go tab: how far you are, what the country asks for, and one
/// line for each thing to sort out. A line opens to everything about it.
class BeforeYouGo extends ConsumerWidget {
  const BeforeYouGo({super.key, required this.plan, required this.onBooked});
  final PlanView plan;

  /// "I booked it": adds the flight or the stay to the trip.
  final void Function(String kind) onBooked;

  Future<void> _tick(
    BuildContext context,
    WidgetRef ref,
    PlanCheck c,
    bool done,
  ) async {
    HapticFeedback.selectionClick();
    try {
      await ref
          .read(planProvider(plan.summary.id).notifier)
          .setCheck(c.id, done);
      if (!context.mounted || !done) return;
      hueToast(
        context,
        'Done: ${c.title}',
        action: 'Undo',
        onAction: () => _tick(context, ref, c, false),
      );
    } catch (e) {
      if (context.mounted) hueToast(context, hueError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = plan.entry;
    if (plan.checks.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (entry != null) EntryHeader(entry: entry),
          Text(
            'Nothing to prepare for this trip.',
            style: Hue.body(13, color: Hue.muted),
          ),
          const SizedBox(height: 14),
          PackingCard(planId: plan.summary.id),
        ],
      );
    }
    if (plan.entries.length > 1) return _byCountry(context, ref);
    final apps = plan.checks.where((c) => appsFor(c).isNotEmpty).firstOrNull;
    final needed = plan.checks.where((c) => !c.optional).toList();
    final extra = [
      for (final c in plan.checks)
        if (c.optional && c != apps) c,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (entry != null) ...[
          _header(entry, plan.checks),
          const SizedBox(height: 12),
        ],
        ?_visaHelp(plan.checks),
        PackingCard(planId: plan.summary.id),
        const SizedBox(height: 18),
        if (needed.isNotEmpty) ...[
          ..._ready(needed),
          const SizedBox(height: 12),
          _list(context, ref, needed),
        ],
        if (apps != null) ...[
          const SizedBox(height: 20),
          _apps(context, ref, apps),
        ],
        if (extra.isNotEmpty) ...[
          const SizedBox(height: 20),
          const HueSectionHeader('Good to have'),
          const SizedBox(height: 8),
          _list(context, ref, extra),
        ],
      ],
    );
  }

  /// Several countries: what counts once for the trip, then each country with
  /// its own rules, lines and apps.
  Widget _byCountry(BuildContext context, WidgetRef ref) {
    final whole = plan.checks.where((c) => c.country.isEmpty).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._ready(plan.checks.where((c) => !c.optional).toList()),
        const SizedBox(height: 16),
        PackingCard(planId: plan.summary.id),
        if (whole.isNotEmpty) ...[
          const SizedBox(height: 20),
          const HueSectionHeader('For the whole trip'),
          const SizedBox(height: 8),
          _list(context, ref, whole),
        ],
        for (final entry in plan.entries) ..._country(context, ref, entry),
      ],
    );
  }

  List<Widget> _country(BuildContext context, WidgetRef ref, EntryInfo entry) {
    final here = plan.checks.where((c) => c.country == entry.code).toList();
    final apps = here.where((c) => appsFor(c).isNotEmpty).firstOrNull;
    final lines = [
      for (final c in here)
        if (c != apps) c,
    ];
    return [
      const SizedBox(height: 28),
      HueSectionHeader(
        entry.countryName,
        note: entry.visits.length == 1 ? entry.visits.single : null,
      ),
      const SizedBox(height: 8),
      _header(entry, here),
      const SizedBox(height: 12),
      ?_visaHelp(here),
      if (lines.isNotEmpty) _list(context, ref, lines, short: true),
      if (apps != null) ...[
        const SizedBox(height: 16),
        _apps(context, ref, apps),
      ],
    ];
  }

  Widget _header(EntryInfo entry, List<PlanCheck> checks) => EntryHeader(
    entry: entry,
    todo: checks.any((c) => c.rule == 'visa' && c.attach.isNotEmpty && !c.done),
  );

  /// Who helps with a visa that is still open.
  Widget? _visaHelp(List<PlanCheck> checks) {
    final visa = checks
        .where((c) => c.rule == 'visa' && !c.done && c.partners.isNotEmpty)
        .firstOrNull;
    if (visa == null) return null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: BookWith(
        links: visa.partners,
        title: visa.partnersTitle.isEmpty
            ? 'Get visa support'
            : visa.partnersTitle,
        surface: 'before-you-go',
        tripId: plan.summary.id,
        after: 'Keep the visa under its line below when it arrives.',
      ),
    );
  }

  List<Widget> _ready(List<PlanCheck> needed) {
    final ready = needed.where((c) => c.done).length;
    return [
      if (needed.isNotEmpty) ...[
        HueSectionHeader(
          ready == needed.length ? 'You are ready to go' : 'Sort these out',
          note: '$ready of ${needed.length} done',
        ),
        const SizedBox(height: 8),
        HueProgress(ready / needed.length),
      ],
    ];
  }

  Widget _apps(BuildContext context, WidgetRef ref, PlanCheck apps) =>
      AppsToDownload(
        check: apps,
        onDone: plan.canEdit
            ? () => _tick(context, ref, apps, !apps.done)
            : null,
      );

  /// [short]: the country is above them already.
  Widget _list(
    BuildContext context,
    WidgetRef ref,
    List<PlanCheck> checks, {
    bool short = false,
  }) => HueCard(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    child: Column(
      children: [
        for (final (i, c) in checks.indexed) ...[
          if (i > 0) const Divider(height: 1, color: Hue.hair),
          _CheckRow(
            check: c,
            title: short && c.name.isNotEmpty ? c.name : c.title,
            onTick: !plan.canEdit || c.auto
                ? null
                : () => _tick(context, ref, c, !c.done),
            onTap: () => showCheck(
              context,
              planId: plan.summary.id,
              checkId: c.id,
              title: c.title,
              onBooked: onBooked,
            ),
          ),
        ],
      ],
    ),
  );
}

const _icons = {
  'visa': Icons.assignment_ind_outlined,
  'passport': Icons.badge_outlined,
  'tdac': Icons.qr_code_2_rounded,
  'arrival-card': Icons.qr_code_2_rounded,
  'bali-levy': Icons.receipt_long_outlined,
  'funds': Icons.account_balance_wallet_outlined,
  'flights': Icons.flight_takeoff_rounded,
  'stay': Icons.hotel_outlined,
  'insurance': Icons.health_and_safety_outlined,
  'money-sim': Icons.currency_exchange_rounded,
  'esim': Icons.sim_card_outlined,
  'id': Icons.badge_outlined,
  'apps': Icons.download_rounded,
};

String _status(PlanCheck c) {
  if (c.done && !c.auto) {
    final choice = c.choices.where((o) => o.key == c.choice).firstOrNull;
    final kept = c.files.length + c.savedLinks.length;
    return [choice?.label ?? 'Done', if (kept > 0) '$kept saved'].join(', ');
  }
  return c.sub;
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.check,
    required this.onTap,
    required this.onTick,
    required this.title,
  });
  final String title;
  final PlanCheck check;
  final VoidCallback onTap;
  final VoidCallback? onTick;

  @override
  Widget build(BuildContext context) {
    final c = check;
    final when = checkDates(c);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            IconButton(
              tooltip: c.done
                  ? (onTick == null
                        ? '${c.title}: done'
                        : 'Not done: ${c.title}')
                  : 'Mark as done: ${c.title}',
              onPressed: onTick,
              icon: HueTick(
                done: c.done,
                size: 28,
                color: Hue.green,
                offColor: c.urgent ? Hue.orange : Hue.faint,
              ),
            ),
            const SizedBox(width: 2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Hue.body(
                      15,
                      weight: FontWeight.w700,
                      color: c.done ? Hue.muted : Hue.ink,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    _status(c),
                    style: Hue.body(
                      13,
                      height: 1.35,
                      color: c.done ? Hue.green : Hue.muted,
                    ),
                  ),
                  if (!c.done && when.isNotEmpty)
                    Text(
                      when,
                      style: Hue.body(
                        13,
                        weight: FontWeight.w600,
                        color: c.urgent ? Hue.orange : Hue.muted,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              _icons[c.rule] ?? Icons.checklist_rounded,
              size: 20,
              color: Hue.faint,
            ),
            const Icon(Icons.chevron_right_rounded, color: Hue.muted),
          ],
        ),
      ),
    );
  }
}

/// Everything about one line: settle it, buy it, keep its papers, how to do it.
Future<void> showCheck(
  BuildContext context, {
  required String planId,
  required String checkId,
  required String title,
  required void Function(String kind) onBooked,
}) => showHueSheet<void>(
  context,
  title: title,
  builder: (_, _) =>
      _CheckSheet(planId: planId, checkId: checkId, onBooked: onBooked),
  footer: (_) => _CheckFooter(planId: planId, checkId: checkId),
);

PlanCheck? _find(PlanView? plan, String id) =>
    plan?.checks.where((c) => c.id == id).firstOrNull;

class _CheckFooter extends ConsumerStatefulWidget {
  const _CheckFooter({required this.planId, required this.checkId});
  final String planId;
  final String checkId;

  @override
  ConsumerState<_CheckFooter> createState() => _CheckFooterState();
}

class _CheckFooterState extends ConsumerState<_CheckFooter> {
  bool _busy = false;
  String _error = '';

  Future<void> _set(bool done) async {
    setState(() {
      _busy = true;
      _error = '';
    });
    final navigator = Navigator.of(context);
    try {
      await ref
          .read(planProvider(widget.planId).notifier)
          .setCheck(widget.checkId, done);
      HapticFeedback.lightImpact();
      if (done && navigator.mounted) return navigator.pop();
    } catch (e) {
      _error = hueError(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(planProvider(widget.planId)).asData?.value;
    final c = _find(plan, widget.checkId);
    if (plan == null || c == null || !plan.canEdit) {
      return const SizedBox.shrink();
    }
    // A passport that runs out too soon is not done, whatever anyone ticks.
    final short = c.passports?.lines.any((p) => p.state == 'renew') ?? false;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(_error, style: Hue.body(13, color: Hue.warn)),
          ),
        if (c.auto)
          HueButton(
            'Close',
            secondary: true,
            onPressed: () => Navigator.of(context).pop(),
          )
        else if (c.done)
          HueButton(
            'Mark as not done',
            secondary: true,
            busy: _busy,
            onPressed: () => _set(false),
          )
        else
          HueButton(
            'Mark as done',
            icon: Icons.check_rounded,
            busy: _busy,
            onPressed: short ? null : () => _set(true),
          ),
      ],
    );
  }
}

class _CheckSheet extends ConsumerStatefulWidget {
  const _CheckSheet({
    required this.planId,
    required this.checkId,
    required this.onBooked,
  });
  final String planId;
  final String checkId;
  final void Function(String kind) onBooked;

  @override
  ConsumerState<_CheckSheet> createState() => _CheckSheetState();
}

class _CheckSheetState extends ConsumerState<_CheckSheet> {
  String _error = '';

  Future<void> _choose(PlanCheck c, CheckChoice choice) async {
    HapticFeedback.selectionClick();
    setState(() => _error = '');
    try {
      await ref
          .read(planProvider(widget.planId).notifier)
          .chooseCheck(c.id, c.choice == choice.key ? '' : choice.key);
    } catch (e) {
      if (mounted) setState(() => _error = hueError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(planProvider(widget.planId)).asData?.value;
    final c = _find(plan, widget.checkId);
    if (plan == null || c == null) return const HueLoading(height: 200);
    final when = checkDates(c);
    final booking = switch (c.rule) {
      'flights' => 'Flight',
      'stay' => 'Stay',
      _ => '',
    };
    const gap = SizedBox(height: 20);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (c.done)
          HueCard(
            color: Hue.mint,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 20,
                  color: Hue.green,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _status(c),
                    style: Hue.body(
                      14,
                      weight: FontWeight.w700,
                      color: Hue.green,
                    ),
                  ),
                ),
              ],
            ),
          )
        else ...[
          Text(c.sub, style: Hue.body(14, height: 1.4)),
          if (when.isNotEmpty)
            Text(
              when,
              style: Hue.body(
                14,
                weight: FontWeight.w700,
                color: c.urgent ? Hue.orange : Hue.muted,
              ),
            ),
        ],
        if (_error.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(_error, style: Hue.body(13, color: Hue.warn)),
        ],
        if (plan.canEdit && c.choices.isNotEmpty) ...[
          const SizedBox(height: 16),
          for (final o in c.choices)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ChoiceCard(
                choice: o,
                selected: c.choice == o.key,
                onTap: () => _choose(c, o),
              ),
            ),
        ],
        if (c.passports case final people?) ...[
          const SizedBox(height: 16),
          _Passports(planId: widget.planId, passports: people),
        ],
        if (c.visas case final held?) ...[
          const SizedBox(height: 16),
          TripVisaList(visas: held),
        ],
        if (c.partners.isNotEmpty) ...[
          gap,
          BookWith(
            links: c.partners,
            title: c.partnersTitle.isEmpty ? 'Get it from' : c.partnersTitle,
            surface: 'before-you-go',
            tripId: widget.planId,
            after: booking.isNotEmpty
                ? 'Tap "I booked it" below.'
                : 'Keep it below, or mark this as done.',
          ),
        ],
        if (plan.canEdit && booking.isNotEmpty && !c.auto) ...[
          const SizedBox(height: 14),
          HueButton(
            'I booked it: add it to my trip',
            icon: Icons.confirmation_number_outlined,
            secondary: true,
            onPressed: () {
              Navigator.of(context).pop();
              widget.onBooked(booking);
            },
          ),
        ],
        // What was kept stays reachable, even when it is no longer asked for.
        if (plan.canEdit &&
            (c.attach.isNotEmpty ||
                c.files.isNotEmpty ||
                c.savedLinks.isNotEmpty)) ...[
          gap,
          Attachments(
            planId: widget.planId,
            at: 'checks/${Uri.encodeComponent(c.id)}',
            title: c.attach.isEmpty ? 'Kept here' : c.attach,
            files: c.files,
            links: c.savedLinks,
          ),
        ],
        if (c.spending case final money?) ...[
          gap,
          SpendingGuide(
            perDay: money.perDay,
            days: money.days,
            people: money.people,
          ),
        ],
        if (appsFor(c).isNotEmpty) ...[
          gap,
          AppList(check: c),
        ] else if (c.steps.isNotEmpty || c.links.isNotEmpty) ...[
          gap,
          Text('HOW TO DO IT', style: Hue.label()),
          const SizedBox(height: 4),
          CheckSteps(check: c),
        ],
      ],
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.choice,
    required this.selected,
    required this.onTap,
  });
  final CheckChoice choice;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: HueCard(
      radius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      color: selected ? Hue.mint : Hue.white,
      onTap: onTap,
      child: Row(
        children: [
          HueTick(
            done: selected,
            off: Icons.radio_button_unchecked_rounded,
            color: Hue.green,
            offColor: Hue.faint,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  choice.label,
                  style: Hue.body(15, weight: FontWeight.w700),
                ),
                Text(
                  choice.sub,
                  style: Hue.body(13, color: Hue.muted, height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Who is on this trip, and whether each passport lasts long enough.
class _Passports extends ConsumerStatefulWidget {
  const _Passports({required this.planId, required this.passports});
  final String planId;
  final TripPassports passports;

  @override
  ConsumerState<_Passports> createState() => _PassportsState();
}

class _PassportsState extends ConsumerState<_Passports> {
  bool _busy = false;
  String _error = '';

  List<String> get _mine => [
    for (final p in widget.passports.lines)
      if (p.mine) p.id,
  ];

  Future<void> _save(List<String> ids) async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await ref.read(planProvider(widget.planId).notifier).setTravelers(ids);
    } catch (e) {
      _error = hueError(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _add(bool noMe) async {
    final id = await showTraveler(context, ref, isMe: noMe);
    if (id == null || !mounted) return;
    await _save([..._mine, id]);
  }

  @override
  Widget build(BuildContext context) {
    final own = ref.watch(travelersProvider).value ?? const <TravelerProfile>[];
    final lines = {for (final p in widget.passports.lines) p.id: p};
    final needed = DateTime.tryParse(widget.passports.neededUntil);
    final last = _mine.length == 1 && lines.length == 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('WHO IS TRAVELLING', style: Hue.label()),
        const SizedBox(height: 4),
        if (needed != null)
          Text(
            'Each passport has to be valid until ${longDate(needed)}, six months after you land.',
            style: Hue.body(13, color: Hue.muted, height: 1.4),
          ),
        const SizedBox(height: 8),
        if (own.isNotEmpty || lines.isNotEmpty)
          HueCard(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Column(
              children: [
                for (final t in own)
                  _PassportRow(
                    name: t.isMe ? '${t.name} (you)' : t.name,
                    line: lines[t.id],
                    expiry: t.passportExpiry,
                    // Someone has to be going.
                    onPick: _busy || (last && lines.containsKey(t.id))
                        ? null
                        : (on) => _save([
                            for (final id in _mine)
                              if (id != t.id) id,
                            if (on) t.id,
                          ]),
                    onTap: () => showTraveler(context, ref, traveler: t),
                  ),
                for (final p in lines.values)
                  if (!p.mine) _PassportRow(name: p.name, line: p, expiry: ''),
              ],
            ),
          ),
        if (_error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_error, style: Hue.body(13, color: Hue.warn)),
          ),
        const SizedBox(height: 10),
        HueButton(
          own.isEmpty ? 'Add your passport date' : 'Add a traveller',
          icon: Icons.person_add_alt_1_rounded,
          secondary: true,
          onPressed: _busy ? null : () => _add(own.every((t) => !t.isMe)),
        ),
        const SizedBox(height: 6),
        Text(
          'We keep the expiry date, never the passport number. Others on this trip see the name and if the passport is fine, not the date.',
          style: Hue.body(12, color: Hue.muted, height: 1.4),
        ),
      ],
    );
  }
}

class _PassportRow extends StatelessWidget {
  const _PassportRow({
    required this.name,
    required this.line,
    required this.expiry,
    this.onPick,
    this.onTap,
  });
  final String name;

  /// Null: not on this trip.
  final PassportLine? line;
  final String expiry;
  final ValueChanged<bool>? onPick;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final date = DateTime.tryParse(expiry);
    final until = date == null ? '' : longDate(date);
    final (text, color) = switch (line?.state) {
      'ok' => (
        until.isEmpty ? 'Fine for this trip' : 'Valid until $until',
        Hue.green,
      ),
      'renew' => (
        until.isEmpty
            ? 'Runs out too soon'
            : 'Runs out $until. Renew before you book',
        Hue.orange,
      ),
      'missing' => ('Add the expiry date', Hue.orange),
      _ => ('Not on this trip', Hue.muted),
    };
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
      leading: Checkbox(
        value: line != null,
        activeColor: Hue.green,
        semanticLabel: '$name is travelling',
        onChanged: onPick == null ? null : (v) => onPick!(v ?? false),
      ),
      title: Text(name, style: Hue.body(15, weight: FontWeight.w700)),
      subtitle: Text(text, style: Hue.body(13, color: color)),
      trailing: onTap == null
          ? null
          : const Icon(Icons.edit_outlined, size: 20, color: Hue.muted),
      onTap: onTap,
    );
  }
}
