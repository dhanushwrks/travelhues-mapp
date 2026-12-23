import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../shared/hue/hue_kit.dart';
import 'month_guide_models.dart';

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// When it rains: a bar for each month. The month of the guide is the dark
/// one; a tap on another says what that one is like.
class RainChart extends StatefulWidget {
  const RainChart({super.key, required this.guide});
  final MonthGuide guide;

  @override
  State<RainChart> createState() => _RainChartState();
}

class _RainChartState extends State<RainChart> {
  late int _at = widget.guide.monthIndex;

  static const _height = 92.0;

  @override
  Widget build(BuildContext context) {
    final g = widget.guide;
    if (g.rain.length != 12 || g.high.length != 12 || g.low.length != 12) {
      return const SizedBox.shrink();
    }
    // A dry place should look dry: the tallest bar stands for 4 mm at least.
    final most = math.max(4.0, g.rain.reduce(math.max));
    return HueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Rain through the year', style: Hue.body(13, color: Hue.muted)),
          const SizedBox(height: 6),
          HueSwap(
            id: '$_at',
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text.rich(
                TextSpan(
                  text: '${_months[_at]}: ${skyFor(g.rain[_at]).toLowerCase()}',
                  style: Hue.body(16, weight: FontWeight.w700),
                  children: [
                    TextSpan(
                      text:
                          '\n${g.low[_at].round()}° to ${g.high[_at].round()}°, about ${g.rain[_at].toStringAsFixed(1)} mm of rain a day',
                      style: Hue.body(13, color: Hue.muted, height: 1.6),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < 12; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == _at,
                    label: '${_months[i]}, ${skyFor(g.rain[i])}',
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _at = i),
                      child: Column(
                        children: [
                          SizedBox(
                            height: _height,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: AnimatedContainer(
                                duration: HueMotion.of(context, HueMotion.soft),
                                width: 14,
                                height: math.max(3, _height * g.rain[i] / most),
                                decoration: BoxDecoration(
                                  color: i == _at ? Hue.green : Hue.faint,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(4),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Container(height: 1, color: Hue.line),
                          const SizedBox(height: 6),
                          Text(
                            _months[i][0],
                            style: Hue.body(
                              12,
                              weight: i == g.monthIndex
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: i == _at ? Hue.ink : Hue.muted,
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
      ),
    );
  }
}
