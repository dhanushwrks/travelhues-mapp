import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/env.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import 'invite_by_email.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'travel_booking.dart' show tripInput;

String tripLink(String code) => '${AppEnv.apiBaseUrl}/trip/$code';

/// Who is on the trip, and the link that brings the others in.
Future<void> showShareTrip(
  BuildContext context,
  String planId, {
  bool past = false,
}) async {
  final left = await showHueSheet<bool>(
    context,
    title: past ? 'Share this trip' : 'Plan it together',
    sub: past
        ? 'For someone who wants to go there too.'
        : 'One trip, always up to date for everyone.',
    builder: (_, _) => _ShareTrip(planId: planId),
  );
  if (left == true && context.mounted) context.go('/trips');
}

class _ShareTrip extends ConsumerStatefulWidget {
  const _ShareTrip({required this.planId});
  final String planId;

  @override
  ConsumerState<_ShareTrip> createState() => _ShareTripState();
}

class _ShareTripState extends ConsumerState<_ShareTrip> {
  bool _busy = false;
  bool _copied = false;

  Future<bool> _run(Future<void> Function() call) async {
    setState(() => _busy = true);
    try {
      await call();
      return true;
    } catch (e) {
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            content: Text(hueError(e), style: Hue.body(14)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Close'),
              ),
            ],
          ),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  PlanController get _plan => ref.read(planProvider(widget.planId).notifier);

  Future<void> _send(PlanView plan, String role) async {
    if (plan.summary.share.code.isEmpty ||
        plan.summary.share.codeRole != role) {
      if (!await _run(() => _plan.setInvite(on: true, role: role))) return;
    }
    final now = ref.read(planProvider(widget.planId)).asData?.value;
    final code = now?.summary.share.code ?? '';
    if (code.isEmpty) return;
    final s = now!.summary;
    await Share.share(
      s.isOver()
          ? 'My trip: ${s.title} (${s.dateRange}). Open it and use it for yours: ${tripLink(code)}\nOr use the code $code in the TravelHues app.'
          : 'Plan ${s.title} with me (${s.dateRange}): ${tripLink(code)}\nOr join with the code $code in the TravelHues app.',
    );
  }

