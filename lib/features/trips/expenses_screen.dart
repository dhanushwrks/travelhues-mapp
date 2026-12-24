import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/widgets/motion.dart';
import '../studio/studio_kit.dart';
import 'trip_models.dart';
import 'trip_repository.dart';
import 'trip_widgets.dart';
import '../../shared/hue/hue_kit.dart' show Hue;

Color get _positive => Hue.dark ? Hue.green : const Color(0xFF2E7D4F);

IconData categoryIcon(String category) => switch (category) {
      'food' => Icons.restaurant_outlined,
      'stay' => Icons.bed_outlined,
      'transport' => Icons.directions_car_outlined,
      'activities' => Icons.local_activity_outlined,
      'shopping' => Icons.shopping_bag_outlined,
      _ => Icons.receipt_long_outlined,
    };

String splitLabel(SplitMode mode) => switch (mode) {
      SplitMode.equal => 'Equally',
      SplitMode.quantity => 'By shares',
      SplitMode.percent => 'By percent',
      SplitMode.amount => 'By amount',
    };

/// Who paid what, who owes whom, and the running balance for the trip.
class ExpensesScreen extends ConsumerWidget {
  const ExpensesScreen({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledgerAsync = ref.watch(ledgerProvider(slug));
    final infoAsync = ref.watch(tripInfoProvider(slug));
    final username = ref.watch(sessionProvider).value?.username ?? '';

    return Scaffold(
      appBar: AppBar(title: const Text('Expenses')),
      floatingActionButton: infoAsync.value == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => context.push('/plans/$slug/expenses/new'),
              backgroundColor: ThColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add expense'),
            ),
      body: ledgerAsync.when(
        loading: () => const ThLoading(rows: 3),
        error: (e, _) => _Retry(
          message: apiErrorMessage(e),
          onRetry: () => ref.invalidate(ledgerProvider(slug)),
        ),
        data: (ledger) {
          final info = infoAsync.value;
          if (info == null) {
            return infoAsync.isLoading
                ? const ThLoading(rows: 3)
                : _Retry(message: apiErrorMessage(infoAsync.error ?? ''), onRetry: () => ref.invalidate(tripInfoProvider(slug)));
          }
          final self = me(info, username);
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(tripInfoProvider(slug));
              ref.invalidate(ledgerProvider(slug));
              await ref.read(ledgerProvider(slug).future);
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
              children: [
                _Summary(ledger: ledger, info: info, selfId: self?.userId ?? ''),
                if (ledger.transfers.isNotEmpty) ...[
                  const FormSection('Settle up', hint: 'The fewest payments that clear everyone.'),
                  for (final t in ledger.transfers)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _TransferRow(slug: slug, transfer: t, info: info, selfId: self?.userId ?? ''),
                    ),
                ],
                if (ledger.expenses.isNotEmpty) ...[
                  const FormSection('Expenses'),
                  for (final (i, e) in ledger.expenses.indexed)
                    FadeSlideIn.index(
                      i,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _ExpenseRow(
                          expense: e,
                          info: info,
                          selfId: self?.userId ?? '',
                          onTap: () => showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            builder: (_) => _ExpenseSheet(slug: slug, expense: e, info: info, selfId: self?.userId ?? ''),
                          ),
                        ),
                      ),
                    ),
                ] else
                  Padding(
                    padding: EdgeInsets.only(top: 28),
                    child: Text(
                      'Add the first expense. Say who paid and how to split it, and Travelhues keeps the tally.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: ThColors.muted, height: 1.45),
                    ),
                  ),
                if (ledger.settlements.isNotEmpty) ...[
                  const FormSection('Payments between travellers'),
                  for (final s in ledger.settlements)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _SettlementRow(slug: slug, settlement: s, info: info, selfId: self?.userId ?? ''),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// "You" for the signed-in traveller, otherwise a first name.
String whoIs(TripInfo info, String selfId, String userId) =>
    userId == selfId ? 'You' : info.nameOf(userId);

class _Retry extends StatelessWidget {
  const _Retry({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => ThEmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load expenses',
        message: message,
        action: FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(140, 48)),
          onPressed: onRetry,
          child: const Text('Try again'),
        ),
      );
}

class _Summary extends StatelessWidget {
  const _Summary({required this.ledger, required this.info, required this.selfId});

  final Ledger ledger;
  final TripInfo info;
  final String selfId;

  @override
  Widget build(BuildContext context) {
    final mine = ledger.balanceOf(selfId)?.netInr ?? 0;
    final settled = mine.abs() < 0.01;
    final headline = ledger.expenses.isEmpty
        ? 'No expenses yet'
        : settled
            ? 'You are all settled'
            : mine > 0
                ? 'You are owed ${formatInrExact(mine)}'
                : 'You owe ${formatInrExact(-mine)}';

    return TripCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('TOTAL SPENT',
              style: TextStyle(color: ThColors.muted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
          const SizedBox(height: 4),
          Text(formatInrExact(ledger.totalInr), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
          const SizedBox(height: 6),
          Text(
            headline,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: settled || ledger.expenses.isEmpty ? ThColors.muted : (mine > 0 ? _positive : ThColors.primary),
            ),
          ),
          const SizedBox(height: 14),
          const Divider(),
          const SizedBox(height: 10),
          for (final member in info.members)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: _BalanceRow(member: member, balance: ledger.balanceOf(member.userId), isMe: member.userId == selfId),
            ),
        ],
      ),
    );
  }
}

class _BalanceRow extends StatelessWidget {
  const _BalanceRow({required this.member, required this.balance, required this.isMe});

