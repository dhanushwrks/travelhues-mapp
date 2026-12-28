import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';
import 'trip_weather.dart';

/// The overview and every day of a trip, always in reach. The chosen one comes
/// to the middle by itself.
class DayStrip extends StatefulWidget {
  const DayStrip({
    super.key,
    required this.days,
    required this.selected,
    required this.onTap,
    this.weather = const {},
  });

  /// What to write under each "Day 1": its date, or nothing.
  final List<({String date, String spoken})> days;

  /// By day number, shown under the date.
  final Map<int, DayWeather> weather;

  /// 0 is the overview.
  final int selected;
  final ValueChanged<int> onTap;

  static List<({String date, String spoken})> of(List<PlanDay> days) => [
    for (final d in days)
      (
        date: d.date.isEmpty ? '' : d.label.split(' ').skip(1).join(' '),
        spoken: [
          if (d.date.isNotEmpty) d.label,
          d.home ? 'Home' : d.place,
        ].where((e) => e.isNotEmpty).join(', '),
      ),
  ];

  @override
  State<DayStrip> createState() => _DayStripState();
}

class _DayStripState extends State<DayStrip> {
  final _scroll = ScrollController();

  /// Chip widths plus the gap: the overview, then one day.
  static const _first = 108.0;
  static const _step = 80.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _show(glide: false));
  }

  @override
  void didUpdateWidget(DayStrip old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _show();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _show({bool glide = true}) {
    if (!mounted || !_scroll.hasClients) return;
    final at = _scroll.position;
    // Under another page, as when a link opened the journal: not laid out yet.
    if (!at.hasContentDimensions) return;
    final to = widget.selected == 0
        ? 0.0
        : (20 +
                  _first +
                  (widget.selected - 0.5) * _step -
                  at.viewportDimension / 2)
              .clamp(0.0, at.maxScrollExtent);
    if (!glide || HueMotion.still(context)) {
      _scroll.jumpTo(to);
    } else {
      _scroll.animateTo(to, duration: HueMotion.soft, curve: HueMotion.curve);
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: widget.weather.isEmpty ? 54 : 72,
    child: ListView.builder(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemExtentBuilder: (i, _) => i > widget.days.length
          ? null
          : i == 0
          ? _first
          : _step,
      itemCount: widget.days.length + 1,
      itemBuilder: (_, i) {
        final on = i == widget.selected;
        final d = i == 0 ? null : widget.days[i - 1];
        final w = widget.weather[i];
        return Padding(
          padding: const EdgeInsets.only(right: 8, bottom: 6),
          child: Semantics(
            selected: on,
            button: true,
            label: d == null
                ? 'Trip overview'
                : [
                    'Day $i',
                    d.spoken,
                    if (w != null) w.line,
                  ].where((e) => e.isNotEmpty).join(', '),
            excludeSemantics: true,
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                widget.onTap(i);
              },
              child: AnimatedContainer(
                duration: HueMotion.of(context),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: on ? Hue.brand : Hue.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: on ? Hue.brand : Hue.line),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    children: [
                      Text(
                        d == null ? 'Overview' : 'Day $i',
                        style: Hue.body(
                          14,
                          weight: FontWeight.w700,
                          color: on ? Colors.white : Hue.ink,
                        ),
                      ),
                      if (d != null && d.date.isNotEmpty)
                        Text(
                          d.date,
                          style: Hue.body(
                            11,
                            color: on ? Colors.white : Hue.muted,
                          ),
                        ),
                      if (w != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              WeatherIcon(
                                w.sky,
                                size: 14,
                                color: on ? Colors.white : null,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '${w.high}°',
                                style: Hue.body(
                                  12,
                                  weight: FontWeight.w600,
                                  color: on ? Colors.white : Hue.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
