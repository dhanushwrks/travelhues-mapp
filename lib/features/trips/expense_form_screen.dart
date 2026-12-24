import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/hue/hue_pickers.dart';
import '../../shared/widgets/motion.dart';
import '../onboarding/onboarding_kit.dart';
import '../studio/studio_kit.dart';
import 'expenses_screen.dart';
import 'split_preview.dart';
import 'trip_models.dart';
import 'trip_repository.dart';
import 'trip_widgets.dart';
import '../../shared/hue/hue_kit.dart' show Hue;

/// Adds or edits an expense: what it cost, who paid, and who shares it by
/// equal parts, shares, percent, or exact amounts.
class ExpenseFormScreen extends ConsumerStatefulWidget {
  const ExpenseFormScreen({super.key, required this.slug, this.expenseId, this.initialTitle, this.initialAmount});

  final String slug;
  final String? expenseId;
  final String? initialTitle;
  final String? initialAmount;

  @override
  ConsumerState<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends ConsumerState<ExpenseFormScreen> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  final _values = <String, TextEditingController>{};
  final _included = <String>{};
  var _mode = SplitMode.equal;
  var _category = 'other';
  var _day = DateTime.now();
  String? _paidBy;
  var _filled = false;
  var _pending = false;
  var _error = '';

  bool get _editing => widget.expenseId != null;

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _notes.dispose();
    for (final c in _values.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _field(String userId) => _values.putIfAbsent(userId, TextEditingController.new);

  double get _total => double.tryParse(_amount.text.trim()) ?? 0;

  double _valueOf(String userId) => double.tryParse(_field(userId).text.trim()) ?? 0;

  String _plain(double v) => v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');

  void _init(TripInfo info, String selfId, Expense? expense) {
    _filled = true;
    _paidBy = selfId;
    if (expense == null) {
      _included.addAll(info.members.map((m) => m.userId));
      if (widget.initialTitle != null && widget.initialTitle!.isNotEmpty) _title.text = widget.initialTitle!;
      if (widget.initialAmount != null && widget.initialAmount!.isNotEmpty) _amount.text = widget.initialAmount!;
      return;
    }
    _title.text = expense.title;
    _amount.text = _plain(expense.amountInr);
    _notes.text = expense.notes;
    _mode = expense.splitMode;
    _category = expense.category;
    _day = DateTime.tryParse(expense.spentOn) ?? DateTime.now();
    _paidBy = expense.paidBy;
    for (final share in expense.shares) {
      _included.add(share.userId);
      if (expense.splitMode != SplitMode.equal) _field(share.userId).text = _plain(share.value);
    }
  }

  /// Fills the per-person boxes with a sensible start for the chosen mode.
  void _seed(TripInfo info) {
    final ids = info.members.where((m) => _included.contains(m.userId)).map((m) => m.userId).toList();
    switch (_mode) {
      case SplitMode.equal:
        break;
      case SplitMode.quantity:
        for (final id in ids) {
          _field(id).text = '1';
        }
      case SplitMode.percent:
        final parts = evenParts(100, ids.length, decimals: 2);
        for (var i = 0; i < ids.length; i++) {
          _field(ids[i]).text = _plain(parts[i]);
        }
      case SplitMode.amount:
        final parts = evenParts(_total, ids.length, decimals: 2);
        for (var i = 0; i < ids.length; i++) {
          _field(ids[i]).text = _total > 0 ? _plain(parts[i]) : '';
        }
    }
  }

  Map<String, double> _weights(TripInfo info) => {
        for (final m in info.members)
          if (_included.contains(m.userId)) m.userId: _mode == SplitMode.equal ? 1 : _valueOf(m.userId),
      };

  /// A line under the split explaining what is left, or that it adds up.
  (String, bool) _check(TripInfo info) {
    final weights = _weights(info);
    switch (_mode) {
      case SplitMode.equal:
        if (weights.isEmpty) return ('Choose at least one person', false);
        final each = _total / weights.length;
        return (_total > 0 ? '${formatInrExact(each)} each' : '', true);
      case SplitMode.quantity:
        final sum = weights.values.fold<double>(0, (a, b) => a + b);
        return (sum > 0 ? '${_plain(sum)} shares in total' : 'Give at least one person a share', sum > 0);
      case SplitMode.percent:
        final sum = weights.values.fold<double>(0, (a, b) => a + b);
        final left = 100 - sum;
        if (left.abs() < 0.005) return ('Adds up to 100%', true);
        return (left > 0 ? '${_plain(left)}% left to assign' : '${_plain(-left)}% over', false);
      case SplitMode.amount:
        final sum = weights.values.fold<double>(0, (a, b) => a + b);
        final left = ((_total - sum) * 100).round() / 100;
        if (left == 0 && _total > 0) return ('Adds up to ${formatInrExact(_total)}', true);
        return (left > 0 ? '${formatInrExact(left)} left to assign' : '${formatInrExact(-left)} over', false);
    }
  }

  Future<void> _save(TripInfo info) async {
    String? problem;
    if (_title.text.trim().isEmpty) {
      problem = 'Add what it was for';
    } else if (_total <= 0) {
      problem = 'Enter the amount';
    } else if (_included.isEmpty) {
      problem = 'Choose who shares this';
    } else if (!_check(info).$2) {
      problem = _check(info).$1;
    }
    if (problem != null) {
      setState(() => _error = problem!);
      return;
    }
    setState(() {
      _pending = true;
      _error = '';
    });
    try {
      await ref.read(tripRepositoryProvider).saveExpense(
        widget.slug,
        {
          'title': _title.text.trim(),
          'amountInr': _total,
          'paidBy': _paidBy,
          'splitMode': _mode.name,
          'category': _category,
          'spentOn': isoDay(_day),
          'notes': _notes.text.trim(),
          'shares': [
            for (final m in info.members)
              if (_included.contains(m.userId))
                {'userId': m.userId, if (_mode != SplitMode.equal) 'value': _valueOf(m.userId)},
          ],
        },
        id: widget.expenseId,
      );
      ref.invalidate(ledgerProvider(widget.slug));
      if (mounted) context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _pending = false;
        _error = apiErrorMessage(e, 'Could not save that');
      });
    }
  }

  Future<void> _delete() async {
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
    if (ok != true || !mounted) return;
    try {
      await ref.read(tripRepositoryProvider).deleteExpense(widget.slug, widget.expenseId!);
      ref.invalidate(ledgerProvider(widget.slug));
      if (mounted) context.pop();
    } catch (e) {
      if (mounted) showNote(context, apiErrorMessage(e, 'Could not delete that'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final infoAsync = ref.watch(tripInfoProvider(widget.slug));
    final ledgerAsync = ref.watch(ledgerProvider(widget.slug));
    final username = ref.watch(sessionProvider).value?.username ?? '';
    final title = _editing ? 'Edit expense' : 'New expense';

    final info = infoAsync.value;
    if (info == null || (_editing && ledgerAsync.value == null)) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: infoAsync.hasError || ledgerAsync.hasError
            ? ThEmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'Could not load this trip',
                message: apiErrorMessage(infoAsync.error ?? ledgerAsync.error ?? ''),
              )
            : const ThLoading(rows: 3),
      );
    }
    final selfId = me(info, username)?.userId ?? '';
    Expense? existing;
    if (_editing) {
      existing = ledgerAsync.value!.expenses.where((e) => e.id == widget.expenseId).firstOrNull;
      if (existing == null) {
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: const ThEmptyState(
            icon: Icons.search_off_rounded,
            title: 'Expense not found',
            message: 'It may have been deleted.',
          ),
        );
      }
      if (!existing.canEdit) {
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: const ThEmptyState(
            icon: Icons.lock_outline_rounded,
            title: 'Only the person who added it can edit',
            message: 'The trip owner can edit any expense.',
          ),
        );
      }
    }
    if (!_filled) _init(info, selfId, existing);

    final weights = _weights(info);
    final preview = previewSplit(totalPaise: (_total * 100).round(), mode: _mode, weights: weights);
    final (hint, hintOk) = _check(info);

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (_editing)
            IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline_rounded), tooltip: 'Delete'),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                StepField(
                  controller: _title,
                  label: 'What was it for?',
                  hint: 'Dinner at the shack',
                  autofocus: false,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 12),
                StepField(
                  controller: _amount,
                  label: 'Amount',
                  prefixText: '₹ ',
                  autofocus: false,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _paidBy,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Paid by'),
                        borderRadius: BorderRadius.circular(16),
                        items: [
                          for (final m in info.members)
                            DropdownMenuItem(value: m.userId, child: Text(m.userId == selfId ? 'You' : m.displayName, overflow: TextOverflow.ellipsis)),
                        ],
                        onChanged: (v) => setState(() => _paidBy = v),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Pressable(
                        onTap: () async {
                          final picked = await showHueDate(
                            context,
                            title: 'When was it paid?',
                            first: DateTime(DateTime.now().year - 2),
                            last: DateTime.now().add(const Duration(days: 365)),
                            value: _day,
                          );
                          if (picked != null) setState(() => _day = picked);
                        },
                        child: InputDecorator(
                          decoration: const InputDecoration(labelText: 'Date'),
                          child: Text(formatWhen(isoDay(_day)), style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ),
                  ],
                ),
                const FormSection('Category'),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final c in expenseCategories)
                      ChoiceChip(
                        avatar: Icon(categoryIcon(c), size: 17, color: _category == c ? Colors.white : ThColors.muted),
                        label: Text(initialCap(c)),
                        selected: _category == c,
                        onSelected: (_) => setState(() => _category = c),
                      ),
                  ],
                ),
                const FormSection('Split'),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SegmentedButton<SplitMode>(
                    showSelectedIcon: false,
                    segments: [
                      for (final mode in SplitMode.values)
                        ButtonSegment(value: mode, label: Text(splitLabel(mode))),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (v) => setState(() {
                      _mode = v.first;
                      _seed(info);
                    }),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  switch (_mode) {
                    SplitMode.equal => 'Everyone ticked pays the same.',
                    SplitMode.quantity => 'Give each person a number of shares, like 2 for someone who had two portions.',
                    SplitMode.percent => 'Set each person\'s percentage. They must add up to 100.',
                    SplitMode.amount => 'Type exactly what each person owes. They must add up to the total.',
                  },
                  style: TextStyle(color: ThColors.muted, fontSize: 13, height: 1.4),
                ),
                const SizedBox(height: 10),
                for (final m in info.members)
                  _ShareRow(
                    member: m,
                    isMe: m.userId == selfId,
                    included: _included.contains(m.userId),
                    mode: _mode,
                    controller: _field(m.userId),
                    owes: preview[m.userId],
                    onToggle: (on) => setState(() {
                      if (on) {
                        _included.add(m.userId);
                        if (_mode == SplitMode.quantity && _field(m.userId).text.isEmpty) _field(m.userId).text = '1';
                      } else {
                        _included.remove(m.userId);
                      }
                    }),
                    onChanged: () => setState(() {}),
                  ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: ThMotion.fast,
                        child: Text(
                          hint,
                          key: ValueKey(hint),
                          style: TextStyle(fontWeight: FontWeight.w600, color: hintOk ? (Hue.dark ? Hue.green : const Color(0xFF2E7D4F)) : ThColors.accent),
                        ),
                      ),
                    ),
                    if (_mode == SplitMode.percent || _mode == SplitMode.amount)
                      TextButton(
                        onPressed: () => setState(() => _seed(info)),
                        child: const Text('Split evenly'),
                      ),
                  ],
                ),
                const FormSection('Notes'),
                StepField(
                  controller: _notes,
                  label: 'Notes (optional)',
                  autofocus: false,
                  maxLines: 4,
                  minLines: 2,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  textCapitalization: TextCapitalization.sentences,
                ),
              ],
            ),
          ),
          SaveBar(
            label: _editing ? 'Save changes' : 'Add expense',
            pendingLabel: 'Saving',
            pending: _pending,
            onPressed: () => _save(info),
            error: _error,
          ),
        ],
      ),
    );
  }
}

