import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import 'planner_models.dart';
import 'planner_repository.dart';

final seasonsProvider = FutureProvider<List<SeasonCard>>(
  (ref) => ref.watch(plannerRepositoryProvider).seasons(),
);

/// Reasons to go now, each with dates and a starting cost. A tap opens the
/// trip with place, dates and comfort already filled in.
class SeasonDeck extends StatefulWidget {
  const SeasonDeck({super.key, required this.cards});
  final List<SeasonCard> cards;

  @override
  State<SeasonDeck> createState() => _SeasonDeckState();
}

class _SeasonDeckState extends State<SeasonDeck> {
  final _pages = PageController(viewportFraction: 0.92);
  int _at = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        // Room for larger letters.
        height: 236 + 64 * MediaQuery.textScalerOf(context).scale(1),
        child: PageView.builder(
          controller: _pages,
          clipBehavior: Clip.none,
          padEnds: false,
          itemCount: widget.cards.length,
          onPageChanged: (i) => setState(() => _at = i),
          itemBuilder: (_, i) => Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _Card(widget.cards[i]),
          ),
        ),
      ),
      if (widget.cards.length > 1) ...[
        const SizedBox(height: 12),
        HueDots(count: widget.cards.length, at: _at),
      ],
    ],
  );
}

class _Card extends StatelessWidget {
  const _Card(this.card);
  final SeasonCard card;

  @override
  Widget build(BuildContext context) => Material(
    color: Hue.panel,
    borderRadius: BorderRadius.circular(24),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => context.push(card.start),
      child: Stack(
        fit: StackFit.expand,
        children: [
          StockArt(card.cover),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.34, 0.68, 1],
                colors: [
                  Color(0x0012232A),
                  Color(0xB312232A),
                  Color(0xF212232A),
                ],
              ),
            ),
          ),
          Positioned(
            left: 14,
            top: 14,
            right: 14,
            child: Align(
              alignment: Alignment.centerLeft,
              child: HueBadge(card.when),
            ),
          ),
          Positioned(
            left: 18,
            right: 14,
            bottom: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  card.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.display(23, color: Colors.white),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          text: 'From about ',
                          children: [
                            TextSpan(
                              text: formatInr(card.from),
                              style: Hue.body(
                                17,
                                weight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            TextSpan(
                              text:
                                  '\n${card.days} days, one person, flights extra',
                              style: Hue.body(12, color: Colors.white),
                            ),
                          ],
                        ),
                        style: Hue.body(14, color: Colors.white, height: 1.4),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        color: Hue.brand,
                        shape: BoxShape.circle,
                      ),
                      child: SizedBox.square(
                        dimension: 44,
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
