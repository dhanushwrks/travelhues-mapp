import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_pickers.dart' show longDate;
import '../../shared/where.dart' show Where;
import 'attachments.dart' show openExternal;
import 'before_you_go.dart' show showCheck;
import 'planner_models.dart';
import 'planner_repository.dart';
import 'trip_mode.dart';
import 'trip_offline.dart';

/// Which country's help comes first: the one they are in today.
CountryHelp? helpToday(PlanView plan, DateTime now) {
  final day = todayOf(plan, now);
  if (day == null) return plan.help.firstOrNull;
  final here = {plan.countryOn(day), for (final t in day.trips) t.country};
  return plan.help.where((h) => h.names.any(here.contains)).firstOrNull ??
      plan.help.firstOrNull;
}

/// The missions, the nearest to where they are today first.
List<HelpMission> nearestFirst(PlanView plan, CountryHelp help, DateTime now) {
  final day = todayOf(plan, now);
  final stop = plan.stops
      .where((s) => s.place == day?.place && s.lat != null && s.lng != null)
      .firstOrNull;
  if (stop == null || !help.names.contains(plan.countryOn(day!))) {
    return help.missions;
  }
  final here = Where(stop.lat!, stop.lng!);
  return [
    ...help.missions,
  ]..sort((a, b) => here.kmTo(a.lat, a.lng).compareTo(here.kmTo(b.lat, b.lng)));
}

/// Where they sleep on [day], with its address when we know it.
({String name, String address})? sleepsAt(PlanView plan, PlanDay day) {
  if (day.stay.isEmpty || day.overnight.isNotEmpty) return null;
  final item = plan.days
      .expand((d) => d.items)
      .where((i) => i.kind == 'Stay' && i.title == day.stay)
      .firstOrNull;
  return (name: day.stay, address: item?.place?.address ?? '');
}

/// When something goes wrong: who to call, where they stay, their insurance.
/// Checked facts that came with the trip, never the AI, so it works without a
/// connection. A tap opens the dialler; nothing is called by itself.
class TripHelpScreen extends ConsumerStatefulWidget {
  const TripHelpScreen({super.key, required this.planId});
  final String planId;

  @override
  ConsumerState<TripHelpScreen> createState() => _TripHelpState();
}

class _TripHelpState extends ConsumerState<TripHelpScreen> {
  String _picked = '';

