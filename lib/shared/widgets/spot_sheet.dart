import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../features/listings/nearby_listings.dart';
import '../models/story.dart';
import '../spot_copy.dart';
import 'route_map.dart';

Future<void> showSpotSheet(BuildContext context, Spot spot) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => SpotSheet(spot: spot),
  );
}

class SpotSheet extends StatelessWidget {
  const SpotSheet({super.key, required this.spot});

  final Spot spot;

  Future<void> _openMaps() async {
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=${spot.lat},${spot.lng}',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final image = spot.images.isNotEmpty ? spot.images.first : '';
    final copy = unpackSpotDescription(spot.description);
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      decoration: const BoxDecoration(
        color: ThColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: image.isEmpty
                ? Container(
                    color: ThColors.border,
                    alignment: Alignment.center,
                    child: const Icon(Icons.place_outlined, size: 40, color: ThColors.muted),
                  )
                : CachedNetworkImage(
                    imageUrl: mediaUrl(image),
                    fit: BoxFit.cover,
                    width: double.infinity,
                    errorWidget: (_, _, _) => Container(color: ThColors.border),
                  ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottom),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    spot.type.toUpperCase(),
                    style: const TextStyle(
                      color: ThColors.primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    spot.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 26,
                      height: 1.15,
                      letterSpacing: -0.4,
                    ),
                  ),
                  if (spot.address.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      spot.address,
                      style: const TextStyle(color: ThColors.muted, height: 1.4),
                    ),
                  ],
                  if (spot.avgMinutes > 0 || spot.avgCostThb > 0) ...[
                    const SizedBox(height: 12),
                    Text(
                      [
                        if (spot.avgMinutes > 0) '${spot.avgMinutes} min',
                        if (spot.avgCostThb > 0) formatInr(spot.avgCostThb),
                      ].join(' · '),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                  if (copy.summary.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      copy.summary,
                      style: const TextStyle(height: 1.5, color: ThColors.foreground),
                    ),
                  ],
                  if (copy.tips.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: ThColors.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: ThColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Tips', style: TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text(copy.tips, style: const TextStyle(height: 1.5)),
                        ],
                      ),
                    ),
                  ],
                  if (copy.booking.isNotEmpty || copy.reference.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      children: [
                        if (copy.booking.isNotEmpty)
                          ActionChip(
                            avatar: const Icon(Icons.open_in_new_rounded, size: 16),
                            label: const Text('Book'),
                            onPressed: () => _open(copy.booking),
                          ),
                        if (copy.reference.isNotEmpty)
                          ActionChip(
                            avatar: const Icon(Icons.link_rounded, size: 16),
                            label: const Text('Reference'),
                            onPressed: () => _open(copy.reference),
                          ),
                      ],
                    ),
                  ],
                  if (spot.tags.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: spot.tags
                          .map(
                            (tag) => Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: ThColors.card,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: ThColors.border),
                              ),
                              child: Text(tag, style: const TextStyle(fontSize: 12)),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                  if (spot.hasCoords) ...[
                    const SizedBox(height: 18),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: SizedBox(
                        height: 200,
                        width: double.infinity,
                        child: RouteMap(
                          points: [
                            RouteMapPoint(
                              id: spot.id,
                              lat: spot.lat,
                              lng: spot.lng,
                              label: spot.title,
                              type: spot.type,
                            ),
                          ],
                          connected: false,
                          onSelect: (_) {},
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _openMaps,
                        style: FilledButton.styleFrom(
                          backgroundColor: ThColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: const Icon(Icons.navigation_rounded, size: 18),
                        label: const Text('Open in Maps'),
                      ),
                    ),
                  ],
                  NearbyListingsSection(key: ValueKey('nearby-${spot.id}'), spot: spot),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

extension SpotCoords on Spot {
  bool get hasCoords => lat.abs() > 0.0001 || lng.abs() > 0.0001;
}
