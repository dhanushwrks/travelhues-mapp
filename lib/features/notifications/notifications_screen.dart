import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session.dart';
import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import 'notifications.dart';

/// The bell in a page's header, with how many are new.
class NoticeBell extends ConsumerWidget {
  const NoticeBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(inboxProvider).value?.unread ?? 0;
    return HueRoundButton(
      icon: unread > 0
          ? Icons.notifications_rounded
          : Icons.notifications_none_rounded,
      label: 'Notifications',
      badge: unread,
      onTap: () => context.push('/notifications'),
    );
  }
}

/// `/notifications`: what happened on their trips, bookings and orders.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inbox = ref.watch(inboxProvider);
    final items = inbox.value?.items ?? const <AppNotice>[];
    final unread = inbox.value?.unread ?? 0;
    final creator = ref.watch(sessionProvider).value?.role == SessionRole.tcc;
    final parts = noticeDays(items, DateTime.now());
    return HuePage(
      back: true,
      title: 'Notifications',
      onRefresh: () => ref.read(inboxProvider.notifier).refresh(),
      children: [
        if (inbox.isLoading && !inbox.hasValue)
          const HueLoading(height: 240)
        else if (inbox.hasError && !inbox.hasValue)
          HueError(
            error: inbox.error!,
            onRetry: () => ref.invalidate(inboxProvider),
          )
        else if (items.isEmpty)
          _Nothing(creator: creator)
        else
          // One part: the page puts its own space between parts.
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, part) in parts.indexed) ...[
                if (i > 0) const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
                        child: Text(
                          part.label,
                          style: Hue.body(
                            13,
                            weight: FontWeight.w700,
                            color: Hue.muted,
                          ),
                        ),
                      ),
                    ),
                    if (i == 0 && unread > 0)
                      TextButton(
                        onPressed: () =>
                            ref.read(inboxProvider.notifier).readAll(),
                        style: TextButton.styleFrom(
                          foregroundColor: Hue.link,
                          minimumSize: const Size(44, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                        ),
                        child: Text(
                          'Mark all read',
                          style: Hue.body(
                            13,
                            weight: FontWeight.w700,
                            color: Hue.link,
                          ),
                        ),
                      ),
                  ],
                ),
                HueCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final (i, n) in part.items.indexed) ...[
                        if (i > 0)
                          const Divider(height: 1, indent: 68, color: Hue.line),
                        _NoticeRow(notice: n),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
      ],
    );
  }
}

/// Under the day they came in. Days without any are left out.
List<({String label, List<AppNotice> items})> noticeDays(
  List<AppNotice> items,
  DateTime now,
) {
  final today = DateTime(now.year, now.month, now.day);
  String label(AppNotice n) {
    final at = n.at;
    if (at == null) return 'Earlier';
    final ago = today
        .difference(DateTime(at.year, at.month, at.day))
        .inHours; // A day is 23 to 25 hours when clocks change.
    if (ago < 12) return 'Today';
    if (ago < 36) return 'Yesterday';
    return ago < 7 * 24 - 12 ? 'This week' : 'Earlier';
  }

  final out = <({String label, List<AppNotice> items})>[];
  for (final n in items) {
    final at = label(n);
    if (out.isEmpty || out.last.label != at) out.add((label: at, items: []));
    out.last.items.add(n);
  }
  return out;
}

/// "Now", "12 min", "3 h", "2 days", then the date.
String noticeAge(DateTime? at, DateTime now) {
  if (at == null) return '';
  final ago = now.difference(at);
  if (ago.inMinutes < 1) return 'Now';
  if (ago.inHours < 1) return '${ago.inMinutes} min';
  if (ago.inHours < 24) return '${ago.inHours} h';
  if (ago.inDays < 7) return ago.inDays == 1 ? '1 day' : '${ago.inDays} days';
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${at.day} ${months[at.month - 1]}';
}

