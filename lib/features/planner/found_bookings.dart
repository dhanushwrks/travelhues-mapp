import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import 'attachments.dart' show openExternal;
import 'day_parts.dart' show NumberDisc;
import 'planner_models.dart';
import 'planner_repository.dart';

/// What was found in emails people forwarded. Looks again when they come back
/// from their mail app, and while an email is being read.
final foundInboxProvider = FutureProvider.autoDispose<FoundInbox>((ref) async {
  if (ref.watch(sessionProvider).value == null) return const FoundInbox();
  final back = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(back.dispose);
  final inbox = await ref.watch(plannerRepositoryProvider).foundInbox();
  if (inbox.reading > 0 && ref.mounted) {
    final again = Timer(const Duration(seconds: 6), ref.invalidateSelf);
    ref.onDispose(again.cancel);
  }
  return inbox;
}, retry: (_, _) => null);

/// An email that waits for a trip to be made for it: the new trip opens the
/// check page once it is there.
final foundWaitingProvider =
    NotifierProvider<FoundWaiting, ({String mail, String plan})?>(
      FoundWaiting.new,
    );

class FoundWaiting extends Notifier<({String mail, String plan})?> {
  @override
  ({String mail, String plan})? build() => null;

  void wait(String mail) =>
      state = mail.isEmpty ? null : (mail: mail, plan: '');

  void made(String plan) {
    final now = state;
    if (now != null) state = (mail: now.mail, plan: plan);
  }

  /// The email for this new trip, once.
  String take(String plan) {
    final now = state;
    if (now == null || now.plan != plan) return '';
    state = null;
    return now.mail;
  }
}

String _count(int n) => n == 1 ? '1 booking' : '$n bookings';

/// One email in a few words.
String foundTitle(FoundMail m) {
  final n = m.bookings.length;
  if (m.unreadable) return 'We could not read an email you sent';
  if (m.cancelled) {
    return n == 1 ? 'A booking was cancelled' : '$n bookings were cancelled';
  }
  if (m.change == 'changed') {
    return n == 1 ? 'A booking has changed' : '$n bookings have changed';
  }
  return 'We found ${_count(n)}';
}

String foundTrip(String title) => title.isEmpty
    ? ''
    : title.toLowerCase().endsWith('trip')
    ? 'For your $title'
    : 'For $title';

/// "We found 2 bookings", until they are checked. Everything, or what may
/// belong on one trip.
class FoundBookingsCard extends ConsumerWidget {
  const FoundBookingsCard({super.key, this.planId = ''});
  final String planId;

  static List<FoundMail> _of(FoundInbox inbox, String planId) => [
    for (final m in inbox.items)
      if (planId.isEmpty || m.isFor(planId)) m,
  ];

  /// Whether there is anything to show, for pages that keep space around it.
  static bool shows(WidgetRef ref, {String planId = ''}) {
    final inbox = ref.watch(foundInboxProvider).value;
    return inbox != null &&
        inbox.on &&
        (_of(inbox, planId).isNotEmpty || inbox.reading > 0);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inbox = ref.watch(foundInboxProvider).value ?? const FoundInbox();
    final items = _of(inbox, planId);
    if (!inbox.on || (items.isEmpty && inbox.reading == 0)) {
      return const SizedBox.shrink();
    }
    if (items.isEmpty) {
      return HueCard(
        color: Hue.mint,
        child: Row(
          children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Hue.green,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                'Reading your email. This takes a minute.',
                style: Hue.body(14, color: Hue.green, height: 1.35),
              ),
            ),
          ],
        ),
      );
    }
    final one = items.length == 1 ? items.first : null;
    final plain = items.every((m) => !m.unreadable && m.change.isEmpty);
    final trips = {for (final m in items) m.tripTitle};
    final title = one != null
        ? foundTitle(one)
        : plain
        ? 'We found ${_count(items.fold(0, (n, m) => n + m.bookings.length))}'
        : '${items.length} emails to check';
    final trip = planId.isNotEmpty || trips.length != 1
        ? ''
        : foundTrip(trips.first);
    return HueCard(
      color: Hue.mint,
      onTap: () => context.push(
        one == null
            ? '/found'
            : '/found/${one.id}${planId.isEmpty ? '' : '?plan=$planId'}',
      ),
      child: Row(
        children: [
          const Icon(
            Icons.mark_email_read_outlined,
            color: Hue.green,
            size: 30,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Hue.body(
                    16,
                    weight: FontWeight.w700,
                    color: Hue.green,
                  ),
                ),
                Text(
                  [
                    if (trip.isNotEmpty) '$trip.',
                    one?.unreadable ?? false
                        ? 'See what you can do.'
                        : one?.cancelled ?? false
                        ? 'See if it is on your trip.'
                        : 'Check and add.',
                  ].join(' '),
                  style: Hue.body(13, color: Hue.green, height: 1.35),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: Hue.green),
        ],
      ),
    );
  }
}

