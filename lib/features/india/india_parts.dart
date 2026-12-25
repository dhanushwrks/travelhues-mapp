import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/where.dart';
import '../places/place_page_models.dart';
import '../places/place_parts.dart';
import '../planner/planner_widgets.dart' show HueRail;
import 'india_models.dart';
import 'india_shapes.dart';

/// Room for the words of a [StateCard] at any text size.
double stateCardHeight(BuildContext context) =>
    188 + MediaQuery.textScalerOf(context).scale(104);

/// A state: its shape on the map, filled with a picture of its culture.
class StateCard extends StatelessWidget {
  const StateCard(this.state, {super.key, this.here = false});
  final IndiaState state;

  /// They are in it now.
  final bool here;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 212,
    child: Material(
      color: state.tint,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/state/${state.id}'),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: StateShape(
                      state.id,
                      size: 148,
                      child: PagePhoto(
                        null,
                        photo: state.photo,
                        icon: Icons.temple_hindu_rounded,
                        credit: false,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    state.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.display(18),
                  ),
                  const SizedBox(height: 3),
                  Flexible(
                    child: Text(
                      state.culture,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(13, color: Hue.ink2, height: 1.4),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    state.next.isEmpty
                        ? '${state.places} places to visit'
                        : state.next,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.body(
                      12,
                      weight: FontWeight.w700,
                      color: Hue.green,
                    ),
                  ),
                ],
              ),
            ),
            if (here)
              Positioned(
                left: 12,
                top: 12,
                child: HueBadge('You are here', bg: Hue.white, fg: Hue.ink),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Asks for their location in our own words first; the phone asks after that.
class NearMeCard extends ConsumerStatefulWidget {
  const NearMeCard({super.key});

  @override
  ConsumerState<NearMeCard> createState() => _NearMeCardState();
}

class _NearMeCardState extends ConsumerState<NearMeCard> {
  var _busy = false;

  Future<void> _ask() async {
    if (_busy) return;
    setState(() => _busy = true);
    await askWhere(context, ref);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => HueCard(
    padding: EdgeInsets.zero,
    child: InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: _ask,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Hue.mint,
                borderRadius: BorderRadius.circular(15),
              ),
              child: _busy
                  ? Padding(
                      padding: EdgeInsets.all(13),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Hue.green,
                      ),
                    )
                  : Icon(Icons.near_me_outlined, color: Hue.green),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'See what is near you',
                    style: Hue.body(15, weight: FontWeight.w700),
                  ),
                  Text(
                    'Use my location. It stays on this phone.',
                    style: Hue.body(13, color: Hue.muted, height: 1.4),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: Hue.faint),
          ],
        ),
      ),
    ),
  );
}

/// Places in reach of where they are.
class NearMeRail extends ConsumerWidget {
  const NearMeRail({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final near = ref.watch(nearMeProvider);
    if (near.isEmpty) return const SizedBox.shrink();
    final town = ref.watch(myTownProvider);
    return CardRail(
      head: PageHead(
        icon: Icons.near_me_outlined,
        title: town.isEmpty ? 'Near you' : 'Trips from $town',
        sub: 'Closest first, in a straight line',
      ),
      children: [
        for (final (:place, :km) in near.take(12))
          IndiaPlaceCard(place, over: '${kmWords(km)}, ${place.state}'),
      ],
    );
  }
}

/// A place in India on a card. [over] says where it is.
class IndiaPlaceCard extends StatelessWidget {
  const IndiaPlaceCard(this.place, {super.key, required this.over});
  final IndiaPlace place;
  final String over;

  @override
  Widget build(BuildContext context) => PhotoCard(
    ask: spotAsk(_page(place), place.spot, 'Sight'),
    photo: place.spot.photo,
    icon: Icons.landscape_rounded,
    name: place.spot.name,
    over: over,
    text: place.spot.text,
    dot: spotColor(place.spot, 'Sight'),
    wish: spotWish(_page(place), place.spot, 'Sight'),
    onTap: () => openIndiaPlace(context, place),
  );
}

GuidePage _page(IndiaPlace p) => GuidePage(
  id: p.stateId,
  name: p.state,
  country: 'India',
  kind: GuideKind.state,
);

/// What it is like there, with the state it is in.
void openIndiaPlace(BuildContext context, IndiaPlace p) =>
    openSpot(context, _page(p), p.spot, 'Sight');

/// Close to them first. Without a location: as the server sorts them, the
/// states with a festival coming up in front.
List<IndiaState> statesFirst(
  List<IndiaState> states,
  Where? where,
  String? mine,
) => where == null
    ? states
    : ([...states]..sort(
        (a, b) => a.id == mine
            ? -1
            : b.id == mine
            ? 1
            : where.kmTo(a.lat, a.lng).compareTo(where.kmTo(b.lat, b.lng)),
      ));

/// Home: the states to explore, the one they are in first, and what is near.
class ExploreIndia extends ConsumerWidget {
  const ExploreIndia({super.key, required this.states});
  final List<IndiaState> states;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final where = ref.watch(whereProvider);
    final mine = ref.watch(myStateProvider)?.id;
    final shown = statesFirst(states, where, mine);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HueSectionHeader(
          'Explore India',
          action: 'All ${states.length}',
          onAction: () => context.push('/india'),
        ),
        const SizedBox(height: 4),
        Text(
          'State by state: places, food, festivals and history',
          style: Hue.body(13, color: Hue.muted),
        ),
        const SizedBox(height: 12),
        HueRail(
          height: stateCardHeight(context),
          children: [
            for (final s in shown.take(12)) StateCard(s, here: s.id == mine),
          ],
        ),
        const SizedBox(height: 16),
        if (where == null) const NearMeCard() else const NearMeRail(),
      ],
    );
  }
}
