import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import 'plan_extras.dart' show SourcedSteps;
import 'planner_models.dart';
import 'planner_widgets.dart';

/// The comfort picked on Home. Kept while the app is open, so scrolling away
/// or coming back does not change the prices.
final tripLevelProvider = NotifierProvider<TripLevel, String>(TripLevel.new);

class TripLevel extends Notifier<String> {
  @override
  String build() => 'Comfort';
  void pick(String level) => state = level;
}

String _start(String place, {String level = ''}) => Uri(
  path: '/trips/new',
  queryParameters: {'to': place, if (level.isNotEmpty) 'budget': level},
).toString();

/// What a trip costs in each country, at the comfort you pick. A tap starts
/// that trip.
class TripCosts extends ConsumerWidget {
  const TripCosts({super.key, required this.places});
  final List<DestinationPreset> places;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final level = ref.watch(tripLevelProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const HueSectionHeader('What will it cost?'),
        const SizedBox(height: 10),
        HueSegment(
          options: const ['Budget', 'Comfort', 'Luxury'],
          value: level,
          onChanged: ref.read(tripLevelProvider.notifier).pick,
        ),
        const SizedBox(height: 12),
        HueRail(
          height: 236,
          children: [
            for (final p in places)
              if (p.budget?.at(level) case final cost?)
                _CostCard(
                  place: p,
                  days: p.budget!.days,
                  cost: cost,
                  onTap: () => context.push(_start(p.name, level: level)),
                ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Our rough guide for one person sharing a room: stay, food, getting around and tickets. Flights and visas are extra.',
          style: Hue.body(12, color: Hue.muted, height: 1.4),
        ),
      ],
    );
  }
}

class _CostCard extends StatelessWidget {
  const _CostCard({
    required this.place,
    required this.days,
    required this.cost,
    required this.onTap,
  });
  final DestinationPreset place;
  final int days;
  final TripCost cost;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 196,
    child: HueCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: StockArt(place.cover)),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${place.name}, $days days',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.body(13, weight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'About ${formatInr(cost.total)}',
                    style: Hue.display(20),
                  ),
                ),
                Text(
                  '${formatInr(cost.perDay)} a day',
                  style: Hue.body(12, color: Hue.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Countries an Indian passport opens without a visa to arrange.
class VisaFreeRail extends StatelessWidget {
  const VisaFreeRail({super.key, required this.places});
  final List<DestinationPreset> places;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const HueSectionHeader('Visa-free for Indians'),
      const SizedBox(height: 2),
      Text(
        'Little or no paperwork. Tap a country for what to carry.',
        style: Hue.body(13, color: Hue.muted),
      ),
      const SizedBox(height: 10),
      HueRail(
        height: 216,
        children: [
          for (final p in places)
            if (p.visaFree case final v?)
              SizedBox(
                width: 176,
                child: HueCard(
                  padding: EdgeInsets.zero,
                  onTap: () => showVisaFree(context, p),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            StockArt(p.cover),
                            Positioned(
                              left: 10,
                              top: 10,
                              child: HueBadge(
                                v.label,
                                bg: Hue.mint,
                                fg: Hue.green,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Hue.display(18),
                            ),
                            Text(
                              v.stay,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Hue.body(
                                12,
                                color: Hue.muted,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    ],
  );
}

/// What to carry and where it is written, before starting a trip there.
Future<void> showVisaFree(BuildContext context, DestinationPreset place) {
  final v = place.visaFree!;
  return showHueSheet<void>(
    context,
    title: '${place.name}: ${v.label.toLowerCase()}',
    sub: v.stay,
    builder: (_, _) => SourcedSteps(
      steps: v.steps,
      links: v.sources,
      checkedOn: v.checkedOn,
      note: 'For Indian passports.',
    ),
    footer: (sheet) => HueButton(
      'Plan a trip to ${place.name}',
      onPressed: () {
        Navigator.of(sheet).pop();
        context.push(_start(place.name));
      },
    ),
  );
}
