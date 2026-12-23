import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../reels/wishlist.dart';
import '../../shared/widgets/route_map.dart';
import 'month_guide_models.dart';
import 'month_guides_rail.dart';
import 'day_parts.dart';
import 'nearby_rail.dart';
import 'place_about.dart';
import 'plan_extras.dart' show openExternal;
import 'planner_models.dart';
import 'rain_chart.dart';
import 'stop_photo.dart';

/// Everything about one of the month's places. Each line says where it comes
/// from; what has no source is not here.
class MonthGuideScreen extends ConsumerStatefulWidget {
  const MonthGuideScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<MonthGuideScreen> createState() => _MonthGuideScreenState();
}

class _MonthGuideScreenState extends ConsumerState<MonthGuideScreen> {
  static const _tabs = ['Overview', 'Get around', 'Stay safe', 'See and eat'];
  var _tab = _tabs.first;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(monthGuideProvider(widget.id));
    final guide = async.asData?.value;
    return HuePage(
      title: guide?.card.place ?? '',
      sub: guide == null
          ? null
          : '${guide.card.country}, best in ${guide.monthName}',
      back: true,
      titleScrolls: true,
      tab: _tab,
      footer: guide == null
          ? null
          : HueButton(
              'Plan a trip here',
              icon: Icons.add_road_rounded,
              onPressed: () => context.push(
                '/trips/new?wish=${Uri.encodeQueryComponent('A trip to ${guide.card.place}, ${guide.card.country} in ${guide.monthName}')}',
              ),
            ),
      children: async.when(
        loading: () => const [HueLoading(height: 240), HueLoading()],
        error: (e, _) => [
          HueError(
            error: e,
            onRetry: () => ref.invalidate(monthGuideProvider(widget.id)),
          ),
        ],
        data: (g) => [
          _Top(guide: g),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: [
                for (final t in _tabs) ...[
                  HueChip(
                    t,
                    selected: t == _tab,
                    onTap: () => setState(() => _tab = t),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          ...switch (_tab) {
            'Get around' => _getAround(g),
            'Stay safe' => _staySafe(g),
            'See and eat' => _seeAndEat(g),
            _ => _overview(g),
          },
          _Sources(guide: g),
        ],
      ),
    );
  }

  List<Widget> _overview(MonthGuide g) => [
    _GuideMap(guide: g),
    _Part('When to visit', [
      RainChart(guide: g),
      if (g.why.isNotEmpty) _Lines(g.why),
    ]),
    _Part('Festivals and holidays', [
      if (g.festivals.isEmpty)
        Text(
          'We found no festival in ${g.monthName} that our sources give a date for.',
          style: Hue.body(14, color: Hue.muted, height: 1.5),
        )
      else
        _Lines(g.festivals),
    ]),
    if (g.know.isNotEmpty) _Part('Need to know', [_Lines(g.know)]),
  ];

  List<Widget> _getAround(MonthGuide g) => [
    if (g.ease.isNotEmpty) _Ease(guide: g),
    if (g.around.isNotEmpty) _Part('In ${g.card.place}', [_Lines(g.around)]),
    if (g.arriving.isNotEmpty) _Part('Getting there', [_Lines(g.arriving)]),
  ];

  List<Widget> _staySafe(MonthGuide g) => [
    _Part('Scam alerts', [
      if (g.scams.isEmpty)
        Text(
          'Our sources name no scams here. That does not mean there are none.',
          style: Hue.body(14, color: Hue.muted, height: 1.5),
        )
      else
        _Lines(g.scams, icon: Icons.report_gmailerrorred_rounded),
    ]),
    if (g.safety.isNotEmpty)
      _Part('Also take care', [_Lines(g.safety, icon: Icons.shield_outlined)]),
  ];

  List<Widget> _seeAndEat(MonthGuide g) {
    NearbyAsk ask(String want) =>
        NearbyAsk(want: want, destination: g.card.country, place: g.card.place);
    return [
      if (g.trending.isNotEmpty)
        _Part(g.trending.first.rising ? 'Trending now' : 'Most read about', [
          _Trending(guide: g),
          Text(
            'From how many people read about each on Wikipedia in the last four weeks, and in the four before.',
            style: Hue.body(12, color: Hue.muted, height: 1.5),
          ),
        ]),
      if (g.food.isNotEmpty) _Part('Food to try', [_Lines(g.food)]),
      NearbyRail(ask: ask('eat'), surface: 'month-guide-eat'),
      NearbyRail(ask: ask('do'), surface: 'month-guide-do'),
      NearbyRail(ask: ask('stay'), surface: 'month-guide-stay'),
    ];
  }
}

class _Top extends StatelessWidget {
  const _Top({required this.guide});
  final MonthGuide guide;

  @override
  Widget build(BuildContext context) {
    final card = guide.card;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: StopPhoto(monthGuidePhoto(card), height: 210),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _Fact(Icons.thermostat_rounded, '${card.high}° by day'),
            _Fact(
              card.rain <= 1.5
                  ? Icons.wb_sunny_outlined
                  : Icons.water_drop_outlined,
              card.sky,
            ),
            if (card.rising)
              _Fact(
                Icons.trending_up_rounded,
                '${card.growth}% more people reading about it',
              ),
          ],
        ),
        if (card.summary.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(card.summary, style: Hue.body(16, height: 1.5)),
        ],
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: Hue.mint,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: Hue.green),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            style: Hue.body(13, weight: FontWeight.w600, color: Hue.green),
          ),
        ),
      ],
    ),
  );
}

