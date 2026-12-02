import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/models/story.dart';
import '../../shared/widgets/motion.dart';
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
        _HubTile(
          icon: Icons.group_outlined,
          title: 'Travellers',
          subtitle: travellersLine,
          trailing: info == null || info.members.length < 2 ? null : AvatarStack(members: info.members, size: 30),
          onTap: () => context.push('/plans/$slug/travellers'),
        ),
        const SizedBox(height: 10),
        Row(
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
                icon: Icons.account_balance_wallet_outlined,
                title: 'Expenses',
                subtitle: expensesLine,
                accent: owed != null && owed < -0.01,
                onTap: () => context.push('/plans/$slug/expenses'),
              ),
            ),
          ],
        ),
      ],
    );
  }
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
