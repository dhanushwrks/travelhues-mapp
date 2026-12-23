import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../reels/reel_screen.dart';
import '../reels/reels_repository.dart';
import '../reels/wishlist.dart';
import 'add_to_day.dart';
import 'place_about.dart';
import 'planner_models.dart';
import 'planner_repository.dart';

/// The same place as a card of the planner, to make it a stay.
NearbyPlace keptCard(KeptPlace k) => NearbyPlace(
  placeId: k.place.placeId,
  name: k.place.name,
  address: k.place.address,
  lat: k.place.lat,
  lng: k.place.lng,
  mapsUrl: k.place.mapsUrl,
  bookAt: const [],
);

/// What adding a saved place to a day sends.
Map<String, dynamic> keptItemBody(int day, KeptPlace k) => reelItemBody(day, (
  category: k.category,
  place: k.place,
), fromReel: k.reelId.isNotEmpty);

bool _same(String a, String b) =>
    a.trim().toLowerCase() == b.trim().toLowerCase();

/// What this person saved, to put on a day: this town's places first, then the
/// rest of the trip's. The list stays open, so several can go in at once.
class SavedForTrip extends ConsumerStatefulWidget {
  const SavedForTrip({
    super.key,
    required this.planId,
    required this.day,
    required this.onAdd,
  });
  final String planId;
  final int day;
  final Future<void> Function(KeptPlace kept) onAdd;

  @override
  ConsumerState<SavedForTrip> createState() => _SavedForTripState();
}

class _SavedForTripState extends ConsumerState<SavedForTrip> {
  String _group = '';
  bool _others = false;
  String _adding = '';

  /// Said here, because a toast would be behind the sheet.
  String _note = '';