class _Part extends StatelessWidget {
  const _Part(this.title, this.children);
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      HueSectionHeader(title),
      for (final child in children) ...[const SizedBox(height: 10), child],
    ],
  );
}

IconData _modeIcon(String mode) => switch (mode) {
  'Train' => Icons.train_rounded,
  'Metro' => Icons.subway_rounded,
  'Bus' => Icons.directions_bus_rounded,
  'Shared taxi' => Icons.airport_shuttle_rounded,
  'Taxi' || 'Ride app' => Icons.local_taxi_rounded,
  'Tuk-tuk' => Icons.electric_rickshaw_rounded,
  'Motorbike' => Icons.two_wheeler_rounded,
  'Car' => Icons.directions_car_rounded,
  'Ferry' || 'Boat' => Icons.directions_boat_rounded,
  'Bicycle' => Icons.directions_bike_rounded,
  'Flight' => Icons.flight_rounded,
  _ => Icons.directions_walk_rounded,
};

/// Lines of the guide in one card, each with its source to open.
class _Lines extends StatelessWidget {
  const _Lines(this.lines, {this.icon});
  final List<GuideLine> lines;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => HueCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, line) in lines.indexed) ...[
          if (i > 0) const Divider(height: 25, color: Hue.hair),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (icon != null || line.mode.isNotEmpty) ...[
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: icon == null ? Hue.mint : Hue.blush,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon ?? _modeIcon(line.mode),
                    size: 19,
                    color: icon == null ? Hue.green : Hue.rust,
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      line.title,
                      style: Hue.body(15, weight: FontWeight.w700),
                    ),
                    if (line.when.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        line.when,
                        style: Hue.body(
                          13,
                          weight: FontWeight.w600,
                          color: Hue.green,
                          height: 1.4,
                        ),
                      ),
                    ],
                    const SizedBox(height: 3),
                    Text(
                      line.text,
                      style: Hue.body(14, color: Hue.ink2, height: 1.5),
                    ),
                    _From(line.source),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    ),
  );
}

class _From extends StatelessWidget {
  const _From(this.source);
  final GuideSource source;

  @override
  Widget build(BuildContext context) {
    if (source.label.isEmpty) return const SizedBox.shrink();
    final open = source.url.isNotEmpty;
    return InkWell(
      onTap: open ? () => openExternal(context, source.url) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          source.label,
          style: Hue.body(12, color: Hue.muted).copyWith(
            decoration: open ? TextDecoration.underline : null,
            decorationColor: Hue.faint,
          ),
        ),
      ),
    );
  }
}

/// How easy it is without your own vehicle.
class _Ease extends StatelessWidget {
  const _Ease({required this.guide});
  final MonthGuide guide;

