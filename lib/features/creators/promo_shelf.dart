import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../shared/hue/hue_kit.dart';
import '../creator_studio/promo_group_screen.dart' show PromoPhoto;
import '../creator_studio/studio_api.dart';
import '../planner/planner_widgets.dart' show HueRail;

/// Products by group, in the order they came. The name is empty for those
/// from before there were groups.
List<(String, List<Json>)> promoGroups(List<Json> items) {
  final groups = <String, List<Json>>{};
  for (final p in items) {
    (groups[p.s('group')] ??= []).add(p);
  }
  return [
    for (final e in groups.entries)
      if (e.key.isNotEmpty) (e.key, e.value),
    if (groups[''] case final alone?) ('', alone),
  ];
}

/// "My beach bag": the products of a creator, to swipe group by group. The
/// shop opens only from the button on a product.
class PromoShelf extends StatelessWidget {
  const PromoShelf({super.key, required this.name, required this.items});
  final String name;
  final List<Json> items;

  @override
  Widget build(BuildContext context) {
    final groups = promoGroups(items);
    final first = name.split(' ').first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HueSectionHeader('Things $first uses'),
        const SizedBox(height: 4),
        // Before the links, not after them.
        Text(
          'Affiliate links: $first may earn when you buy.',
          style: Hue.body(12, color: Hue.muted),
        ),
        for (final (group, list) in groups) ...[
          const SizedBox(height: 14),
          if (group.isNotEmpty || groups.length > 1) ...[
            Text(
              group.isEmpty ? 'More' : group,
              style: Hue.body(15, weight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
          ],
          HueRail(
            height: 150 + 8 + MediaQuery.textScalerOf(context).scale(78),
            children: [for (final p in list) _Card(p, first: first)],
          ),
        ],
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card(this.item, {required this.first});
  final Json item;
  final String first;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 150,
    child: InkWell(
      onTap: () => _show(context),
      borderRadius: BorderRadius.circular(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PromoPhoto(item.strs('photos').firstOrNull ?? '', size: 150),
          const SizedBox(height: 8),
          Text(
            item.s('title'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Hue.body(14, weight: FontWeight.w700, height: 1.3),
          ),
          const SizedBox(height: 2),
          Flexible(
            child: Text(
              '${item.s('partner')} · Affiliate link',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Hue.body(12, color: Hue.muted, height: 1.3),
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> _show(BuildContext context) {
    final photos = item.strs('photos');
    return showHueSheet<void>(
      context,
      title: item.s('title'),
      sub: item.s('group'),
      footer: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          HueButton(
            'See it at ${item.s('partner')}',
            icon: Icons.open_in_new_rounded,
            onPressed: () => launchUrl(
              Uri.parse(mediaUrl(item.s('openPath'))),
              mode: LaunchMode.externalApplication,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Affiliate link: $first may earn when you buy.',
            textAlign: TextAlign.center,
            style: Hue.body(12, color: Hue.muted),
          ),
        ],
      ),
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (photos.isNotEmpty)
            HueRail(
              height: 240,
              children: [for (final url in photos) PromoPhoto(url, size: 240)],
            ),
          if (item.s('description').isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              item.s('description'),
              style: Hue.body(15, color: Hue.ink2, height: 1.45),
            ),
          ],
        ],
      ),
    );
  }
}
