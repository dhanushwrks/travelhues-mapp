import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/models/story.dart';
import '../../shared/widgets/motion.dart';
import 'trip_models.dart';
import 'trip_repository.dart';
import 'trip_widgets.dart';

/// The "plan together" strip on a trip: travellers, reservations, expenses.
class TripHub extends ConsumerWidget {
  const TripHub({super.key, required this.story});

  final Story story;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slug = story.slug;
    final info = ref.watch(tripInfoProvider(slug)).value;
    final reservations = ref.watch(reservationsProvider(slug)).value;
    final ledger = ref.watch(ledgerProvider(slug)).value;
    final username = ref.watch(sessionProvider).value?.username ?? '';
    final self = info == null ? null : me(info, username);

    final people = info?.members.length ?? story.collab?.members ?? 1;
    final String travellersLine;
    if (info == null) {
      travellersLine = '$people ${people == 1 ? 'traveller' : 'travellers'}';
    } else if (info.members.length == 1) {
      travellersLine = info.isOwner ? 'Invite up to ${info.maxMembers - 1} friends' : 'Just you';
    } else {
      travellersLine = info.members.map((m) => m.userId == self?.userId ? 'You' : m.displayName.split(' ').first).join(', ');
    }

    final owed = self == null ? null : ledger?.balanceOf(self.userId)?.netInr;
    final String expensesLine;
    if (ledger == null) {
      expensesLine = 'Split costs';
    } else if (ledger.expenses.isEmpty) {
      expensesLine = 'Nothing yet';
    } else if (owed != null && owed.abs() >= 0.01) {
      expensesLine = owed > 0 ? 'You are owed ${formatInrExact(owed)}' : 'You owe ${formatInrExact(-owed)}';
    } else {
      expensesLine = '${formatInrExact(ledger.totalInr)} · settled';
    }

    final count = reservations?.length;
    final reservationsLine = count == null
        ? 'Flights, stays, events'
        : count == 0
            ? 'None yet'
            : '$count saved';

    final details = info?.details;
    final hasRide = reservations?.any((item) => item.routed && item.status != ReservationStatus.skipped) ?? false;
    final hasStay = reservations?.any((item) => item.kind == ReservationKind.stay && item.status == ReservationStatus.booked) ?? false;
    final checks = [
      (hasRide, 'Getting there'),
      (hasStay, 'A stay booked'),
      ((info?.members.length ?? 1) > 1, 'Friends invited'),
      (story.spots.isNotEmpty, 'Finds added'),
      (story.itineraries.isNotEmpty, 'Itinerary built'),
    ];
    final done = checks.where((item) => item.$1).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (details != null && details.startDate.isNotEmpty) ...[
          Text(_countdown(details.startDate), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            '${details.startDate} to ${details.endDate} · ${details.days} days',
            style: const TextStyle(color: ThColors.muted, fontSize: 13),
          ),
          if (details.source != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Based on ${details.source!.creatorName}\'s ${details.source!.title}',
                style: const TextStyle(color: ThColors.muted, fontSize: 13),
              ),
            ),
          const SizedBox(height: 12),
        ],
        if (info?.setupOpen == true)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: FilledButton(
              onPressed: () => context.push('/plans/new?resume=${story.slug}'),
              child: const Text('Finish setting up'),
            ),
          ),
        FadeSlideIn(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: ThColors.card,
              borderRadius: BorderRadius.circular(20),
              boxShadow: ThShadows.soft,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Get trip ready · $done of ${checks.length}', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: checks.isEmpty ? 0 : done / checks.length),
                    duration: ThMotion.slow,
                    curve: ThMotion.outExpo,
                    builder: (context, value, _) => LinearProgressIndicator(
                      value: value,
                      minHeight: 6,
                      backgroundColor: ThColors.border,
                      color: ThColors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (index, item) in checks.indexed)
                      FadeSlideIn.index(
                        index,
                        child: Chip(
                          visualDensity: VisualDensity.compact,
                          avatar: Icon(
                            item.$1 ? Icons.check_circle_rounded : Icons.circle_outlined,
                            size: 16,
                            color: item.$1 ? ThColors.primary : ThColors.muted,
                          ),
                          label: Text(item.$2),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (!story.isOwner && story.collab != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              story.isViewer
                  ? '${story.collab!.ownerName}\'s trip · you can view it and add expenses'
                  : '${story.collab!.ownerName}\'s trip · you can edit it',
              style: const TextStyle(color: ThColors.muted, fontSize: 13, height: 1.4),
            ),
          ),
        FadeSlideIn.index(
          0,
          child: _HubTile(
            icon: Icons.group_outlined,
            title: 'Travellers',
            subtitle: travellersLine,
            trailing: info == null || info.members.length < 2 ? null : AvatarStack(members: info.members, size: 30),
            onTap: () => context.push('/plans/$slug/travellers'),
          ),
        ),
        const SizedBox(height: 10),
        FadeSlideIn.index(
          1,
          child: Row(
          children: [
            Expanded(
              child: _HubTile(
                icon: Icons.confirmation_number_outlined,
                title: 'Reservations',
                subtitle: reservationsLine,
                onTap: () => context.push('/plans/$slug/reservations'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _HubTile(
                icon: Icons.forum_outlined,
                title: 'Chat',
                subtitle: 'Plan together',
                onTap: () => context.push('/plans/$slug/chat'),
              ),
            ),
          ],
        ),
        ),
        const SizedBox(height: 10),
        FadeSlideIn.index(
          2,
          child: Row(
          children: [
            Expanded(
              child: _HubTile(
                icon: Icons.movie_outlined,
                title: 'Shared links',
                subtitle: 'Reels and posts',
                onTap: () => context.push('/plans/$slug/inbox'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _HubTile(
                icon: Icons.folder_open_outlined,
                title: 'Documents',
                subtitle: 'IDs and vouchers',
                onTap: () => context.push('/plans/$slug/vault'),
              ),
            ),
          ],
        ),
        ),
        const SizedBox(height: 10),
        FadeSlideIn.index(
          3,
          child: _HubTile(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Expenses',
            subtitle: expensesLine,
            accent: owed != null && owed < -0.01,
            onTap: () => context.push('/plans/$slug/expenses'),
          ),
        ),
      ],
    );
  }
}

String _countdown(String start) {
  final day = DateTime.tryParse(start);
  if (day == null) return start;
  final today = DateTime.now();
  final from = DateTime(today.year, today.month, today.day);
  final target = DateTime(day.year, day.month, day.day);
  final delta = target.difference(from).inDays;
  if (delta > 1) return 'In $delta days';
  if (delta == 1) return 'Tomorrow';
  if (delta == 0) return 'Today';
  if (delta == -1) return 'Yesterday';
  return '${-delta} days ago';
}

class _HubTile extends StatelessWidget {
  const _HubTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
    this.accent = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: ThColors.card,
          borderRadius: BorderRadius.circular(20),
          boxShadow: ThShadows.soft,
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: ThColors.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: ThColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: accent ? ThColors.primary : ThColors.muted,
                      fontSize: 12.5,
                      height: 1.3,
                      fontWeight: accent ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
      ),
    );
  }
}
