import 'package:flutter/material.dart';

import '../../shared/hue/hue_kit.dart';
import 'month_guide_models.dart';
import 'plan_extras.dart' show openExternal;

/// What the guides to a month, a place and a country are made of. Each line
/// says where it comes from.

class GuidePart extends StatelessWidget {
  const GuidePart(this.title, this.children, {super.key});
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

IconData modeIcon(String mode) => switch (mode) {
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
class GuideLines extends StatelessWidget {
  const GuideLines(this.lines, {super.key, this.icon});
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
                    icon ?? modeIcon(line.mode),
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
                    if (line.veg) ...[
                      const SizedBox(height: 6),
                      const HueBadge('Vegetarian', bg: Hue.mint, fg: Hue.green),
                    ],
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
                    GuideFrom(line.source),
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

class GuideFrom extends StatelessWidget {
  const GuideFrom(this.source, {super.key});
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
class GuideEase extends StatelessWidget {
  const GuideEase({
    super.key,
    required this.level,
    required this.text,
    required this.source,
  });
  final String level;
  final String text;
  final GuideSource source;

  @override
  Widget build(BuildContext context) {
    final (color, ink, icon) = switch (level) {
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
                  'Without your own vehicle: ${level.toLowerCase()}',
                  style: Hue.body(15, weight: FontWeight.w700, color: ink),
                ),
                const SizedBox(height: 4),
                Text(text, style: Hue.body(14, height: 1.5)),
                GuideFrom(source),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class GuideFact extends StatelessWidget {
  const GuideFact(this.icon, this.text, {super.key});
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

/// Where all of it comes from, and what may be done with it.
class GuideSources extends StatefulWidget {
  const GuideSources(this.sources, {super.key, this.at});
  final List<GuideSource> sources;
  final DateTime? at;

  @override
  State<GuideSources> createState() => _GuideSourcesState();
}

class _GuideSourcesState extends State<GuideSources> {
  var _all = false;

  bool _uses(String site) => widget.sources.any((s) => s.url.contains(site));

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
    final at = widget.at?.toLocal();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Written with AI from public pages${at == null ? '' : ' on ${at.day}/${at.month}/${at.year}'}. Each line names the page it comes from. Things change: look up times and prices before you go.',
          style: style,
        ),
        const SizedBox(height: 6),
        if (_uses('wikivoyage.org'))
          link(
            'Parts of this are adapted from Wikivoyage and shared under CC BY-SA 4.0',
            'https://creativecommons.org/licenses/by-sa/4.0/',
          ),
        if (!_all)
          TextButton(
            onPressed: () => setState(() => _all = true),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(44, 44),
            ),
            child: Text(
              'See all ${widget.sources.length} sources',
              style: Hue.body(13, weight: FontWeight.w600, color: Hue.link),
            ),
          )
        else
          for (final s in widget.sources) link(s.label, s.url),
        if (_uses('gov.uk'))
          link(
            'UK advice: contains public sector information licensed under the Open Government Licence v3.0',
            'https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/',
          ),
      ],
    );
  }
}