  Future<void> _add(PlanView plan, PlanDay day, KeptPlace k) async {
    if (_adding.isNotEmpty) return;
    if (k.category == 'stay') {
      if (openNights(plan, place: day.place).isEmpty) {
        setState(
          () => _note = 'Your nights in ${day.place} already have a stay.',
        );
        return;
      }
      setState(() => _note = '');
      return addStay(
        context,
        ref,
        widget.planId,
        keptCard(k),
        place: day.place,
        day: day.n,
      );
    }
    setState(() {
      _adding = k.id;
      _note = '';
    });
    try {
      await widget.onAdd(k);
    } catch (e) {
      _note = '${k.place.name}: ${hueError(e)}';
    }
    if (mounted) setState(() => _adding = '');
  }

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(planProvider(widget.planId)).value;
    final kept = ref.watch(keptPlacesProvider);
    if (plan == null) return const HueLoading(height: 120);
    final day = plan.days.where((d) => d.n == widget.day).firstOrNull;
    if (day == null) return const SizedBox.shrink();
    return kept.when(
      skipLoadingOnReload: true,
      loading: () => const HueLoading(height: 120),
      error: (e, _) =>
          HueError(error: e, onRetry: () => ref.invalidate(keptPlacesProvider)),
      data: (all) => _list(plan, day, all),
    );
  }

  Widget _list(PlanView plan, PlanDay day, List<KeptPlace> all) {
    final towns = {for (final d in plan.days) d.place};
    final countries = {for (final d in plan.days) plan.countryOn(d)};
    final here = <KeptPlace>[];
    final trip = <KeptPlace>[];
    final others = <KeptPlace>[];
    for (final k in all) {
      (_same(k.city, day.place)
              ? here
              : towns.any((t) => _same(t, k.city)) ||
                    countries.any((c) => c.isNotEmpty && _same(c, k.country))
              ? trip
              : others)
          .add(k);
    }
    final shown = _others ? all : [...here, ...trip];
    // A group can go empty when the day or the list changes.
    final group = shown.any((k) => keptGroup(k) == _group) ? _group : '';
    List<KeptPlace> of(List<KeptPlace> list) => [
      for (final k in list)
        if (group.isEmpty || keptGroup(k) == group) k,
    ];
    final parts = [
      ('Saved in ${day.place}', of(here)),
      ('More for this trip', of(trip)),
      if (_others) ('Saved in other places', of(others)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              children: [
                const Icon(
                  Icons.favorite_border_rounded,
                  size: 32,
                  color: Hue.brand,
                ),
                const SizedBox(height: 8),
                Text(
                  all.isEmpty
                      ? 'Nothing saved yet'
                      : 'Nothing saved for this trip yet',
                  textAlign: TextAlign.center,
                  style: Hue.body(16, weight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tap the heart on any stay, food, activity or sight. It waits here until you want it.',
                  textAlign: TextAlign.center,
                  style: Hue.body(14, color: Hue.muted, height: 1.45),
                ),
              ],
            ),
          )
        else
          KeptChips(
            places: shown,
            value: group,
            onChanged: (g) => setState(() => _group = g),
          ),
        if (_note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_note, style: Hue.body(13, color: Hue.warn)),
          ),
        for (final (title, list) in parts)
          if (list.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(title, style: Hue.body(14, weight: FontWeight.w700)),
            const SizedBox(height: 8),
            HueCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final (i, k) in list.indexed) ...[
                    if (i > 0) const Divider(height: 1, color: Hue.hair),
                    _row(plan, day, k),
                  ],
                ],
              ),
            ),
          ],
        if (!_others && others.isNotEmpty) ...[
          const SizedBox(height: 14),
          HueButton(
            'Show ${others.length} saved in other places',
            secondary: true,
            onPressed: () => setState(() => _others = true),
          ),
        ],
      ],
    );
  }

  Widget _row(PlanView plan, PlanDay day, KeptPlace k) {
    final on = plan.days
        .where(
          (d) => d.items.any(
            (i) =>
                (i.place?.placeId ?? '').isNotEmpty &&
                    k.place.placeId.isNotEmpty
                ? i.place!.placeId == k.place.placeId
                : _same(i.title, k.place.name),
          ),
        )
        .firstOrNull;
    return KeptRow(
      key: ValueKey(k.id),
      kept: k,
      sub: on == null
          ? _same(k.city, day.place)
                ? ''
                : k.city
          : 'On day ${on.n} of this trip',
      onTap: () => showKept(
        context,
        k,
        action: on != null
            ? ''
            : k.category == 'stay'
            ? 'Add as my stay'
            : 'Add to day ${day.n}',
        onAction: () => _add(plan, day, k),
      ),
      trailing: [
        if (_adding == k.id)
          const SizedBox(
            width: 48,
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else
          IconButton(
            tooltip: on != null
                ? '${k.place.name} is on your trip'
                : k.category == 'stay'
                ? 'Add ${k.place.name} as my stay'
                : 'Add ${k.place.name} to day ${day.n}',
            onPressed: on != null ? null : () => _add(plan, day, k),
            icon: Icon(
              on != null
                  ? Icons.check_circle_rounded
                  : Icons.add_circle_outline_rounded,
              color: on != null ? Hue.green : Hue.link,
            ),
          ),
      ],
    );
  }
}

/// What a saved place is like, live from Google, and what to do with it.
Future<void> showKept(
  BuildContext context,
  KeptPlace k, {
  required String action,
  required VoidCallback onAction,
  VoidCallback? onReel,
}) => showHueSheet<void>(
  context,
  title: k.place.name,
  sub: [k.city, k.country].where((e) => e.isNotEmpty).toSet().join(', '),
  mark: SaveHeart(Wish.kept(k)),
  builder: (sheet, _) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PlaceAbout(
        ask: PlaceAsk(
          placeId: k.place.placeId,
          name: k.place.name,
          place: k.city,
          destination: k.country,
          kind: reelItemKind(k.category),
        ),
        mapsUrl: k.place.mapsUrl,
      ),
      if (onReel != null) ...[
        const SizedBox(height: 16),
        HueButton(
          'Open the reel it is from',
          secondary: true,
          onPressed: () {
            Navigator.of(sheet).pop();
            onReel();
          },
        ),
      ],
    ],
  ),
  footer: action.isEmpty
      ? null
      : (sheet) => HueButton(
          action,
          icon: Icons.add_rounded,
          onPressed: () {
            Navigator.of(sheet).pop();
            onAction();
          },
        ),
);