  final TripMember member;
  final Balance? balance;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final net = balance?.netInr ?? 0;
    final even = net.abs() < 0.01;
    return Row(
      children: [
        TravellerAvatar(member: member, size: 34),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(isMe ? 'You' : member.displayName, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(
                'Paid ${formatInrExact(balance?.paidInr ?? 0)} · share ${formatInrExact(balance?.owedInr ?? 0)}',
                style: TextStyle(color: ThColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
        Text(
          even ? 'settled' : (net > 0 ? '+${formatInrExact(net)}' : formatInrExact(net)),
          style: TextStyle(fontWeight: FontWeight.w700, color: even ? ThColors.muted : (net > 0 ? _positive : ThColors.accent)),
        ),
      ],
    );
  }
}

class _TransferRow extends ConsumerWidget {
  const _TransferRow({required this.slug, required this.transfer, required this.info, required this.selfId});

  final String slug;
  final Transfer transfer;
  final TripInfo info;
  final String selfId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final from = whoIs(info, selfId, transfer.fromUserId);
    final to = whoIs(info, selfId, transfer.toUserId);
    final verb = transfer.fromUserId == selfId ? 'pay' : 'pays';
    return TripCard(
      padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: from, style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: ' $verb '),
                  TextSpan(text: to, style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: '  ${formatInrExact(transfer.amountInr)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                ],
              ),
            ),
          ),
          TextButton(
            onPressed: () => _confirm(context, ref, from, to),
            child: const Text('Mark paid'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirm(BuildContext context, WidgetRef ref, String from, String to) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Record this payment?'),
        content: Text('$from paid $to ${formatInrExact(transfer.amountInr)}. Everyone on the trip will see it.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(dialog).pop(true), child: const Text('Record')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(tripRepositoryProvider).settle(
            slug,
            from: transfer.fromUserId,
            to: transfer.toUserId,
            amountInr: transfer.amountInr,
          );
      ref.invalidate(ledgerProvider(slug));
    } catch (e) {
      if (context.mounted) showNote(context, apiErrorMessage(e, 'Could not record that'));
    }
  }
}

class _SettlementRow extends ConsumerWidget {
  const _SettlementRow({required this.slug, required this.settlement, required this.info, required this.selfId});