({IconData icon, Color color, Color bg}) _look(String kind) => switch (kind) {
  'trip_people' => (
    icon: Icons.group_add_rounded,
    color: Hue.green,
    bg: Hue.mint,
  ),
  'trip_change' => (
    icon: Icons.edit_calendar_rounded,
    color: Hue.green,
    bg: Hue.mint,
  ),
  'trip_reminder' => (
    icon: Icons.event_available_rounded,
    color: Hue.link,
    bg: Hue.blush,
  ),
  'booking_found' => (
    icon: Icons.confirmation_number_rounded,
    color: Hue.green,
    bg: Hue.mint,
  ),
  'reel' => (icon: Icons.movie_filter_rounded, color: Hue.link, bg: Hue.blush),
  'order' || 'order_message' => (
    icon: Icons.chat_bubble_rounded,
    color: Hue.green,
    bg: Hue.mint,
  ),
  'order_reminder' => (
    icon: Icons.schedule_rounded,
    color: Hue.link,
    bg: Hue.blush,
  ),
  'sale' => (icon: Icons.sell_rounded, color: Hue.green, bg: Hue.mint),
  'review' ||
  'trip_review' => (icon: Icons.star_rounded, color: Hue.link, bg: Hue.blush),
  _ => (icon: Icons.notifications_rounded, color: Hue.ink, bg: Hue.hair),
};

class _NoticeRow extends ConsumerWidget {
  const _NoticeRow({required this.notice});
  final AppNotice notice;

  void _open(BuildContext context, WidgetRef ref) {
    if (!notice.read) ref.read(inboxProvider.notifier).readOne(notice.id);
    final page = notice.page;
    if (page.isEmpty) return;
    // Tabs are gone to; every other page comes back here.
    if (page == '/trips' || page == '/creator/earn') {
      context.go(page);
    } else {
      context.push(page);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = _look(notice.kind);
    final age = noticeAge(notice.at, DateTime.now());
    return Semantics(
      button: true,
      label: [
        if (!notice.read) 'New',
        notice.title,
        if (notice.body.isNotEmpty) notice.body,
        age,
      ].join(', '),
      excludeSemantics: true,
      child: InkWell(
        onTap: () => _open(context, ref),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Mark(notice: notice, look: look),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notice.title,
                      style: Hue.body(
                        14.5,
                        height: 1.3,
                        weight: notice.read ? FontWeight.w500 : FontWeight.w700,
                      ),
                    ),
                    if (notice.body.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        notice.body,
                        style: Hue.body(13, color: Hue.muted, height: 1.35),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(age, style: Hue.body(12, color: Hue.muted)),
                  ],
                ),
              ),
              SizedBox(
                width: 18,
                height: 20,
                child: notice.read
                    ? null
                    : const Align(
                        alignment: Alignment.centerRight,
                        child: CircleAvatar(
                          radius: 4.5,
                          backgroundColor: Hue.orange,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Who did it with what it is about, or only what it is about.
class _Mark extends StatelessWidget {
  const _Mark({required this.notice, required this.look});
  final AppNotice notice;
  final ({IconData icon, Color color, Color bg}) look;

  @override
  Widget build(BuildContext context) {
    if (notice.byName.isEmpty) {
      return Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(color: look.bg, shape: BoxShape.circle),
        child: Icon(look.icon, size: 20, color: look.color),
      );
    }
    return SizedBox(
      width: 42,
      height: 42,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          HueAvatar(name: notice.byName, image: notice.byImage, size: 40),
          Positioned(
            right: -3,
            bottom: -3,
            child: Container(
              width: 21,
              height: 21,
              decoration: BoxDecoration(
                color: look.bg,
                shape: BoxShape.circle,
                border: Border.all(color: Hue.white, width: 2),
              ),
              child: Icon(look.icon, size: 11, color: look.color),
            ),
          ),
        ],
      ),
    );
  }
}

class _Nothing extends StatelessWidget {
  const _Nothing({required this.creator});
  final bool creator;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 56),
    child: Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: const BoxDecoration(
            color: Hue.mint,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.notifications_none_rounded,
            size: 32,
            color: Hue.green,
          ),
        ),
        const SizedBox(height: 18),
        Text('Nothing new', style: Hue.display(20)),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 290),
          child: Text(
            creator
                ? 'New requests, messages, sales and reviews show up here.'
                : 'When someone changes a shared trip, a booking is found or a date comes close, it shows up here.',
            textAlign: TextAlign.center,
            style: Hue.body(14, color: Hue.muted, height: 1.45),
          ),
        ),
      ],
    ),
  );
}
