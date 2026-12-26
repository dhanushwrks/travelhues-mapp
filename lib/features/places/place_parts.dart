import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../planner/book_with.dart';
import '../planner/guide_parts.dart';
import '../planner/month_guide_models.dart';
import '../planner/nearby_rail.dart';
import '../planner/place_about.dart';
import '../planner/planner_models.dart';
import '../planner/planner_widgets.dart' show HueRail;
import '../planner/stop_photo.dart';
import '../reels/wishlist.dart';
import 'place_for_trip.dart';
import 'place_page_models.dart';

/// Title of a part of a page: what it is, one line on it, and the way to all.
class PageHead extends StatelessWidget {
  const PageHead({
    super.key,
    required this.icon,
    required this.title,
    this.sub = '',
    this.all = '',
    this.onAll,
    this.warm = false,
  });
  final IconData icon;
  final String title;
  final String sub;

  /// "All 12". Empty: nothing more to see.
  final String all;
  final VoidCallback? onAll;
  final bool warm;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: warm ? Hue.blush : Hue.mint,
          borderRadius: BorderRadius.circular(15),
        ),
        child: Icon(icon, size: 22, color: warm ? Hue.rust : Hue.green),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Hue.display(18)),
            if (sub.isNotEmpty)
              Text(sub, style: Hue.body(13, color: Hue.muted, height: 1.4)),
          ],
        ),
      ),
      if (onAll != null) ...[
        const SizedBox(width: 8),
        Material(
          color: Hue.white,
          shape: StadiumBorder(side: BorderSide(color: Hue.line)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onAll,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(all, style: Hue.body(13, weight: FontWeight.w700)),
                  const Icon(Icons.chevron_right_rounded, size: 18),
                ],
              ),
            ),
          ),
        ),
      ],
    ],
  );
}

/// A photo with who took it: [photo] when there is one, or what Google has
/// for [ask], or else our own drawing.
class PagePhoto extends ConsumerWidget {
  const PagePhoto(
    this.ask, {
    super.key,
    this.art = '',
    this.photo,
    this.icon,
    this.credit = true,
  });
  final PlaceAsk? ask;
  final String art;
  final PlacePhoto? photo;

  /// Stands in when there is no photo and no drawing that fits.
  final IconData? icon;

  /// Off where it is too small to read; say it somewhere else then.
  final bool credit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asks = [if (photo == null) ?ask];
    final shown = photo ?? DayPhoto.of(ref, asks);
    final under = icon == null
        ? StockArt(art)
        : ColoredBox(
            color: Hue.mint,
            child: Center(child: Icon(icon, size: 40, color: Hue.green)),
          );
    return Stack(
      fit: StackFit.expand,
      children: [
        HueSwap(
          id: shown?.name ?? '',
          child: SizedBox.expand(
            child: shown == null
                ? under
                : StockArt(shown.url(400), fallback: under),
          ),
        ),
        if (credit && shown != null)
          Align(alignment: Alignment.bottomLeft, child: PhotoCredit(shown)),
      ],
    );
  }
}

/// How tall [PhotoCard]s are at the text size of this phone.
double photoCardHeight(BuildContext context, {bool big = false}) => big
    ? 190 + 10 + MediaQuery.textScalerOf(context).scale(120)
    : 168 + 10 + MediaQuery.textScalerOf(context).scale(82);

/// A big photo with a name and one line under it.
class PhotoCard extends StatelessWidget {
  const PhotoCard({
    super.key,
    required this.name,
    required this.onTap,
    this.ask,
    this.art = '',
    this.photo,
    this.icon,
    this.over = '',
    this.text = '',
    this.pill = '',
    this.dot = Hue.brand,
    this.big = false,
    this.wish,
  });
  final PlaceAsk? ask;
  final String art;
  final PlacePhoto? photo;
  final IconData? icon;

  /// Small, above the name: the part of town, or the best months.
  final String over;
  final String name;
  final String text;

  /// On the photo, such as "Book ahead".
  final String pill;

  /// Beside [over]: the colour of its kind on the map.
  final Color dot;

