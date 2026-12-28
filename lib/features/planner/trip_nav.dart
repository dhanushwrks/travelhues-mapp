import 'package:flutter/material.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/widgets/nav_icons.dart';
import '../../shared/widgets/pill_nav.dart';
import 'planner_models.dart';

/// The bar inside a trip. It takes the place of the app's own bar, which would
/// lead out of the trip: its days, its bookings, what to prepare, and Niya,
/// with the red button to add something. Numbers say what is still open.
class TripNav extends StatelessWidget {
  const TripNav({
    super.key,
    required this.plan,
    required this.tab,
    required this.onTab,
    required this.onAsk,
    required this.onAdd,
    this.onPublish,
  });

  /// For a trip a creator is building: the last step, in place of the
  /// bookings and the checklist.
  final VoidCallback? onPublish;
  final PlanView plan;

  /// `Plan`, `Bookings` or `Before you go`.
  final String tab;
  final ValueChanged<String> onTab;
  final VoidCallback onAsk;
  final VoidCallback onAdd;


  @override
  Widget build(BuildContext context) {
    if (plan.building) {
      return PillNav(
        items: const [
          PillNavItem(label: 'Days', icon: NavGlyph.plan),
          PillNavItem(label: 'Publish', icon: NavGlyph.shop),
          PillNavItem(label: 'Ask Niya', icon: NavGlyph.sparkle),
        ],
        index: 0,
        onSelected: (i) => switch (i) {
          0 => onTab('Plan'),
          1 => onPublish?.call(),
          _ => onAsk(),
        },
        action: const PillNavItem(label: 'Add', icon: NavGlyph.plus),
        onAction: onAdd,
      );
    }
    final b = plan.summary.bookings;
    // Home again: nothing left to prepare, and only the bookings they kept.
    final over = plan.summary.isOver();
    final tabs = [
      'Plan',
      if (!over || b.total > 0) 'Bookings',
      if (!over) 'Before you go',
    ];
    final bar = PillNav(
      items: [
        const PillNavItem(label: 'Plan', icon: NavGlyph.plan),
        if (tabs.contains('Bookings'))
          PillNavItem(
            label: 'Bookings',
            icon: NavGlyph.ticket,
            count: over ? 0 : (b.total - b.done).clamp(0, 99),
          ),
        if (!over) PillNavItem(
          label: 'Checklist',
          icon: NavGlyph.checklist,
          count: plan.checks.where((c) => !c.optional && !c.done).length,
        ),
        if (plan.canEdit)
          const PillNavItem(label: 'Ask Niya', icon: NavGlyph.sparkle),
      ],
      index: tabs.contains(tab) ? tabs.indexOf(tab) : 0,
      onSelected: (i) => i < tabs.length ? onTab(tabs[i]) : onAsk(),
      action: plan.canEdit
          ? const PillNavItem(label: 'Add', icon: NavGlyph.plus)
          : null,
      onAction: onAdd,
    );
    if (plan.canEdit) return bar;
    final owner = plan.summary.share.people
        .where((p) => p.role == 'owner')
        .firstOrNull;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
          child: Text(
            'You can look at this trip.${owner == null ? '' : ' Ask ${owner.name.split(' ').first} to let you edit it.'}',
            textAlign: TextAlign.center,
            style: Hue.body(13, color: Hue.ink2),
          ),
        ),
        bar,
      ],
    );
  }
}
