import 'dart:async';


import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/env.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../shared/content_repository.dart';
import '../../shared/models/listing.dart';
import '../../shared/models/story.dart';

/// Whether it makes sense to recommend bookings around this spot.
bool canRecommendAround(Spot spot) {
  if (spot.locked || spot.type == 'rental') return false;
  return spot.lat.abs() > 0.0001 || spot.lng.abs() > 0.0001;
}

/// Similar stays and nearby activities from the TravelHues affiliate account.
/// Renders nothing until there is something to book close to the spot.
class NearbyListingsSection extends ConsumerStatefulWidget {
  const NearbyListingsSection({super.key, required this.spot, this.surface = 'spot_sheet'});

  final Spot spot;
  final String surface;

  @override
  ConsumerState<NearbyListingsSection> createState() => _NearbyListingsSectionState();
}

class _NearbyListingsSectionState extends ConsumerState<NearbyListingsSection> {
  List<ListingRow> _rows = const [];

  @override
  void initState() {
    super.initState();
    if (canRecommendAround(widget.spot)) _load();
  }

  Future<void> _load() async {
    final repo = ref.read(contentRepositoryProvider);
    final spot = widget.spot;
    final data = await repo.loadNearbyListings(lat: spot.lat, lng: spot.lng, tags: spot.tags);
    if (!mounted) return;
    final rows = listingRows(spot.type, data);
    setState(() => _rows = rows);
    unawaited(
      repo.trackListingImpressions(
        listingIds: [for (final row in rows) for (final item in row.items) item.id],
        spotId: spot.id,
        surface: widget.surface,
      ),
    );
  }

  Future<void> _open(Listing item) async {
    final uri = Uri.parse('${AppEnv.apiBaseUrl}${item.bookPath}').replace(
      queryParameters: {'spot': widget.spot.id, 's': widget.surface},
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    if (_rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final row in _rows) ...[
            Text(
              row.title,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18, letterSpacing: -0.2),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 232,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: row.items.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (_, index) => _ListingCard(
                  item: row.items[index],
                  onTap: () => _open(row.items[index]),
                ),
              ),
            ),
            const SizedBox(height: 18),
          ],
          const Text(
            'Partner links. Travelhues may earn a commission if you book, at no extra cost to you.',
            style: TextStyle(color: ThColors.muted, fontSize: 12, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _ListingCard extends StatelessWidget {
  const _ListingCard({required this.item, required this.onTap});

  final Listing item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 210,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: ThColors.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: ThColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 110,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  item.imageUrl.isEmpty
                      ? Container(color: ThColors.border)
                      : CachedNetworkImage(
                          imageUrl: item.imageUrl,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) => Container(color: ThColors.border),
                        ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Partner',
                        style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, height: 1.25),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [if (item.city.isNotEmpty) item.city, '${item.distanceKm} km away'].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: ThColors.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.priceInr > 0
                              ? '${formatInr(item.priceInr)} / ${item.priceUnit}'
                              : 'See price on ${item.partnerName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: item.priceInr > 0 ? FontWeight.w700 : FontWeight.w400,
                            fontSize: item.priceInr > 0 ? 14 : 12,
                            color: item.priceInr > 0 ? ThColors.foreground : ThColors.muted,
                          ),
                        ),
                      ),
                      if (item.rating > 0) ...[
                        const Icon(Icons.star_rounded, size: 14),
                        const SizedBox(width: 2),
                        Text(item.rating.toStringAsFixed(1), style: const TextStyle(fontSize: 12)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${item.isStay ? 'Check availability' : 'Book on'} ${item.partnerName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: ThColors.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