  Future<bool> _sure(String title, String text, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(yes),
            ),
          ],
        ),
      ) ??
      false;

  String _role = '';

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(planProvider(widget.planId)).asData?.value;
    if (plan == null) return const HueLoading(height: 160);
    final share = plan.summary.share;
    final owner = share.role == 'owner';
    final over = plan.summary.isOver();
    // Back home it is something to look at, unless they say otherwise.
    final role = _role.isNotEmpty
        ? _role
        : over && share.code.isEmpty
        ? 'viewer'
        : share.codeRole;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (owner) ...[
          Text('PEOPLE YOU INVITE', style: Hue.label()),
          const SizedBox(height: 8),
          HueSegment(
            options: const ['Can edit', 'Can only look'],
            value: role == 'viewer' ? 'Can only look' : 'Can edit',
            onChanged: (v) {
              final next = v == 'Can edit' ? 'editor' : 'viewer';
              setState(() => _role = next);
              // A link that is out already follows the choice.
              if (share.code.isNotEmpty) {
                _run(() => _plan.setInvite(role: next));
              }
            },
          ),
          const SizedBox(height: 6),
          Text(
            role == 'viewer'
                ? over
                      ? 'They see your days, stays and the notes between them, and can use it all for a trip of their own. Codes, tickets and your journal stay hidden.'
                      : 'They see the days. Booking codes and tickets stay hidden.'
                : 'They can add places and bookings, and see codes and tickets.',
            style: Hue.body(12, color: Hue.muted, height: 1.4),
          ),
          const SizedBox(height: 14),
          InviteByEmail(
            planId: widget.planId,
            role: role == 'viewer' ? 'viewer' : 'editor',
          ),
          const SizedBox(height: 12),
          HueButton(
            'Share the link',
            secondary: true,
            icon: Icons.ios_share_rounded,
            busy: _busy,
            onPressed: () => _send(plan, role),
          ),
          if (share.code.isNotEmpty) ...[
            const SizedBox(height: 10),
            HueCard(
              padding: const EdgeInsets.fromLTRB(16, 8, 6, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Trip code',
                          style: Hue.body(12, color: Hue.muted),
                        ),
                        Text(
                          share.code,
                          style: Hue.body(18, weight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: tripLink(share.code)),
                      );
                      if (mounted) setState(() => _copied = true);
                    },
                    icon: Icon(
                      _copied ? Icons.check_rounded : Icons.link_rounded,
                      size: 18,
                      color: Hue.link,
                    ),
                    label: Text(
                      _copied ? 'Copied' : 'Copy link',
                      style: Hue.body(
                        13,
                        weight: FontWeight.w700,
                        color: Hue.link,
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Link options',
                    icon: Icon(Icons.more_vert_rounded, color: Hue.ink2),
                    onSelected: (v) async {
                      if (v == 'fresh') {
                        if (await _sure(
                          'Make a new link?',
                          'The old link and code stop working. People already on the trip stay.',
                          'New link',
                        )) {
                          await _run(
                            () => _plan.setInvite(on: true, fresh: true),
                          );
                        }
                      } else {
                        await _run(() => _plan.setInvite(on: false));
                      }
                      if (mounted) setState(() => _copied = false);
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'fresh',
                        child: Text('Make a new link'),
                      ),
                      PopupMenuItem(
                        value: 'off',
                        child: Text('Turn the link off'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Anyone with the link can see the places and days on the web, and join. Flights, stays, notes and codes are not on that page.',
              style: Hue.body(12, color: Hue.muted, height: 1.4),
            ),
          ],
          const SizedBox(height: 20),
        ],
        if (share.people.isNotEmpty) ...[
          Text('ON THIS TRIP', style: Hue.label()),
          const SizedBox(height: 8),
          HueCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                for (final p in share.people)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        HueAvatar(name: p.name, image: p.avatarUrl, size: 38),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.you ? '${p.name} (you)' : p.name,
                                style: Hue.body(14, weight: FontWeight.w700),
                              ),
                              Text(switch (p.role) {
                                'owner' => 'Made this trip',
                                'viewer' => 'Can only look',
                                _ => 'Can edit',
                              }, style: Hue.body(12, color: Hue.muted)),
                            ],
                          ),
                        ),
                        if (owner && !p.you)
                          PopupMenuButton<String>(
                            tooltip: 'Options for ${p.name}',
                            enabled: !_busy,
                            icon: Icon(
                              Icons.more_vert_rounded,
                              color: Hue.ink2,
                            ),
                            onSelected: (v) async {
                              if (v != 'remove') {
                                await _run(() => _plan.setPerson(p.id, v));
                              } else if (await _sure(
                                'Remove ${p.name}?',
                                'They no longer see this trip. What they added stays.',
                                'Remove',
                              )) {
                                await _run(() => _plan.removePerson(p.id));
                              }
                            },
                            itemBuilder: (_) => [
                              if (p.role == 'viewer')
                                const PopupMenuItem(
                                  value: 'editor',
                                  child: Text('Let them edit'),
                                )
                              else
                                const PopupMenuItem(
                                  value: 'viewer',
                                  child: Text('Only let them look'),
                                ),
                              const PopupMenuItem(
                                value: 'remove',
                                child: Text('Remove from the trip'),
                              ),
                            ],
                          ),
                        if (!owner && p.you)
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () async {
                                    if (!await _sure(
                                      'Leave this trip?',
                                      'You no longer see it. What you added stays for the others.',
                                      'Leave',
                                    )) {
                                      return;
                                    }
                                    final ok = await _run(
                                      () => ref
                                          .read(plannerRepositoryProvider)
                                          .leave(widget.planId, p.id),
                                    );
                                    if (!ok || !context.mounted) return;
                                    ref.invalidate(myPlansProvider);
                                    Navigator.of(context).pop(true);
                                  },
                            child: Text(
                              'Leave',
                              style: Hue.body(
                                13,
                                weight: FontWeight.w700,
                                color: Hue.warn,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// ───────────────────────────── Joining ─────────────────────────────

/// Types a code someone read out or sent.
Future<void> showJoinTrip(BuildContext context) async {
  final code = await showHueSheet<String>(
    context,
    title: 'Join a trip',
    sub: 'Type the code, or paste the invite link.',
    builder: (_, _) => const _JoinForm(),
  );
  if (code != null && context.mounted) context.push('/trips/join/$code');
}

/// The code in a link or a message; '' when there is none.
String codeIn(String text) {
  final link = RegExp(r'/(?:trip|join)/([A-Za-z0-9-]+)').firstMatch(text);
  final raw = link?.group(1) ?? text.trim();
  final code = raw.replaceAll(RegExp('[^A-Za-z0-9]'), '').toUpperCase();
  return code.length == 8 ? code : '';
}

class _JoinForm extends StatefulWidget {
  const _JoinForm();

  @override
  State<_JoinForm> createState() => _JoinFormState();
}

class _JoinFormState extends State<_JoinForm> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = codeIn(_code.text);
    void go() {
      if (code.isNotEmpty) Navigator.of(context).pop(code);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _code,
          autofocus: true,
          maxLength: 300,
          textCapitalization: TextCapitalization.characters,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => go(),
          style: Hue.body(18, weight: FontWeight.w700),
          decoration: tripInput('8 letters and numbers', label: 'Trip code'),
        ),
        const SizedBox(height: 14),
        HueButton('Find the trip', onPressed: code.isEmpty ? null : go),
      ],
    );
  }
}

