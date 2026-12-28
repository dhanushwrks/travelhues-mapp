import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'stay_day.dart';

/// The parts of the add sheet, by the name of the page.
const addPages = {
  'Search': 'Find a place',
  'Food': 'Food to try',
  'Activities': 'Things to do',
  'Saved': 'From your saved',
  'Ideas': 'Niya’s ideas for the day',
  'Get around': 'Ways to get around',
  'Note': 'Your note',
  'Reel': 'Your reel',
  'Buy': 'Things you use',
};

const _tiles = [
  ('Activities', Icons.local_activity_outlined, 'Things to do'),
  ('Food', Icons.restaurant_rounded, 'Food'),
  ('Saved', Icons.favorite_border_rounded, 'Saved'),
  ('Ideas', Icons.auto_awesome_rounded, 'Niya’s ideas'),
  ('Get around', Icons.directions_transit_outlined, 'Get around'),
  ('Note', Icons.edit_note_rounded, 'Note'),
];

/// The same for a creator building a trip, only that a note is a tip there.
final _creatorTiles = [
  ..._tiles.take(5),
  ('Note', Icons.lightbulb_outline_rounded, 'A tip'),
];

/// What only a creator can add.
const _creatorExtras = [
  ('Reel', Icons.play_circle_outline_rounded, 'Your reel'),
  ('Buy', Icons.shopping_bag_outlined, 'Things you use'),
];

/// The first page of the add sheet: search, what can go on the day, and the
/// stay of that day.
class AddHome extends ConsumerWidget {
  const AddHome({
    super.key,
    required this.planId,
    required this.day,
    required this.onPage,
    required this.onStay,
    required this.onBack,
    required this.onBooking,
  });
  final String planId;
  final int day;
  final ValueChanged<String> onPage;

  /// Finds a stay for a night without one.
  final ValueChanged<PlanTodo> onStay;