  final String slug;
  final Settlement settlement;
  final TripInfo info;
  final String selfId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return TripCard(
      padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
      child: Row(
        children: [
          Icon(Icons.swap_horiz_rounded, color: ThColors.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${whoIs(info, selfId, settlement.fromUserId)} paid ${whoIs(info, selfId, settlement.toUserId)} ${formatInrExact(settlement.amountInr)}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(formatDay(settlement.settledOn), style: TextStyle(color: ThColors.muted, fontSize: 12)),
              ],
            ),
          ),
          if (settlement.canRemove)
            IconButton(
              tooltip: 'Undo',
              icon: const Icon(Icons.undo_rounded),
              onPressed: () async {
                try {
                  await ref.read(tripRepositoryProvider).deleteSettlement(slug, settlement.id);
                  ref.invalidate(ledgerProvider(slug));
                } catch (e) {
                  if (context.mounted) showNote(context, apiErrorMessage(e, 'Could not undo that'));
                }
              },
            ),
        ],
      ),
    );
  }
}

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({required this.expense, required this.info, required this.selfId, required this.onTap});

  final Expense expense;
  final TripInfo info;
  final String selfId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final payer = whoIs(info, selfId, expense.paidBy);
    final myShare = expense.shares.where((s) => s.userId == selfId).firstOrNull?.amountInr;
    return Pressable(
      onTap: onTap,
      child: TripCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: ThColors.primary.withValues(alpha: 0.1), shape: BoxShape.circle),
              child: Icon(categoryIcon(expense.category), size: 20, color: ThColors.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(expense.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    '$payer paid · ${formatDay(expense.spentOn)} · ${expense.shares.length == info.members.length ? 'all ${expense.shares.length}' : '${expense.shares.length} of ${info.members.length}'}',
                    style: TextStyle(color: ThColors.muted, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(formatInrExact(expense.amountInr), style: const TextStyle(fontWeight: FontWeight.w800)),
                if (myShare != null)
                  Text('your share ${formatInrExact(myShare)}', style: TextStyle(color: ThColors.muted, fontSize: 11.5)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpenseSheet extends ConsumerWidget {
  const _ExpenseSheet({required this.slug, required this.expense, required this.info, required this.selfId});

  final String slug;
  final Expense expense;
  final TripInfo info;
  final String selfId;

  String _basis(ExpenseShare share) => switch (expense.splitMode) {
        SplitMode.equal => '',
        SplitMode.quantity => ' · ${_num(share.value)} ${share.value == 1 ? 'share' : 'shares'}',
        SplitMode.percent => ' · ${_num(share.value)}%',
        SplitMode.amount => '',
      };

  String _num(double v) => v == v.roundToDouble() ? v.round().toString() : v.toString();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(expense.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 22)),
            const SizedBox(height: 4),
            Text(
              '${formatInrExact(expense.amountInr)} · paid by ${whoIs(info, selfId, expense.paidBy)} · ${formatWhen(expense.spentOn)}',
              style: TextStyle(color: ThColors.muted, height: 1.4),
            ),
            const SizedBox(height: 4),
            Text('Split ${splitLabel(expense.splitMode).toLowerCase()}', style: TextStyle(color: ThColors.muted)),
            if (expense.notes.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(expense.notes, style: const TextStyle(height: 1.4)),
            ],
            const SizedBox(height: 16),
            for (final share in expense.shares)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    if (info.member(share.userId) != null) TravellerAvatar(member: info.member(share.userId)!, size: 30),
                    const SizedBox(width: 10),
                    Expanded(child: Text('${whoIs(info, selfId, share.userId)}${_basis(share)}')),
                    Text(formatInrExact(share.amountInr), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            if (expense.canEdit) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _delete(context, ref),
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('Delete'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.of(context).pop();
                        context.push('/plans/$slug/expenses/${expense.id}');
                      },
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Edit'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Delete this expense?'),
        content: const Text('Balances update for everyone.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(dialog).pop(true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(tripRepositoryProvider).deleteExpense(slug, expense.id);
      ref.invalidate(ledgerProvider(slug));
      if (context.mounted) Navigator.of(context).pop();
    } catch (e) {
      if (context.mounted) showNote(context, apiErrorMessage(e, 'Could not delete that'));
    }
  }
}
