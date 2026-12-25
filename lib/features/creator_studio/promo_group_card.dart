import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../shared/hue/hue_kit.dart';
import 'promo_group_screen.dart';
import 'studio_api.dart';

/// A group as its creator sees it. A tap opens it to change. Without a [name]
/// it is one product from before there were groups.
class PromoGroupCard extends StatelessWidget {
  const PromoGroupCard({
    super.key,
    required this.name,
    required this.items,
    this.onHide,
    this.onBoost,
  });
  final String name;
  final List<Json> items;

  /// Shows or hides one product. Null: only a look at the group.
  final ValueChanged<Json>? onHide;
  final ValueChanged<Json>? onBoost;

  @override
  Widget build(BuildContext context) {
    final clicks = items.fold<int>(0, (a, p) => a + p.i('clicks'));
    final count = items.length == 1 ? '1 product' : '${items.length} products';
    return HueCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 12),
      onTap: () => context.push(
        name.isEmpty
            ? '/creator/promo?item=${items.first.s('id')}'
            : '/creator/promo?group=${Uri.encodeQueryComponent(name)}',
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? 'Not in a group' : name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(16, weight: FontWeight.w700),
                    ),
                    Text(
                      name.isEmpty
                          ? 'Tap to put it in one'
                          : clicks == 0
                          ? count
                          : '$count · $clicks ${clicks == 1 ? 'click' : 'clicks'}',
                      style: Hue.body(12, color: Hue.muted),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Icon(Icons.edit_outlined, size: 20, color: Hue.muted),
              ),
            ],
          ),
          for (final p in items) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                PromoPhoto(p.strs('photos').firstOrNull ?? '', size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.s('title'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Hue.body(14, weight: FontWeight.w600),
                      ),
                      Text(
                        [
                          p.s('partner'),
                          if (!p.b('listed')) 'Hidden',
                          if (p.b('boosted'))
                            'Boosted to ${p.s('boostedUntil').split('T').first}',
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Hue.body(12, color: Hue.muted),
                      ),
                    ],
                  ),
                ),
                if (onBoost != null && !p.b('boosted'))
                  IconButton(
                    tooltip: 'Boost ${p.s('title')}, ₹999 for 7 days',
                    onPressed: () => onBoost!(p),
                    icon: Icon(
                      Icons.rocket_launch_outlined,
                      size: 20,
                      color: Hue.muted,
                    ),
                  ),
                if (onHide != null)
                  IconButton(
                    tooltip:
                        '${p.b('listed') ? 'Hide' : 'Show'} ${p.s('title')}',
                    onPressed: () => onHide!(p),
                    icon: Icon(
                      p.b('listed')
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 20,
                      color: Hue.muted,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