class _ShareRow extends StatelessWidget {
  const _ShareRow({
    required this.member,
    required this.isMe,
    required this.included,
    required this.mode,
    required this.controller,
    required this.owes,
    required this.onToggle,
    required this.onChanged,
  });

  final TripMember member;
  final bool isMe;
  final bool included;
  final SplitMode mode;
  final TextEditingController controller;
  final int? owes;
  final ValueChanged<bool> onToggle;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final unit = switch (mode) {
      SplitMode.quantity => 'shares',
      SplitMode.percent => '%',
      SplitMode.amount => '₹',
      SplitMode.equal => '',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Checkbox(
            value: included,
            onChanged: (v) => onToggle(v ?? false),
            activeColor: ThColors.primary,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          ),
          TravellerAvatar(member: member, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(isMe ? 'You' : member.displayName,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                if (included && owes != null && owes! > 0)
                  Text(formatInrExact(owes! / 100), style: TextStyle(color: ThColors.muted, fontSize: 12)),
              ],
            ),
          ),
          if (mode != SplitMode.equal && included)
            SizedBox(
              width: 96,
              child: TextField(
                controller: controller,
                textAlign: TextAlign.end,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                onChanged: (_) => onChanged(),
                decoration: InputDecoration(
                  isDense: true,
                  suffixText: unit == '₹' ? null : unit,
                  prefixText: unit == '₹' ? '₹ ' : null,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