final _inviteProvider = FutureProvider.autoDispose.family<TripInvite, String>(
  (ref, code) => ref.watch(plannerRepositoryProvider).invite(code),
);

/// What an invite link opens: the trip, who asks, and one button.
class JoinTripScreen extends ConsumerStatefulWidget {
  const JoinTripScreen({super.key, required this.code});
  final String code;

  @override
  ConsumerState<JoinTripScreen> createState() => _JoinTripScreenState();
}

class _JoinTripScreenState extends ConsumerState<JoinTripScreen> {
  bool _busy = false;

  Future<void> _join(TripInvite invite) async {
    if (invite.planId.isNotEmpty) {
      return context.go('/trips/plan/${invite.planId}');
    }
    if (ref.read(sessionProvider).value == null) {
      context.push(
        '/login?next=${Uri.encodeComponent('/trips/join/${widget.code}')}',
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final id = await ref.read(plannerRepositoryProvider).join(widget.code);
      ref.invalidate(myPlansProvider);
      if (mounted) context.go('/trips/plan/$id');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      hueToast(context, hueError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = ref.watch(sessionProvider).value != null;
    final invite = ref.watch(_inviteProvider(widget.code));
    return HuePage(
      back: true,
      onBack: () => context.canPop() ? context.pop() : context.go('/trips'),
      title: 'Join a trip',
      children: [
        invite.when(
          loading: () => const HueLoading(height: 320),
          error: (e, _) => HueError(
            error: e,
            onRetry: () => ref.invalidate(_inviteProvider(widget.code)),
          ),
          data: (i) => HueCard(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: 170, child: StockArt(i.cover)),
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${i.owner} invited you to',
                        style: Hue.body(13, color: Hue.muted),
                      ),
                      const SizedBox(height: 2),
                      Text(i.title, style: Hue.display(26)),
                      const SizedBox(height: 4),
                      Text(
                        [
                          i.dateRange,
                          i.places.join(', '),
                        ].where((e) => e.isNotEmpty).join('\n'),
                        style: Hue.body(14, color: Hue.ink2, height: 1.5),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        i.role == 'viewer'
                            ? 'You can follow the plan day by day.'
                            : 'You can change the plan and add your own bookings.',
                        style: Hue.body(13, color: Hue.muted, height: 1.4),
                      ),
                      const SizedBox(height: 16),
                      HueButton(
                        i.planId.isNotEmpty
                            ? 'Open the trip'
                            : signedIn
                            ? 'Join the trip'
                            : 'Sign in to join',
                        busy: _busy,
                        onPressed: () => _join(i),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
