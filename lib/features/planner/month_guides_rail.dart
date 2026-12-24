import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import 'month_guide_models.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'planner_widgets.dart';
import 'stop_photo.dart';

final monthGuidesProvider = FutureProvider<MonthGuides>(
  (ref) => ref.watch(plannerRepositoryProvider).monthGuides(),
);

PlaceAsk monthGuidePhoto(MonthGuideCard card) =>
    PlaceAsk(name: card.place, place: card.place, destination: card.country);

/// Home: where to go in the coming months.
class MonthGuidesRail extends StatefulWidget {
  const MonthGuidesRail({super.key, required this.month});
  final MonthGuides month;

  @override
  State<MonthGuidesRail> createState() => _MonthGuidesRailState();
}

class _MonthGuidesRailState extends State<MonthGuidesRail> {
  var _name = '';

  @override
  Widget build(BuildContext context) {
    final months = widget.month.months;
    final month =
        months.where((m) => m.name == _name).firstOrNull ?? widget.month;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HueSectionHeader('Best places in ${month.name}'),
        const SizedBox(height: 10),
        if (months.length > 1) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in months)
                HueChip(
                  m.name,
                  selected: m.name == month.name,
                  onTap: () => setState(() => _name = m.name),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        HueRail(
          // From the start again for another month.
          key: ValueKey(month.name),
          height: 196 + MediaQuery.textScalerOf(context).scale(78),
          children: [for (final card in month.guides) _Card(card)],
        ),
        PhotoCredits([
          for (final card in month.guides) [monthGuidePhoto(card)],
        ]),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card(this.card);
  final MonthGuideCard card;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 216,
    child: Material(
      color: Hue.panel,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(
          '/place/${Uri.encodeComponent(card.placeId)}?month=${card.monthNumber}',
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            DayPhoto([monthGuidePhoto(card)], art: card.cover),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.3, 0.66, 1],
                  colors: [
                    Color(0x0012232A),
                    Color(0xB312232A),
                    Color(0xF212232A),
                  ],
                ),
              ),
            ),
            if (card.rising)
              const Positioned(left: 12, top: 12, child: HueBadge('Trending')),
            Positioned(
              left: 14,
              right: 14,
              bottom: 14,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    card.place,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.display(20, color: Colors.white),
                  ),
                  const SizedBox(height: 4),
                  Text(card.country, style: Hue.body(13, color: Colors.white)),
                  const SizedBox(height: 8),
                  Text(
                    '${card.sky}, ${card.high}° by day',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.body(
                      13,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