  Future<void> _call(String number) async {
    var ok = false;
    try {
      ok = await launchUrl(Uri(scheme: 'tel', path: number));
    } catch (_) {}
    // A tablet cannot call: someone else's phone can.
    if (!ok && mounted) {
      hueToast(context, 'This device cannot call. Dial $number on a phone');
    }
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) hueToast(context, 'Address copied');
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(planProvider(widget.planId));
    final plan = async.asData?.value;
    void back() => context.canPop()
        ? context.pop()
        : context.go('/trips/plan/${widget.planId}/today');
    if (plan == null) {
      return HuePage(
        back: true,
        onBack: back,
        title: 'Help',
        children: [
          if (async.hasError)
            HueError(
              error: async.error!,
              onRetry: () => ref.invalidate(planProvider(widget.planId)),
            )
          else
            const HueLoading(height: 260),
        ],
      );
    }
    final now = ref.watch(clockProvider)();
    final help =
        plan.help.where((h) => h.country == _picked).firstOrNull ??
        helpToday(plan, now);
    final day = todayOf(plan, now);
    final stay = day == null ? null : sleepsAt(plan, day);
    final insurance = plan.checks
        .where((c) => c.id.split(':').first == 'insurance')
        .firstOrNull;
    final missions = help == null
        ? const <HelpMission>[]
        : nearestFirst(plan, help, now);
    return HuePage(
      back: true,
      onBack: back,
      title: 'Help',
      sub: help == null ? '' : 'Tap a number to call it',
      children: [
        if (OfflineNote.shows(ref))
          Text(
            'No connection. Calls still work, and these numbers are saved on '
            'your phone.',
            key: const ValueKey('offline'),
            style: Hue.body(14, color: Hue.ink2, height: 1.4),
          ),
        if (plan.help.length > 1)
          HueChipWrap(
            key: const ValueKey('countries'),
            options: [for (final h in plan.help) h.countryName],
            isSelected: (n) => n == help?.countryName,
            onTap: (n) => setState(
              () => _picked = plan.help
                  .firstWhere((h) => h.countryName == n)
                  .country,
            ),
          ),
        if (help == null || help.numbers.isEmpty)
          HueCard(
            key: const ValueKey('none'),
            color: Hue.sand,
            child: Text(
              'We have no checked emergency numbers for '
              '${help?.countryName ?? 'this trip'}. Ask your hotel or anyone '
              'near you to call for you.',
              style: Hue.body(15, height: 1.45),
            ),
          )
        else
          Column(
            key: ValueKey('numbers ${help.country}'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HueSectionHeader('Emergency in ${help.countryName}'),
              const SizedBox(height: 8),
              HueCard(
                padding: const EdgeInsets.fromLTRB(18, 4, 10, 4),
                child: Column(
                  children: [
                    for (final (i, n) in help.numbers.indexed) ...[
                      if (i > 0) const Divider(height: 1, color: Hue.hair),
                      _NumberRow(n, big: true, onCall: () => _call(n.number)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        if (stay != null)
          Column(
            key: const ValueKey('stay'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HueSectionHeader('Where you are staying'),
              const SizedBox(height: 8),
              HueCard(
                color: Hue.sand,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(stay.name, style: Hue.display(20)),
                    if (stay.address.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          stay.address,
                          style: Hue.body(16, height: 1.45),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Show this to a driver, or read it out on the phone.',
                        style: Hue.body(13, color: Hue.ink2, height: 1.4),
                      ),
                    ),
                    _Link(
                      'Copy',
                      onTap: () => _copy(
                        [
                          stay.name,
                          stay.address,
                        ].where((e) => e.isNotEmpty).join(', '),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        if (missions.isNotEmpty)
          Column(
            key: const ValueKey('missions'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const HueSectionHeader('For Indian passports'),
              const SizedBox(height: 8),
              for (final (i, m) in missions.indexed) ...[
                if (i > 0) const SizedBox(height: 10),
                HueCard(
                  padding: const EdgeInsets.fromLTRB(18, 14, 10, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        m.name,
                        style: Hue.body(16, weight: FontWeight.w700),
                      ),
                      if (m.address.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 3, right: 8),
                          child: Text(
                            m.address,
                            style: Hue.body(14, color: Hue.muted, height: 1.4),
                          ),
                        ),
                      for (final n in m.phones)
                        _NumberRow(n, onCall: () => _call(n.number)),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: _Link(
                          'Open in Maps',
                          onTap: () => openExternal(context, m.mapUrl),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              const _LostPassport(),
            ],
          ),
        if (insurance != null && plan.canEdit)
          HueCard(
            key: const ValueKey('insurance'),
            onTap: () => showCheck(
              context,
              planId: widget.planId,
              checkId: insurance.id,
              title: insurance.title,
              onBooked: (_) {},
            ),
            child: Row(
              children: [
                const Icon(Icons.health_and_safety_outlined, color: Hue.ink2),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Your insurance',
                        style: Hue.body(16, weight: FontWeight.w700),
                      ),
                      Text(
                        insurance.files.isEmpty && insurance.links.isEmpty
                            ? 'No policy added to this trip'
                            : 'Open your policy. Call them early: many want to '
                                  'agree to a hospital first',
                        style: Hue.body(14, color: Hue.muted, height: 1.4),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: Hue.muted),
              ],
            ),
          ),
        if (help != null && help.sources.isNotEmpty)
          Column(
            key: const ValueKey('sources'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (help.checkedOn.isNotEmpty)
                Text(
                  'Numbers checked on ${longDate(DateTime.tryParse(help.checkedOn) ?? now)}, from:',
                  style: Hue.body(13, color: Hue.muted),
                ),
              for (final s in help.sources)
                _Link(s.label, onTap: () => openExternal(context, s.url)),
            ],
          ),
      ],
    );
  }
}

class _NumberRow extends StatelessWidget {
  const _NumberRow(this.number, {required this.onCall, this.big = false});
  final HelpNumber number;
  final VoidCallback onCall;
  final bool big;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label:
        'Call ${number.label}, ${number.number.split('').join(' ')}. ${number.note}',
    excludeSemantics: true,
    onTap: onCall,
    child: InkWell(
      onTap: onCall,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    number.label,
                    style: Hue.body(14, color: big ? Hue.ink : Hue.ink2),
                  ),
                  Text(
                    number.number,
                    style: big
                        ? Hue.display(26)
                        : Hue.body(16, weight: FontWeight.w700),
                  ),
                  if (number.note.isNotEmpty)
                    Text(
                      number.note,
                      style: Hue.body(13, color: Hue.muted, height: 1.35),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: big ? Hue.brand : Hue.mint,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.call_rounded,
                size: 22,
                color: big ? Colors.white : Hue.green,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _LostPassport extends StatelessWidget {
  const _LostPassport();

  static const _steps = [
    'Report it to the nearest police station and keep a copy of the report.',
    'Call the embassy or consulate above. They tell you which papers to bring.',
    'To fly home soon, ask for an Emergency Certificate. It is for one trip to '
        'India only.',
  ];

  @override
  Widget build(BuildContext context) => HueCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'If a passport is lost',
          style: Hue.body(16, weight: FontWeight.w700),
        ),
        for (final (i, s) in _steps.indexed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 22,
                  child: Text(
                    '${i + 1}',
                    style: Hue.body(14, weight: FontWeight.w700),
                  ),
                ),
                Expanded(child: Text(s, style: Hue.body(14, height: 1.45))),
              ],
            ),
          ),
      ],
    ),
  );
}

class _Link extends StatelessWidget {
  const _Link(this.text, {required this.onTap});
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      minimumSize: const Size(44, 44),
      padding: EdgeInsets.zero,
      alignment: Alignment.centerLeft,
    ),
    child: Text(
      text,
      style: Hue.body(14, weight: FontWeight.w600, color: Hue.link),
    ),
  );
}