/// Every email that waits to be checked.
class FoundBookingsScreen extends ConsumerWidget {
  const FoundBookingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inbox = ref.watch(foundInboxProvider);
    return HuePage(
      back: true,
      title: 'From your emails',
      sub: 'Check each one. Nothing is added by itself.',
      onRefresh: () async => ref.invalidate(foundInboxProvider),
      children: [
        if (inbox.value case final box?) ...[
          if (box.items.isEmpty)
            Text(
              box.reading > 0
                  ? 'Reading your email. This takes a minute.'
                  : 'All done. Nothing is waiting.',
              style: Hue.body(14, color: Hue.muted),
            ),
          for (final m in box.items)
            HueCard(
              key: ValueKey(m.id),
              padding: const EdgeInsets.all(14),
              onTap: () => context.push('/found/${m.id}'),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          foundTitle(m),
                          style: Hue.body(16, weight: FontWeight.w700),
                        ),
                        if (m.bookings.isNotEmpty)
                          Text(
                            [
                              for (final b in m.bookings)
                                b.title.isEmpty ? b.kind : b.title,
                            ].join(', '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Hue.body(14, color: Hue.ink2, height: 1.4),
                          ),
                        Text(
                          [
                            foundTrip(m.tripTitle),
                            if (m.receivedAt case final at?)
                              'sent ${shortDate(at)}',
                          ].where((e) => e.isNotEmpty).join(', '),
                          style: Hue.body(13, color: Hue.muted),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Hue.muted),
                ],
              ),
            ),
          if (box.on) const ForwardCard(),
        ] else if (inbox.hasError)
          HueError(
            error: inbox.error!,
            onRetry: () => ref.invalidate(foundInboxProvider),
          )
        else
          const HueLoading(height: 120),
      ],
    );
  }
}

Future<void> _copy(BuildContext context, String text, String done) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) hueToast(context, done);
}

/// The address to forward to, in reach. A tap explains how it works.
class ForwardCard extends ConsumerWidget {
  const ForwardCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inbox = ref.watch(foundInboxProvider).value;
    if (inbox == null || !inbox.on) return const SizedBox.shrink();
    return HueCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
      onTap: () => showForwardBookings(context),
      child: Row(
        children: [
          const Icon(Icons.forward_to_inbox_outlined, color: Hue.green),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Forward your bookings',
                  style: Hue.body(15, weight: FontWeight.w700),
                ),
                Text(inbox.address, style: Hue.body(13, color: Hue.muted)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copy the address',
            icon: const Icon(Icons.copy_rounded, size: 20, color: Hue.link),
            onPressed: () => _copy(context, inbox.address, 'Address copied'),
          ),
        ],
      ),
    );
  }
}

Future<void> showForwardBookings(BuildContext context) => showHueSheet<void>(
  context,
  title: 'Forward your bookings',
  sub: 'Flights, stays, trains and tours, straight from your email.',
  builder: (_, _) => const _Forward(),
);

class _Forward extends ConsumerWidget {
  const _Forward();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inbox = ref.watch(foundInboxProvider).value ?? const FoundInbox();
    Widget step(int n, String text, [Widget? more]) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NumberDisc('$n'),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(text, style: Hue.body(15, height: 1.4)),
                ),
                ?more,
              ],
            ),
          ),
        ],
      ),
    );
    Widget copyRow(String text, String label, String done) => Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.only(left: 14),
      decoration: BoxDecoration(
        color: Hue.sand,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: SelectableText(
              text,
              style: Hue.body(15, weight: FontWeight.w700),
            ),
          ),
          IconButton(
            tooltip: label,
            icon: const Icon(Icons.copy_rounded, size: 20, color: Hue.link),
            onPressed: () => _copy(context, text, done),
          ),
        ],
      ),
    );
    final from = inbox.sendFrom;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        step(1, 'Open the confirmation in your email app and tap Forward.'),
        step(
          2,
          from.isEmpty ? 'Send it to:' : 'Send it from $from to:',
          copyRow(inbox.address, 'Copy the address', 'Address copied'),
        ),
        step(3, 'We find the bookings. You check them here, then add them.'),
        if (!inbox.proven && inbox.code.isNotEmpty) ...[
          HueCard(
            color: Hue.blush,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'The first time, send your code',
                  style: Hue.body(15, weight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  'It shows us the email address is yours, so nobody else can send bookings to you.',
                  style: Hue.body(13, color: Hue.ink2, height: 1.4),
                ),
                copyRow(inbox.code, 'Copy the code', 'Code copied'),
                const SizedBox(height: 10),
                HueButton(
                  'Email us the code',
                  icon: Icons.mail_outline_rounded,
                  onPressed: () => openExternal(context, codeMail(inbox)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        for (final address in inbox.alsoFrom)
          Row(
            children: [
              Expanded(
                child: Text(
                  'Also from $address',
                  style: Hue.body(14, color: Hue.ink2),
                ),
              ),
              TextButton(
                onPressed: () async {
                  try {
                    await ref
                        .read(plannerRepositoryProvider)
                        .forgetSender(address);
                    ref.invalidate(foundInboxProvider);
                  } catch (e) {
                    if (context.mounted) hueToast(context, hueError(e));
                  }
                },
                child: Text(
                  'Remove',
                  style: Hue.body(13, weight: FontWeight.w700, color: Hue.warn),
                ),
              ),
            ],
          ),
        if (inbox.proven && inbox.code.isNotEmpty) ...[
          Text(
            'Another address, such as work? Send us your code from it once.',
            style: Hue.body(13, color: Hue.ink2, height: 1.4),
          ),
          copyRow(inbox.code, 'Copy the code', 'Code copied'),
          const SizedBox(height: 14),
        ],
        Text(
          'Forward each email yourself: automatic forwarding does not work. Google\'s AI reads the email to find the bookings. We delete it an hour after you add or dismiss them, and after 30 days at the latest.',
          style: Hue.body(12, color: Hue.muted, height: 1.45),
        ),
      ],
    );
  }
}

/// A new email with the address and the code filled in.
String codeMail(FoundInbox inbox) =>
    'mailto:${inbox.address}?subject=${Uri.encodeComponent('My code ${inbox.code}')}&body=${Uri.encodeComponent('My Travelhues code is ${inbox.code}')}';