  /// Puts the ride back to the stay at the end of the day.
  final Future<void> Function(DayEnd end) onBack;
  final VoidCallback onBooking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watched, so a new time or the way back shows while the sheet is open.
    final plan = ref.watch(planProvider(planId)).asData?.value;
    final d = plan?.days.where((x) => x.n == day).firstOrNull;
    if (plan == null || d == null) return const HueLoading(height: 200);
    final stay = _stay(context, ref, plan, d);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          child: Material(
            color: Hue.white,
            shape: StadiumBorder(side: BorderSide(color: Hue.line)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onPage('Search'),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, size: 22, color: Hue.link),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        d.place.isEmpty
                            ? 'Search a place'
                            : 'Search a place in ${d.place}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Hue.body(15, color: Hue.muted),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        _tilesOf([
          for (final t in plan.building ? _creatorTiles : _tiles)
            // Nobody but them knows what they did.
            if (t.$1 != 'Ideas' || !plan.summary.isOver()) t,
        ]),
        if (plan.building) ...[
          const SizedBox(height: 20),
          Text('EXTRAS, IF YOU LIKE', style: Hue.label()),
          const SizedBox(height: 8),
          _tilesOf(_creatorExtras, most: 2),
        ],
        if (stay.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(plan.building ? 'THE STAY' : 'YOUR STAY', style: Hue.label()),
          const SizedBox(height: 8),
          HueCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
            child: Column(
              children: [
                for (final (i, row) in stay.indexed) ...[
                  if (i > 0) Divider(height: 1, color: Hue.hair),
                  row,
                ],
              ],
            ),
          ),
        ],
        if (!plan.building) ...[
          const SizedBox(height: 12),
          HueCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
            onTap: onBooking,
            child: StayRow(
              icon: Icons.confirmation_number_outlined,
              title: plan.summary.isOver()
                  ? 'A flight, stay or ticket'
                  : 'I have a booking',
              sub: 'Upload the ticket or type it in',
              action: 'Add',
              onTap: onBooking,
            ),
          ),
        ],
      ],
    );
  }

  Widget _tilesOf(
    List<(String, IconData, String)> tiles, {
    int most = 3,
  }) => LayoutBuilder(
    builder: (context, box) {
      final across = MediaQuery.textScalerOf(context).scale(1) > 1.3 ? 2 : most;
      final width = (box.maxWidth - 10 * (across - 1)) / across;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final (page, icon, name) in tiles)
            SizedBox(
              width: width,
              child: _Tile(icon: icon, name: name, onTap: () => onPage(page)),
            ),
        ],
      );
    },
  );

  List<Widget> _stay(
    BuildContext context,
    WidgetRef ref,
    PlanView plan,
    PlanDay d,
  ) {
    final over = plan.summary.isOver();
    final open = plan.gaps
        .where(
          (t) => t.kind == 'Stay' && t.day <= d.n && d.n < t.day + t.nights,
        )
        .firstOrNull;
    final back = d.items.where((i) => i.back).lastOrNull;
    void time(String id, String time, {required bool out}) =>
        askStayTime(context, ref, planId, itemId: id, time: time, out: out);
    return [
      if (d.checkOut case final out?)
        checkOutRow(
          d,
          onStay: (_) {},
          onCheckOut: () => time(out.itemId, out.time, out: true),
        ),
      for (final i in d.items)
        if (i.kind == 'Stay')
          StayRow(
            icon: Icons.key_rounded,
            title: 'Check in at ${i.title}',
            sub: i.time.isEmpty ? '' : 'From ${i.time}',
            action: i.time.isEmpty ? 'Set time' : 'Change',
            onTap: () => time(i.id, i.time, out: false),
          ),
      if (open != null)
        StayRow(
          icon: Icons.hotel_rounded,
          title: over ? 'Where did you stay?' : 'Add your stay',
          sub:
              '${over ? 'Not written down for' : 'No stay yet for'} ${open.nights} ${open.nights == 1 ? 'night' : 'nights'}',
          action: over ? 'Add' : 'Find',
          onTap: () => onStay(open),
        ),
      if (d.end case final end?)
        StayRow(
          icon: Icons.keyboard_return_rounded,
          title: 'Return to ${end.title}',
          sub: wayWords(end),
          action: 'Add',
          onTap: () => onBack(end),
        )
      else if (back == null &&
          (d.last ||
              d.endsAway ||
              d.overnight.isNotEmpty ||
              d.checkOut != null) &&
          d.items.any((i) => i.isPlace) &&
          d.stayAt(d.items.length).isNotEmpty)
        // The day they leave: back for the bags, then on.
        StayRow(
          icon: Icons.keyboard_return_rounded,
          title: 'Back to ${d.stayAt(d.items.length)}',
          sub: 'Pick up your bags before you leave',
          action: 'Add',
          onTap: () =>
              onBack(DayEnd(title: d.stayAt(d.items.length), itemId: '')),
        )
      else if (back != null)
        StayRow(
          icon: Icons.keyboard_return_rounded,
          title: back.title,
          sub: back.sub,
          done: true,
        ),
    ];
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.name, required this.onTap});
  final IconData icon;
  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: HueCard(
      radius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
      onTap: onTap,
      child: Column(
        children: [
          Icon(icon, size: 24, color: Hue.link),
          const SizedBox(height: 8),
          Text(
            name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Hue.body(13, weight: FontWeight.w600, height: 1.2),
          ),
        ],
      ),
    ),
  );
}

/// The name of the open page, and the way back to all of them.
class AddPageHead extends StatelessWidget {
  const AddPageHead({super.key, required this.page, required this.onBack});
  final String page;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton(
        tooltip: 'More to add',
        padding: EdgeInsets.zero,
        alignment: Alignment.centerLeft,
        constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
        onPressed: onBack,
        icon: Icon(Icons.arrow_back_rounded, size: 22, color: Hue.ink),
      ),
      Expanded(
        child: Text(
          addPages[page] ?? page,
          style: Hue.body(17, weight: FontWeight.w700),
        ),
      ),
    ],
  );
}
