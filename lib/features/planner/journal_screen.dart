import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/env.dart';
import '../../shared/hue/hue_kit.dart';
import 'day_parts.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'trip_mode.dart';
import 'trip_offline.dart';
import 'trip_photos.dart';

String journalLink(String code) => '${AppEnv.apiBaseUrl}/journal/$code';

/// The names of what they visited on [day].
List<String> seenOn(PlanDay day) => [
  for (final i in day.items)
    if (i.isPlace && i.visit == 'visited') i.title,
];

/// "4 days, 9 places, 23 photos"
String tripFacts(PlanView plan, int photos) {
  final seen = plan.days.fold(0, (n, d) => n + seenOn(d).length);
  String count(int n, String one) => '$n $one${n == 1 ? '' : 's'}';
  return [
    count(plan.days.length, 'day'),
    if (seen > 0) count(seen, 'place'),
    if (photos > 0) count(photos, 'photo'),
  ].join(', ');
}

/// The trip to look back at: photos, places and a line for each day.
class JournalScreen extends ConsumerStatefulWidget {
  const JournalScreen({super.key, required this.planId});
  final String planId;

  @override
  ConsumerState<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends ConsumerState<JournalScreen> {
  void _back() => context.canPop()
      ? context.pop()
      : context.go('/trips/plan/${widget.planId}');

  Future<void> _refresh() async {
    await Future.wait([
      ref.read(planProvider(widget.planId).notifier).refreshQuietly(),
      ref.read(journalProvider(widget.planId).notifier).refreshQuietly(),
    ]);
  }

  Future<void> _share(PlanView plan) async {
    final what = await showHueSheet<String>(
      context,
      title: 'Share your trip',
      builder: (c, _) => Column(
        children: [
          _Choice(
            icon: Icons.auto_awesome_mosaic_outlined,
            title: 'Pictures',
            sub: 'For your story, a post or a chat',
            onTap: () => Navigator.of(c).pop('recap'),
          ),
          const SizedBox(height: 10),
          _Choice(
            icon: Icons.link_rounded,
            title: 'A page with a link',
            sub: 'The whole journal, for people you send it to',
            onTap: () => Navigator.of(c).pop('page'),
          ),
        ],
      ),
    );
    if (!mounted || what == null) return;
    if (what == 'recap') {
      await context.push('/trips/plan/${widget.planId}/recap');
      return;
    }
    await showHueSheet<void>(
      context,
      title: 'A page with a link',
      builder: (_, _) => _SharePage(planId: widget.planId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final planAsync = ref.watch(planProvider(widget.planId));
    final journalAsync = ref.watch(journalProvider(widget.planId));
    final plan = planAsync.asData?.value;
    final journal = journalAsync.asData?.value;
    if (plan == null || journal == null) {
      final error = planAsync.error ?? journalAsync.error;
      return HuePage(
        back: true,
        onBack: _back,
        title: 'Journal',
        children: [
          if (error != null)
            HueError(
              error: error,
              onRetry: () {
                ref.invalidate(planProvider(widget.planId));
                ref.invalidate(journalProvider(widget.planId));
              },
            )
          else ...[
            const HueLoading(height: 260),
            const HueLoading(height: 180),
          ],
        ],
      );
    }
    final now = ymd(ref.watch(clockProvider)());
    final days = [
      for (final d in plan.days)
        if (d.date.isNotEmpty && d.date.compareTo(now) <= 0) d,
    ];
    final empty =
        journal.photos.isEmpty &&
        days.every((d) => d.line.isEmpty && seenOn(d).isEmpty);
    // Lines are written on the way, or later on when the trip is over.
    final canClose =
        plan.summary.startedAt.isNotEmpty ||
        (plan.canEdit && plan.summary.isOver(ref.watch(clockProvider)()));
    // Niya can put the first words down, once they are home.
    final open = plan.canEdit && plan.summary.isOver(ref.watch(clockProvider)())
        ? days.where((d) => d.line.isEmpty).length
        : 0;
    return HuePage(
      back: true,
      onBack: _back,
      title: plan.summary.title,
      sub: plan.summary.dateRange,
      titleScrolls: true,
      onRefresh: _refresh,
      footer: empty
          ? null
          : HueButton('Share your trip', onPressed: () => _share(plan)),
      children: [
        if (OfflineNote.shows(ref))
          OfflineNote(key: const ValueKey('offline'), planId: widget.planId),
        if (days.isEmpty)
          Text(
            'Your journal begins on the first day of the trip.',
            style: Hue.body(15, height: 1.45),
          )
        else ...[
          _Cover(plan: plan, journal: journal),
          if (empty)
            Text(
              'Add a few photos to any day. They stay between the people on this trip until you share them.',
              style: Hue.body(15, color: Hue.ink2, height: 1.45),
            ),
          if (open > 0)
            _Choice(
              icon: Icons.auto_awesome_rounded,
              title: 'Let Niya write it',
              sub: open == days.length
                  ? 'A few lines for each day. You read them first'
                  : 'Lines for the $open ${open == 1 ? 'day' : 'days'} without words. You read them first',
              onTap: () => context.push(
                '/trips/plan/${widget.planId}/journal/write',
              ),
            ),
          for (final d in days)
            _Day(
              key: ValueKey('day ${d.n}'),
              planId: widget.planId,
              day: d,
              cover: journal.photos.firstOrNull?.id,
              onLine: canClose
                  ? () => context.push(
                      '/trips/plan/${widget.planId}/close/${d.n}',
                    )
                  : null,
            ),
        ],
      ],
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.plan, required this.journal});
  final PlanView plan;
  final Journal journal;

  @override
  Widget build(BuildContext context) {
    final photo = journal.photos.firstOrNull;
    final facts = Text(
      tripFacts(plan, journal.photos.length),
      style: Hue.body(15, weight: FontWeight.w600, color: Hue.ink2),
    );
    if (photo == null) return facts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 4 / 3,
          child: PhotoTile(
            photo: photo,
            size: MediaQuery.sizeOf(context).width / 1.6,
            radius: 24,
            onTap: () => openPhoto(context, plan.summary.id, photo),
          ),
        ),
        const SizedBox(height: 12),
        facts,
      ],
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({
    super.key,
    required this.planId,
    required this.day,
    required this.cover,
    required this.onLine,
  });
  final String planId;
  final PlanDay day;
  final String? cover;
  final VoidCallback? onLine;

  @override
  Widget build(BuildContext context) {
    final seen = seenOn(day);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            NumberDisc('${day.n}'),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                [day.label, day.where].where((e) => e.isNotEmpty).join(', '),
                style: Hue.display(19),
              ),
            ),
          ],
        ),
        if (day.line.isNotEmpty || onLine != null)
          InkWell(
            onTap: onLine,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: day.line.isEmpty
                  ? Text(
                      'Write a line about this day',
                      style: Hue.body(
                        14,
                        weight: FontWeight.w600,
                        color: Hue.link,
                      ),
                    )
                  : Text(day.line, style: Hue.body(17, height: 1.5)),
            ),
          )
        else
          const SizedBox(height: 12),
        DayPhotos(planId: planId, day: day.n, wall: true, cover: cover),
        if (seen.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final name in seen)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Hue.mint,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    name,
                    style: Hue.body(
                      13,
                      weight: FontWeight.w600,
                      color: Hue.green,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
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
    onTap: onTap,
    child: Row(
      children: [
        Icon(icon, color: Hue.link),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Hue.body(16, weight: FontWeight.w700)),
              Text(sub, style: Hue.body(13, color: Hue.muted, height: 1.4)),
            ],
          ),
        ),
        Icon(Icons.chevron_right_rounded, color: Hue.ink),
      ],
    ),
  );
}

