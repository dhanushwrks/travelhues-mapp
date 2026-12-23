import 'package:flutter/material.dart';

import '../../shared/hue/hue_kit.dart';
import '../../shared/models/person.dart';

String _many(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : many ?? '${one}s'}';

/// Stars and how many reviews they come from. Says so when there are none.
class RatingLine extends StatelessWidget {
  const RatingLine({super.key, required this.rating, required this.reviews});
  final double? rating;
  final int reviews;

  @override
  Widget build(BuildContext context) => reviews == 0 || rating == null
      ? Text('No reviews yet', style: Hue.body(12, color: Hue.muted))
      : Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star_rounded, size: 16, color: Hue.brand),
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                '${rating!.toStringAsFixed(1)} · ${_many(reviews, 'review')}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(12, weight: FontWeight.w700),
              ),
            ),
          ],
        );
}

/// A creator worth a look: their picture, what they do, and what there is to
/// use. Only real numbers; what we do not know is left out.
class CreatorCard extends StatelessWidget {
  const CreatorCard({
    super.key,
    required this.creator,
    required this.onTap,
    this.width = 220,
  });
  final CreatorListItem creator;
  final VoidCallback onTap;

  /// Null: as wide as there is room.
  final double? width;

  static const height = 272.0;

  @override
  Widget build(BuildContext context) {
    final c = creator;
    return SizedBox(
      width: width,
      height: height,
      child: HueCard(
        padding: EdgeInsets.zero,
        onTap: onTap,
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 104,
                  child: StockArt(
                    c.coverUrl.isEmpty
                        ? StockArt.forPlace(c.blurb)
                        : c.coverUrl,
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 32, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Hue.body(16, weight: FontWeight.w800),
                        ),
                        if (c.instagram.isNotEmpty)
                          Text(
                            '@${c.instagram}',
                            semanticsLabel: 'Instagram ${c.instagram}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Hue.body(12, color: Hue.link),
                          ),
                        const SizedBox(height: 2),
                        Expanded(
                          child: Text(
                            c.blurb,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Hue.body(12, color: Hue.muted, height: 1.35),
                          ),
                        ),
                        Text(
                          [
                            if (c.trips > 0)
                              _many(c.trips, 'trip')
                            else if (c.stories > 0)
                              _many(c.stories, 'story', 'stories'),
                            if (c.countries > 0)
                              _many(c.countries, 'country', 'countries'),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Hue.body(12, weight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        RatingLine(rating: c.rating, reviews: c.reviews),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (c.hasIntro)
              const Positioned(
                right: 10,
                top: 10,
                child: HueBadge('Intro video'),
              ),
            Positioned(
              left: 12,
              top: 76,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                  color: Hue.white,
                  shape: BoxShape.circle,
                ),
                child: HueAvatar(
                  name: c.displayName,
                  image: c.avatarUrl,
                  size: 52,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
