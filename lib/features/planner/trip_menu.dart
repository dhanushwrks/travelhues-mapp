import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../account/account_kit.dart';
import 'experts.dart';
import 'planner_models.dart';
import 'trip_save.dart';

/// Everything about the trip as a whole, from the button at the top right.
/// The sheet closes first, then [onView] and the others run.
Future<void> showTripMenu(
  BuildContext context, {
  required PlanView plan,
  required VoidCallback onView,
  required VoidCallback onPeople,
  required VoidCallback onRoute,
  required VoidCallback onDates,
  required VoidCallback onName,
  required VoidCallback onDelete,
  required VoidCallback onAgain,
  VoidCallback? onPublish,
}) => showHueSheet<void>(
  context,
  title: plan.summary.title,
  sub: plan.summary.dateRange,
  builder: (sheet, _) {
    final s = plan.summary;
    final base = '/trips/plan/${s.id}';
    void then(VoidCallback run) {
      Navigator.of(sheet).pop();
      run();
    }

    void open(String page) => then(() => context.push('$base/$page'));
    if (plan.building) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HueGroup(
            children: [
              HueRow(
                icon: Icons.menu_book_rounded,
                title: 'See it as a traveller reads it',
                onTap: () => then(onView),
              ),
              HueRow(
                icon: Icons.route_outlined,
                title: 'Places and nights',
                onTap: () => then(onRoute),
              ),
              if (onPublish != null)
                HueRow(
                  icon: Icons.storefront_outlined,
                  title: 'Name, price and publishing',
                  onTap: () => then(onPublish),
                ),
            ],
          ),
          const SizedBox(height: 14),
          HueGroup(
            children: [
              HueRow(
                icon: Icons.delete_outline_rounded,
                title: 'Delete these days',
                warn: true,
                onTap: () => then(onDelete),
              ),
            ],
          ),
        ],
      );
    }
    final people = s.share.faces.length;
    final over = s.isOver();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Tile(
                icon: Icons.menu_book_rounded,
                label: 'View itinerary',
                onTap: () => then(onView),
              ),
              const SizedBox(width: 10),
              _Tile(
                icon: Icons.group_add_outlined,
                label: s.share.shared
                    ? '$people ${people == 1 ? 'person' : 'people'}'
                    : 'Invite people',
                onTap: () => then(onPeople),
              ),
              if (!over) ...[
                const SizedBox(width: 10),
                _Tile(
                  icon: Icons.luggage_rounded,
                  label: 'Packing list',
                  onTap: () => open('packing'),
                ),
              ] else if (plan.canEdit) ...[
                const SizedBox(width: 10),
                _Tile(
                  icon: Icons.photo_album_outlined,
                  label: 'Journal',
                  onTap: () => open('journal'),
                ),
              ],
            ],
          ),
        ),
        if (!over) ...[
          const SizedBox(height: 14),
          SaveTripCard(planId: s.id),
        ],
        const SizedBox(height: 24),
        if (over || !plan.canEdit) ...[
          HueGroup(
            children: [
              HueRow(
                icon: Icons.replay_rounded,
                title: plan.canEdit
                    ? 'Plan it again'
                    : 'Use it for your own trip',
                sub: 'The same days and stays, on new dates',
                onTap: () => then(onAgain),
              ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        if (!over || plan.canEdit) HueGroup(
          title: 'This trip',
          children: [
            if (plan.canEdit) ...[
              HueRow(
                icon: Icons.edit_outlined,
                title: 'Rename trip',
                onTap: () => then(onName),
              ),
              HueRow(
                icon: Icons.route_outlined,
                title: 'Places and nights',
                onTap: () => then(onRoute),
              ),
              HueRow(
                icon: Icons.calendar_month_outlined,
                title: s.flexible ? 'Set dates' : 'Change dates',
                onTap: () => then(onDates),
              ),
              if (over)
                HueRow(
                  icon: Icons.luggage_rounded,
                  title: 'Packing list',
                  onTap: () => open('packing'),
                ),
              if (s.hasBegun() && !over)
                HueRow(
                  icon: Icons.photo_album_outlined,
                  title: 'Journal',
                  onTap: () => open('journal'),
                ),
            ],
            if (!over) Consumer(
              builder: (_, ref, _) {
                final key = expertsKey(s);
                final some =
                    ref.watch(expertsProvider(key)).asData?.value ?? const [];
                return HueRow(
                  icon: Icons.forum_outlined,
                  title: 'Ask someone who has been',
                  sub: some.isEmpty
                      ? 'Creators who planned ${s.where}'
                      : '${some.length} ${some.length == 1 ? 'creator' : 'creators'} can help, ${expertFrom(some.first)}',
                  onTap: () => then(() => showExperts(context, key, s.where)),
                );
              },
            ),
            if (!over) HueRow(
              icon: Icons.sos_rounded,
              title: 'Help and emergency numbers',
              onTap: () => open('help'),
            ),
          ],
        ),
        if (s.share.role == 'owner') ...[
          const SizedBox(height: 14),
          HueGroup(
            children: [
              HueRow(
                icon: Icons.delete_outline_rounded,
                title: 'Delete trip',
                warn: true,
                onTap: () => then(onDelete),
              ),
            ],
          ),
        ],
      ],
    );
  },
);

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: HueCard(
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 14),
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Hue.brandSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 22, color: Hue.link),
          ),
          const SizedBox(height: 10),
          Text(
            label,
            textAlign: TextAlign.center,
            style: Hue.body(13, weight: FontWeight.w600, height: 1.25),
          ),
        ],
      ),
    ),
  );
}
