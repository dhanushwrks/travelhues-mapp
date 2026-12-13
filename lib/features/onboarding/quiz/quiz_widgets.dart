import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/format.dart';
import '../../../core/theme.dart';
import '../../../shared/widgets/motion.dart';
import '../onboarding_kit.dart';
import 'budget_presets.dart';
import 'onboarding_models.dart';

class SelectCard extends StatelessWidget {
  const SelectCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      haptic: false,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: ThMotion.medium,
        curve: Curves.easeOutCubic,
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? ThColors.primary.withValues(alpha: 0.08) : ThColors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? ThColors.primary : ThColors.border,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(color: ThColors.muted, fontSize: 13)),
                ],
              ),
            ),
            AnimatedScale(
              scale: selected ? 1 : 0,
              duration: ThMotion.medium,
              curve: ThMotion.spring,
              child: const Icon(Icons.check_circle_rounded, color: ThColors.primary),
            ),
          ],
        ),
      ),
    );
  }
}

class AnswerChips extends StatelessWidget {
  const AnswerChips({
    super.key,
    required this.labels,
    required this.selected,
    required this.onTap,
  });

  final List<String> labels;
  final bool Function(String label) selected;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (var i = 0; i < labels.length; i++)
          FadeSlideIn.index(
            i,
            offset: const Offset(0, 0.3),
            child: _Chip(
              label: labels[i],
              selected: selected(labels[i]),
              onTap: () => onTap(labels[i]),
            ),
          ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      haptic: false,
      scale: 0.93,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: ThMotion.medium,
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          color: selected ? ThColors.primary : ThColors.card,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: selected ? ThColors.primary : ThColors.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : ThColors.foreground,
          ),
        ),
      ),
    );
  }
}

class AirportChoices extends StatelessWidget {
  const AirportChoices({super.key, required this.selected, required this.onSelected});

  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final airport in homeAirports)
          SelectCard(
            title: airport.$2,
            subtitle: airport.$1,
            selected: selected == airport.$1,
            onTap: () => onSelected(selected == airport.$1 ? '' : airport.$1),
          ),
      ],
    );
  }
}

class PartyStepper extends StatelessWidget {
  const PartyStepper({super.key, required this.count, required this.onChanged});

  final int count;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(
          child: Text('How many people?', style: TextStyle(fontWeight: FontWeight.w600)),
        ),
        IconButton(
          tooltip: 'Fewer',
          onPressed: count <= 1 ? null : () => onChanged(count - 1),
          icon: const Icon(Icons.remove_circle_outline),
        ),
        Text('$count', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
        IconButton(
          tooltip: 'More',
          onPressed: count >= 30 ? null : () => onChanged(count + 1),
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}

class BudgetPicker extends StatelessWidget {
  const BudgetPicker({
    super.key,
    required this.days,
    required this.party,
    required this.daysAssumed,
    required this.source,
    required this.band,
    required this.customController,
    required this.onPreset,
    required this.onNotSure,
    required this.onCustomChanged,
  });

  final int days;
  final int party;
  final bool daysAssumed;
  final BudgetSource? source;
  final BudgetBand? band;
  final TextEditingController customController;
  final ValueChanged<BudgetPresetOption> onPreset;
  final VoidCallback onNotSure;
  final ValueChanged<int?> onCustomChanged;

  @override
  Widget build(BuildContext context) {
    final options = budgetPresets(days: days, party: party, daysAssumed: daysAssumed);
    final selected = source == BudgetSource.preset
        ? options.where((option) => option.band == band).firstOrNull
        : null;
    final custom = int.tryParse(customController.text.replaceAll(RegExp(r'[^0-9]'), ''));
    final hint = selected?.hint ??
        (source == BudgetSource.custom && custom != null && custom > 0
            ? budgetHintForCustom(
                totalInr: custom,
                days: days,
                party: party,
                daysAssumed: daysAssumed,
              )
            : '');
    final people = party == 1 ? '1 person' : '$party people';
    final length = daysAssumed ? '$days days (assumed)' : '$days days';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Scaled for $length · $people.',
          style: const TextStyle(color: ThColors.muted, fontSize: 13),
        ),
        const SizedBox(height: 14),
        for (final option in options)
          SelectCard(
            title: option.label,
            subtitle: _bandLabel(option.band),
            selected: source == BudgetSource.preset && band == option.band,
            onTap: () => onPreset(option),
          ),
        SelectCard(
          title: 'Not sure',
          subtitle: 'We will use mid-range places',
          selected: source == BudgetSource.notSure,
          onTap: onNotSure,
        ),
        SelectCard(
          title: 'Enter an amount',
          subtitle: 'One total in rupees',
          selected: source == BudgetSource.custom,
          onTap: () => onCustomChanged(custom),
        ),
        if (source == BudgetSource.custom) ...[
          const SizedBox(height: 4),
          TextField(
            controller: customController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Total budget',
              prefixText: '₹ ',
            ),
            onChanged: (value) => onCustomChanged(int.tryParse(value)),
          ),
        ],
        AnimatedSize(
          duration: ThMotion.medium,
          alignment: Alignment.topLeft,
          child: hint.isEmpty
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(hint, style: const TextStyle(color: ThColors.muted, height: 1.4)),
                ),
        ),
      ],
    );
  }
}

String _bandLabel(BudgetBand band) => switch (band) {
      BudgetBand.budget => 'Budget',
      BudgetBand.comfort => 'Comfort',
      BudgetBand.premium => 'Premium',
      BudgetBand.luxury => 'Luxury',
    };

/// Shown under a custom total in tests and on the draft summary.
String formatBudgetSummary(OnboardingAnswers answers) {
  if (answers.budgetSource == BudgetSource.notSure || answers.budgetSource == null) {
    return 'Budget not set — mid-range places';
  }
  final total = answers.budgetTotalInr;
  if (total == null) return 'Budget not set — mid-range places';
  final hint = budgetHintForCustom(
    totalInr: total,
    days: answers.days,
    party: answers.party,
    daysAssumed: answers.daysAssumed,
  );
  return '${formatInr(total)} for the trip · $hint';
}