/// The link to the journal, for the person who made the trip.
class _SharePage extends ConsumerStatefulWidget {
  const _SharePage({required this.planId});
  final String planId;

  @override
  ConsumerState<_SharePage> createState() => _SharePageState();
}

class _SharePageState extends ConsumerState<_SharePage> {
  bool _busy = false;
  bool _copied = false;
  bool? _lines;
  String _error = '';

  Future<bool> _set({
    bool on = true,
    bool? withLines,
    bool fresh = false,
  }) async {
    setState(() {
      _busy = true;
      _error = '';
      _copied = false;
    });
    try {
      await ref
          .read(journalProvider(widget.planId).notifier)
          .share(on: on, withLines: withLines, fresh: fresh);
      return true;
    } catch (e) {
      // Under the buttons: a toast would sit behind the sheet.
      _error = hueError(e);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send(String title, Journal journal) async {
    if (journal.code.isEmpty &&
        !await _set(withLines: _lines ?? journal.withLines)) {
      return;
    }
    if (!mounted) return;
    final code =
        ref.read(journalProvider(widget.planId)).asData?.value.code ?? '';
    if (code.isEmpty) return;
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        text: '$title: ${journalLink(code)}',
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final journal = ref.watch(journalProvider(widget.planId)).asData?.value;
    final plan = ref.watch(planProvider(widget.planId)).asData?.value;
    if (journal == null || plan == null) return const HueLoading(height: 160);
    if (!journal.canShare) {
      return Text(
        journal.shared
            ? 'This journal is shared already. The person who made the trip has the link.'
            : 'The person who made the trip can share a page. You can still make pictures.',
        style: Hue.body(15, height: 1.45),
      );
    }
    final live = plan.summary.isLive(ref.watch(clockProvider)());
    final hidden = journal.photos.where((p) => !p.shared).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Anyone with the link sees your photos, the places you ticked and the dates. Never your bookings, codes or notes.',
          style: Hue.body(14, color: Hue.ink2, height: 1.45),
        ),
        if (hidden > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '$hidden ${hidden == 1 ? 'photo is' : 'photos are'} kept out.',
              style: Hue.body(14, color: Hue.ink2),
            ),
          ),
        if (live)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'You are still travelling: the page shows where you are.',
              style: Hue.body(14, color: Hue.warn, height: 1.45),
            ),
          ),
        const SizedBox(height: 10),
        HueSwitchRow(
          title: 'Show what we wrote',
          value: _lines ?? journal.withLines,
          onChanged: (on) async {
            setState(() => _lines = on);
            // A page that is out already follows the choice.
            if (journal.code.isNotEmpty && !await _set(withLines: on)) {
              if (mounted) setState(() => _lines = !on);
            }
          },
        ),
        const SizedBox(height: 10),
        HueButton(
          'Send the link',
          icon: Icons.ios_share_rounded,
          busy: _busy,
          onPressed: () => _send(plan.summary.title, journal),
        ),
        if (journal.code.isNotEmpty)
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              _small(_copied ? 'Copied' : 'Copy link', () async {
                await Clipboard.setData(
                  ClipboardData(text: journalLink(journal.code)),
                );
                if (mounted) setState(() => _copied = true);
              }),
              _small('New link', () => _set(fresh: true)),
              _small('Stop sharing', () => _set(on: false)),
            ],
          ),
        if (_error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error, style: Hue.body(13, color: Hue.warn)),
          ),
      ],
    );
  }

  Widget _small(String text, VoidCallback onTap) => TextButton(
    onPressed: _busy ? null : onTap,
    style: TextButton.styleFrom(
      minimumSize: const Size(44, 44),
      foregroundColor: Hue.link,
    ),
    child: Text(
      text,
      style: Hue.body(14, weight: FontWeight.w600, color: Hue.link),
    ),
  );
}

/// On the plan, once the trip has begun: the way to its journal.
class JournalBar extends ConsumerWidget {
  const JournalBar({super.key, required this.planId});
  final String planId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(planProvider(planId)).asData?.value;
    // Once they are home it is the main thing to do here.
    final over = plan?.summary.isOver(ref.watch(clockProvider)()) ?? false;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: HueCard(
        color: Hue.sand,
        radius: 18,
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        onTap: () => context.push('/trips/plan/$planId/journal'),
        child: Row(
          children: [
            if (over) ...[
              Icon(Icons.photo_album_outlined, color: Hue.link),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Your journal of this trip',
                    style: Hue.body(15, weight: FontWeight.w700),
                  ),
                  if (over)
                    Text(
                      'Add photos and a line for each day',
                      style: Hue.body(13, color: Hue.ink2, height: 1.4),
                    ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: Hue.ink),
          ],
        ),
      ),
    );
  }
}