  /// Wider, with another line of text.
  final bool big;
  final Wish? wish;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final width = big ? 262.0 : 200.0;
    return SizedBox(
      width: width,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(
                height: big ? 190 : 168,
                width: width,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PagePhoto(ask, art: art, photo: photo, icon: icon),
                    if (pill.isNotEmpty)
                      Positioned(left: 10, top: 12, child: HueBadge(pill)),
                    if (wish case final w?)
                      Positioned(
                        right: 2,
                        top: 2,
                        child: SaveHeart(w, onPhoto: true),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (over.isNotEmpty)
              Row(
                children: [
                  KindDot(dot),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      over,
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
              name,
              maxLines: over.isEmpty || big ? 2 : 1,
              overflow: TextOverflow.ellipsis,
              style: Hue.body(15, weight: FontWeight.w700, height: 1.35),
            ),
            Flexible(
              child: Text(
                text,
                maxLines: big ? 3 : 2,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(13, color: Hue.muted, height: 1.4),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class KindDot extends StatelessWidget {
  const KindDot(this.color, {super.key, this.size = 8});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// Cards to swipe, under a heading or on their own.
class CardRail extends StatelessWidget {
  const CardRail({
    super.key,
    this.head,
    this.big = false,
    required this.children,
  });
  final Widget? head;
  final bool big;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (head case final h?) ...[h, const SizedBox(height: 14)],
      HueRail(
        height: photoCardHeight(context, big: big),
        children: children,
      ),
    ],
  );
}

/// How good each month is: high and dark is best. Words say it too.
class MonthBar extends StatelessWidget {
  const MonthBar({super.key, required this.levels, this.best = ''});
  final List<String> levels;
  final String best;

  static const _words = {
    'best': 'best',
    'good': 'good',
    'fair': 'fair',
    'poor': 'the least good',
  };

  @override
  Widget build(BuildContext context) {
    if (levels.length != 12) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (best.isNotEmpty) ...[
          Text(best, style: Hue.display(17)),
          const SizedBox(height: 12),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, level) in levels.indexed)
              Expanded(
                child: Semantics(
                  container: true,
                  label: '${monthsOfYear[i]}: ${_words[level] ?? level}',
                  excludeSemantics: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Column(
                      children: [
                        Container(
                          height: switch (level) {
                            'best' => 40,
                            'good' => 26,
                            'fair' => 16,
                            _ => 10,
                          },
                          decoration: BoxDecoration(
                            color: switch (level) {
                              'best' => Hue.green,
                              'good' => const Color(0xFF9CCBBC),
                              'fair' => Hue.line,
                              _ => Hue.hair,
                            },
                            borderRadius: BorderRadius.circular(7),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          monthsOfYear[i][0],
                          style: Hue.body(
                            12,
                            weight: level == 'best'
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: level == 'best' ? Hue.ink : Hue.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Colours of what is on the map. Told apart also by people who see colours
/// differently; a name always stands beside them.
const sightColor = Color(0xFF2563EB);
const activityColor = Color(0xFFE12E2F);
const foodColor = Color(0xFF0B8A5F);

Color spotColor(PlaceSpot s, String kind) => switch ((s.type, kind)) {
  ('Town', _) || (_, 'Activity') => activityColor,
  ('Nature', _) || (_, 'Food') => foodColor,
  _ => sightColor,
};

/// Sights, activities or places to eat as cards.
List<PhotoCard> spotCards(
  BuildContext context,
  GuidePage page,
  Iterable<PlaceSpot> spots,
  String kind, {
  bool big = false,
}) => [
  for (final s in spots)
    PhotoCard(
      ask: spotAsk(page, s, kind),
      art: page.cover,
      photo: s.photo,
      icon: kind == 'Food' ? Icons.restaurant_rounded : null,
      name: s.name,
      over: big
          ? factsOf(s, ahead: false)
          : (s.area.isEmpty ? s.takes : s.area),
      text: s.text,
      pill: s.ahead ? 'Book ahead' : '',
      dot: spotColor(s, kind),
      big: big,
      wish: spotWish(page, s, kind),
      onTap: () => openSpot(context, page, s, kind),
    ),
];

/// What to eat, as cards.
List<PhotoCard> dishCards(
  BuildContext context,
  GuidePage page,
  List<GuideLine> dishes, {
  bool big = false,
}) => [
  for (final d in dishes)
    PhotoCard(
      photo: d.photo,
      icon: Icons.restaurant_rounded,
      name: d.title,
      text: d.text,
      pill: d.veg ? 'Vegetarian' : '',
      big: big,
      onTap: () => openLine(context, page, d, food: true),
    ),
];

/// Festivals, arts and moments of the past, as cards.
List<PhotoCard> lineCards(
  BuildContext context,
  GuidePage page,
  List<GuideLine> lines, {
  required IconData icon,
  bool big = false,
}) => [
  for (final l in lines)
    PhotoCard(
      photo: l.photo,
      icon: icon,
      name: l.title,
      over: l.when,
      text: l.text,
      big: big,
      onTap: () => openLine(context, page, l),
    ),
];

/// All of a card: its photo, the text and where it comes from.
void openLine(
  BuildContext context,
  GuidePage page,
  GuideLine line, {
  bool food = false,
}) => showHueSheet<void>(
  context,
  title: line.title,
  sub: line.when.isEmpty ? page.fullName : line.when,
  builder: (_, _) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (line.photo != null) ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: SizedBox(
            height: 220,
            child: PagePhoto(null, photo: line.photo),
          ),
        ),
        const SizedBox(height: 14),
      ],
      if (line.veg)
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: HueBadge('Vegetarian', bg: Hue.mint, fg: Hue.green),
          ),
        ),
      Text(line.text, style: Hue.body(15, height: 1.5)),
      GuideFrom(line.source),
      if (food)
        NearbyRail(
          ask: NearbyAsk(
            want: 'eat',
            destination: page.country,
            place: page.name,
          ),
          surface: 'place-page-eat',
        ),
    ],
  ),
);

/// What more people read about than four weeks before, or else what most do.
class TrendingRail extends StatelessWidget {
  const TrendingRail(this.page, {super.key});
  final GuidePage page;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CardRail(
        head: PageHead(
          icon: Icons.trending_up_rounded,
          warm: true,
          title: page.trending.first.rising
              ? 'Trending now'
              : 'Most read about',
          sub: 'By readers on Wikipedia in the last four weeks',
        ),
        children: [
          for (final p in page.trending)
            PhotoCard(
              ask: PlaceAsk(
                name: p.name,
                place: page.name,
                destination: page.country,
                kind: p.itemKind,
              ),
              art: page.cover,
              name: p.name,
              text: p.readers,
              pill: p.rising ? 'Rising' : '',
              wish: Wish.point(p, page.card),
              onTap: () => openSpot(
                context,
                page,
                PlaceSpot(name: p.name, lat: p.lat, lng: p.lng),
                p.itemKind,
              ),
            ),
        ],
      ),
    ],
  );
}

/// "Old Quarter, 3 hours, book ahead".
String factsOf(PlaceSpot s, {bool ahead = true}) {
  final words = [
    if (s.area.isNotEmpty) s.area,
    if (s.takes.isNotEmpty) s.takes,
    if (ahead && s.ahead) 'book ahead',
  ].join(', ');
  return words.isEmpty ? '' : words[0].toUpperCase() + words.substring(1);
}

PlaceAsk spotAsk(GuidePage page, PlaceSpot s, String kind) => PlaceAsk(
  name: s.name,
  place: page.name,
  destination: page.country,
  kind: kind,
);

Wish spotWish(GuidePage page, PlaceSpot s, String kind) => Wish(
  name: s.name,
  category: Wish.categoryOf(kind),
  town: page.name,
  country: page.country,
  lat: s.lat,
  lng: s.lng,
);

/// Photos, hours and reviews of one spot, where to book it, and what is near.
void openSpot(BuildContext context, GuidePage page, PlaceSpot s, String kind) =>
    showHueSheet<void>(
      context,
      title: s.name,
      sub: factsOf(s).isEmpty ? page.fullName : factsOf(s),
      mark: SaveHeart(spotWish(page, s, kind)),
      builder: (sheet, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s.photo != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(
                height: 220,
                child: PagePhoto(null, photo: s.photo),
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (s.text.isNotEmpty) ...[
            Text(s.text, style: Hue.body(15, height: 1.5)),
            GuideFrom(s.source),
          ],
          if (s.links.isNotEmpty) ...[
            const SizedBox(height: 12),
            BookWith(
              links: s.links,
              title: 'Tours and tickets on',
              surface: 'place-page',
            ),
            const SizedBox(height: 12),
          ],
          if (s.page.isNotEmpty) ...[
            const SizedBox(height: 6),
            HueButton(
              'Everything about ${s.name}',
              secondary: true,
              onPressed: () {
                final router = GoRouter.of(context);
                final path = ForTrip.keep(context, '/place/${s.page}');
                Navigator.of(sheet).pop();
                router.push(path);
              },
            ),
          ],
          if (kind != 'Activity') PlaceAbout(ask: spotAsk(page, s, kind)),
          NearbyRail(
            ask: NearbyAsk(
              want: kind == 'Food' ? 'eat' : 'do',
              destination: page.country,
              place: page.name,
              name: s.name,
              lat: s.lat,
              lng: s.lng,
            ),
            surface: 'place-page-near',
          ),
        ],
      ),
      footer: switch (ForTrip.of(context)) {
        null => null,
        final trip => (_) =>
            AddSpot(trip: trip, page: page, spot: s, kind: kind),
      },
    );

/// Lines under a heading, or nothing when there are none.
List<Widget> linesPart(String title, List<GuideLine> lines, {IconData? icon}) =>
    [
      if (lines.isNotEmpty) GuidePart(title, [GuideLines(lines, icon: icon)]),
    ];