  @override
  Widget build(BuildContext context) {
    final (color, ink, icon) = switch (guide.ease) {
      'Easy' => (Hue.mint, Hue.green, Icons.sentiment_satisfied_alt_rounded),
      'Hard' => (Hue.brandSoft, Hue.clay, Icons.sentiment_dissatisfied_rounded),
      _ => (Hue.blush, Hue.rust, Icons.sentiment_neutral_rounded),
    };
    return HueCard(
      color: color,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: ink, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Without your own vehicle: ${guide.ease.toLowerCase()}',
                  style: Hue.body(15, weight: FontWeight.w700, color: ink),
                ),
                const SizedBox(height: 4),
                Text(guide.easeText, style: Hue.body(14, height: 1.5)),
                _From(guide.easeSource),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The guide's places on Google Maps. A tap on one opens it.
class _GuideMap extends StatefulWidget {
  const _GuideMap({required this.guide});
  final MonthGuide guide;

  @override
  State<_GuideMap> createState() => _GuideMapState();
}

class _GuideMapState extends State<_GuideMap> {
  static const _names = {
    '': 'All',
    'see': 'Sights',
    'do': 'Activities',
    'eat': 'Food',
  };
  static const _few = 5;
  var _kind = '';
  var _all = false;

  @override
  Widget build(BuildContext context) {
    final all = widget.guide.points;
    final card = widget.guide.card;
    final shown = [
      for (final p in all)
        if (_kind.isEmpty || p.kind == _kind) p,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: SizedBox(
            height: 280,
            child: RouteMap(
              key: ValueKey(_kind),
              connected: false,
              points: shown.isEmpty
                  ? [
                      RouteMapPoint(
                        id: '',
                        lat: card.lat,
                        lng: card.lng,
                        label: card.place,
                        area: true,
                      ),
                    ]
                  : [
                      for (final (i, p) in shown.indexed)
                        RouteMapPoint(
                          id: '$i',
                          lat: p.lat!,
                          lng: p.lng!,
                          label: p.name,
                          number: i + 1,
                          named: true,
                        ),
                    ],
              onSelect: (id) {
                final i = int.tryParse(id);
                if (i != null) openGuidePoint(context, card, shown[i]);
              },
            ),
          ),
        ),
        if ({for (final p in all) p.kind}.length > 1) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final MapEntry(:key, :value) in _names.entries)
                if (key.isEmpty || all.any((p) => p.kind == key))
                  HueChip(
                    value,
                    selected: key == _kind,
                    onTap: () => setState(() {
                      _kind = key;
                      _all = false;
                    }),
                  ),
            ],
          ),
        ],
        // The pins by name, each to look at or to save for later.
        if (shown.isNotEmpty) ...[
          const SizedBox(height: 12),
          HueCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (final (i, p) in shown.indexed)
                  if (_all || i < _few)
                    InkWell(
                      onTap: () => openGuidePoint(context, card, p),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 2, 4, 2),
                        child: Row(
                          children: [
                            NumberDisc('${i + 1}'),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                p.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Hue.body(15, weight: FontWeight.w600),
                              ),
                            ),
                            SaveHeart(Wish.point(p, card)),
                          ],
                        ),
                      ),
                    ),
                if (!_all && shown.length > _few)
                  TextButton(
                    onPressed: () => setState(() => _all = true),
                    child: Text(
                      'See all ${shown.length}',
                      style: Hue.body(
                        14,
                        weight: FontWeight.w700,
                        color: Hue.link,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Hours, photos and reviews of one place, with what can be booked around it.
void openGuidePoint(BuildContext context, MonthGuideCard card, GuidePoint p) =>
    showHueSheet<void>(
      context,
      title: p.name,
      sub: '${card.place}, ${card.country}',
      mark: SaveHeart(Wish.point(p, card)),
      builder: (_, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PlaceAbout(
            ask: PlaceAsk(
              name: p.name,
              place: card.place,
              destination: card.country,
              kind: p.itemKind,
            ),
          ),
          NearbyRail(
            ask: NearbyAsk(
              want: p.kind == 'eat' ? 'eat' : 'do',
              destination: card.country,
              place: card.place,
              name: p.name,
              lat: p.lat,
              lng: p.lng,
            ),
            surface: 'month-guide-place',
          ),
        ],
      ),
    );

class _Trending extends StatelessWidget {
  const _Trending({required this.guide});
  final MonthGuide guide;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      children: [
        for (final p in guide.trending)
          InkWell(
            onTap: () => openGuidePoint(context, guide.card, p),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
              child: Row(
                children: [
                  KindMark(p.itemKind, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          style: Hue.body(15, weight: FontWeight.w700),
                        ),
                        Text(
                          p.readers,
                          style: Hue.body(13, color: Hue.muted, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                  if (p.rising)
                    const Icon(Icons.trending_up_rounded, color: Hue.green),
                  SaveHeart(Wish.point(p, guide.card)),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

/// Who wrote what we wrote from, and what may be done with it.
class _Sources extends StatefulWidget {
  const _Sources({required this.guide});
  final MonthGuide guide;

  @override
  State<_Sources> createState() => _SourcesState();
}

class _SourcesState extends State<_Sources> {
  var _all = false;

  static const _licence = 'https://creativecommons.org/licenses/by-sa/4.0/';

  @override
  Widget build(BuildContext context) {
    final style = Hue.body(12, color: Hue.muted, height: 1.6);
    Widget link(String text, String url) => InkWell(
      onTap: url.isEmpty ? null : () => openExternal(context, url),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Text(
          text,
          style: style.copyWith(
            decoration: url.isEmpty ? null : TextDecoration.underline,
          ),
        ),
      ),
    );
    final guide = widget.guide;
    final at = guide.writtenAt?.toLocal();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Written with AI from public pages${at == null ? '' : ' on ${at.day}/${at.month}/${at.year}'}. Each line names the page it comes from. Things change: look up times and prices before you go.',
          style: style,
        ),
        const SizedBox(height: 6),
        link(
          'This text is adapted from Wikivoyage and shared under CC BY-SA 4.0',
          _licence,
        ),
        if (!_all)
          TextButton(
            onPressed: () => setState(() => _all = true),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(44, 44),
            ),
            child: Text(
              'See all ${guide.sources.length} sources',
              style: Hue.body(13, weight: FontWeight.w600, color: Hue.link),
            ),
          )
        else
          for (final s in guide.sources) link(s.label, s.url),
        link(
          'UK advice: contains public sector information licensed under the Open Government Licence v3.0',
          'https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/',
        ),
      ],
    );
  }
}
