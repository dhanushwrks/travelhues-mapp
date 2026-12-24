import 'package:flutter/material.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/widgets/route_map.dart';
import '../reels/wishlist.dart';
import 'place_page_models.dart';
import 'place_parts.dart';

/// One dot on the map of a page, and its card.
class MapSpot {
  const MapSpot({
    required this.spot,
    required this.group,
    required this.color,
    required this.photo,
    required this.onOpen,
    this.wish,
  });
  final PlaceSpot spot;

  /// What its colour means: "Sights", "Food".
  final String group;
  final Color color;
  final Widget photo;
  final Wish? wish;
  final VoidCallback onOpen;

  String get id => '$group ${spot.name}';
  RouteMapPoint get point => RouteMapPoint(
    id: id,
    lat: spot.lat!,
    lng: spot.lng!,
    label: spot.name,
    dot: color,
  );
}

/// What each colour is, to tap one kind on its own.
class SpotKinds extends StatelessWidget {
  const SpotKinds({
    super.key,
    required this.spots,
    required this.group,
    required this.onGroup,
  });
  final List<MapSpot> spots;

  /// Empty: all of them.
  final String group;
  final ValueChanged<String> onGroup;

  @override
  Widget build(BuildContext context) {
    final groups = {for (final s in spots) s.group: s.color};
    if (groups.length < 2) return const SizedBox.shrink();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (final MapEntry(key: name, value: color) in groups.entries)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Semantics(
                button: true,
                selected: group == name,
                child: Material(
                  color: group == name ? Hue.panel : Hue.white,
                  shape: const StadiumBorder(),
                  elevation: 2,
                  shadowColor: const Color(0x5512232A),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () => onGroup(group == name ? '' : name),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      child: Row(
                        children: [
                          KindDot(color, size: 10),
                          const SizedBox(width: 7),
                          Text(
                            name,
                            style: Hue.body(
                              13,
                              weight: FontWeight.w700,
                              color: group == name ? Colors.white : Hue.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The cards of the dots. Swiping one in goes there on the map, and a tap on a
/// dot brings its card.
class SpotDeck extends StatefulWidget {
  const SpotDeck({
    super.key,
    required this.spots,
    required this.active,
    required this.onActive,
  });
  final List<MapSpot> spots;
  final String active;
  final ValueChanged<String> onActive;

  static double height(BuildContext context) =>
      24 + MediaQuery.textScalerOf(context).scale(76).clamp(84, 140);

  @override
  State<SpotDeck> createState() => _SpotDeckState();
}

class _SpotDeckState extends State<SpotDeck> {
  late final _pages = PageController(
    viewportFraction: 0.86,
    initialPage: _index < 0 ? 0 : _index,
  );

  /// On its way to a card someone picked on the map: those it passes do not count.
  var _going = false;

  int get _index => widget.spots.indexWhere((s) => s.id == widget.active);

  @override
  void didUpdateWidget(SpotDeck old) {
    super.didUpdateWidget(old);
    final to = _index;
    if (to < 0 || !_pages.hasClients) return;
    if (old.active == widget.active &&
        old.spots.length == widget.spots.length) {
      return;
    }
    if ((_pages.page ?? 0).round() == to) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _go(to));
  }

  Future<void> _go(int to) async {
    if (!mounted || !_pages.hasClients) return;
    _going = true;
    if (HueMotion.still(context) || ((_pages.page ?? 0) - to).abs() > 3) {
      _pages.jumpToPage(to);
    } else {
      await _pages.animateToPage(
        to,
        duration: HueMotion.soft,
        curve: HueMotion.curve,
      );
    }
    _going = false;
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: SpotDeck.height(context),
    child: PageView.builder(
      controller: _pages,
      itemCount: widget.spots.length,
      onPageChanged: (i) {
        if (!_going) widget.onActive(widget.spots[i].id);
      },
      itemBuilder: (_, i) => _card(widget.spots[i]),
    ),
  );

  Widget _card(MapSpot s) => Padding(
    padding: const EdgeInsets.fromLTRB(5, 4, 5, 12),
    child: Material(
      color: Hue.white,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      elevation: 4,
      shadowColor: const Color(0x5512232A),
      child: InkWell(
        onTap: s.onOpen,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 96, child: s.photo),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      KindDot(s.color),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          s.spot.area.isEmpty ? s.group : s.spot.area,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Hue.body(
                            12,
                            weight: FontWeight.w600,
                            color: Hue.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    s.spot.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.body(15, weight: FontWeight.w700, height: 1.4),
                  ),
                  Flexible(
                    child: Text(
                      s.spot.text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(12, color: Hue.muted, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
            if (s.wish case final w?)
              SaveHeart(w)
            else
              const SizedBox(width: 14),
          ],
        ),
      ),
    ),
  );
}
