import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/where.dart';
import '../planner/planner_widgets.dart' show HueRail;
import 'india_models.dart';
import 'india_parts.dart';
import 'india_shapes.dart';

const _regions = [
  'North', 'West', 'Central', 'South', 'East', 'Northeast', 'Islands', //
];

/// All of India: tap a state on the map, or swipe through a region.
class IndiaScreen extends ConsumerStatefulWidget {
  const IndiaScreen({super.key});

  @override
  ConsumerState<IndiaScreen> createState() => _IndiaScreenState();
}

class _IndiaScreenState extends ConsumerState<IndiaScreen> {
  var _picked = '';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(indiaStatesProvider);
    final map = ref.watch(indiaMapProvider).asData?.value;
    final where = ref.watch(whereProvider);
    final mine = ref.watch(myStateProvider)?.id ?? '';
    return HuePage(
      title: 'Explore India',
      sub: 'Tap a state on the map, or swipe through a region',
      back: true,
      titleScrolls: true,
      onRefresh: () async => ref.invalidate(indiaStatesProvider),
      children: async.when(
        loading: () => const [HueLoading(height: 360), HueLoading()],
        error: (e, _) => [
          HueError(
            error: e,
            onRetry: () => ref.invalidate(indiaStatesProvider),
          ),
        ],
        data: (states) {
          final at = _picked.isEmpty ? mine : _picked;
          final state = states.where((s) => s.id == at).firstOrNull;
          return [
            if (map != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Map(
                    map: map,
                    states: states,
                    picked: at,
                    you: where,
                    onPick: (id) {
                      HapticFeedback.selectionClick();
                      setState(() => _picked = id);
                    },
                  ),
                  const SizedBox(height: 10),
                  HueSwap(
                    id: at,
                    child: state == null
                        ? const SizedBox(width: double.infinity)
                        : _Picked(state, here: state.id == mine),
                  ),
                ],
              ),
            if (where == null) const NearMeCard() else const NearMeRail(),
            for (final region in _regions)
              if (states.where((s) => s.region == region).toList() case final of
                  when of.isNotEmpty)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    HueSectionHeader(
                      region == 'Islands' ? region : '$region India',
                    ),
                    const SizedBox(height: 10),
                    HueRail(
                      height: stateCardHeight(context),
                      children: [
                        for (final s in of) StateCard(s, here: s.id == mine),
                      ],
                    ),
                  ],
                ),
            Text(
              'State outlines \u00a9 OpenStreetMap contributors, for trip ideas. Not an official map of India. Photos from Wikimedia Commons; the page of each state names who took them.',
              style: Hue.body(12, color: Hue.muted, height: 1.5),
            ),
          ];
        },
      ),
    );
  }
}

/// The state someone tapped, and the way to its page.
class _Picked extends StatelessWidget {
  const _Picked(this.state, {required this.here});
  final IndiaState state;
  final bool here;

  @override
  Widget build(BuildContext context) => HueCard(
    color: state.tint,
    padding: EdgeInsets.zero,
    child: InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () => context.push('/state/${state.id}'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (here)
                    Text(
                      'You are here',
                      style: Hue.body(
                        12,
                        weight: FontWeight.w700,
                        color: Hue.green,
                      ),
                    ),
                  Text(state.name, style: Hue.display(19)),
                  Text(
                    state.culture,
                    style: Hue.body(13, color: Hue.ink2, height: 1.4),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_circle_right_rounded,
              size: 34,
              color: Hue.link,
            ),
          ],
        ),
      ),
    ),
  );
}

class _Map extends StatefulWidget {
  const _Map({
    required this.map,
    required this.states,
    required this.picked,
    required this.you,
    required this.onPick,
  });
  final IndiaMap map;
  final List<IndiaState> states;
  final String picked;
  final Where? you;
  final ValueChanged<String> onPick;

  @override
  State<_Map> createState() => _MapState();
}

class _MapState extends State<_Map> {
  final _view = TransformationController();

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  void _tap(Offset at, Size size) {
    final box = widget.map.box;
    final spot = Offset(
      box.left + at.dx / size.width * box.width,
      box.top + at.dy / size.height * box.height,
    );
    final states = widget.map.states.values;
    // The smallest one under the finger: Delhi and Puducherry lie in others.
    // On the sea: the nearest, for the islands.
    final under = states.where((s) => s.holds(spot)).toList()
      ..sort(
        (a, b) => a.box.size.shortestSide.compareTo(b.box.size.shortestSide),
      );
    final reach = box.width / size.width * 24;
    final id =
        under.firstOrNull?.id ??
        states
            .where((s) => s.box.inflate(reach).contains(spot))
            .firstOrNull
            ?.id;
    if (id != null) widget.onPick(id);
  }

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.all(10),
    child: AspectRatio(
      aspectRatio: widget.map.box.width / widget.map.box.height,
      child: LayoutBuilder(
        builder: (context, limits) => InteractiveViewer(
          transformationController: _view,
          maxScale: 6,
          child: Semantics(
            label: 'Map of the states of India. They are also listed below.',
            child: GestureDetector(
              onTapUp: (d) => _tap(d.localPosition, limits.biggest),
              child: CustomPaint(
                size: limits.biggest,
                painter: _India(
                  widget.map,
                  {for (final s in widget.states) s.id: s.tint},
                  widget.picked,
                  widget.you,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _India extends CustomPainter {
  _India(this.map, this.tints, this.picked, this.you);
  final IndiaMap map;
  final Map<String, Color> tints;
  final String picked;
  final Where? you;
  final bool _dark = Hue.dark;

  @override
  void paint(Canvas canvas, Size size) {
    final box = map.box;
    final scale = size.width / box.width;
    canvas
      ..save()
      ..scale(scale)
      ..translate(-box.left, -box.top);
    final line = Paint()
      ..color = Hue.white
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.2 / scale;
    // The large ones first, so small ones inside them stay in view.
    final states = map.states.values.toList()
      ..sort(
        (a, b) => b.box.size.longestSide.compareTo(a.box.size.longestSide),
      );
    for (final s in states) {
      final tint = tints[s.id] ?? Hue.hair;
      canvas
        ..drawPath(
          s.path,
          Paint()
            ..color = s.id == picked
                ? Hue.brand
                : HSLColor.fromColor(tint)
                      .withLightness(
                        (HSLColor.fromColor(tint).lightness +
                                (Hue.dark ? 0.16 : -0.12)).clamp(0, 1),
                      )
                      .toColor(),
        )
        ..drawPath(s.path, line);
    }
    canvas.restore();
    if (you case final at?) {
      final spot = IndiaMap.spot(at.lat, at.lng);
      if (!box.contains(spot)) return;
      final here = (spot - box.topLeft) * scale;
      canvas
        ..drawCircle(here, 8, Paint()..color = Colors.white)
        ..drawCircle(here, 5.5, Paint()..color = const Color(0xFF2563EB));
    }
  }

  @override
  bool shouldRepaint(_India old) =>
      old._dark != _dark ||
      old.picked != picked ||
      old.you != you ||
      old.tints.length != tints.length;
}
