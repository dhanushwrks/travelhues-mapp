import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import '../creator_studio/service_forms.dart';
import '../creator_studio/studio_api.dart';
import '../orders/book_sheets.dart';
import '../orders/order_labels.dart';
import '../orders/orders_repository.dart';

/// Services, trips, group trips and promo items on a creator's page, in the
/// order the creator chose. Empty sections are left out.
class CreatorShelves extends ConsumerWidget {
  const CreatorShelves({
    super.key,
    required this.username,
    required this.name,
    required this.isOwn,
  });

  final String username;
  final String name;
  final bool isOwn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The rest of the profile still works without the shop, so while it loads
    // or if it fails, nothing is drawn here.
    final page = ref.watch(creatorPageProvider(username)).asData?.value;
    if (page == null) return const SizedBox.shrink();
    final trips = page.l('trips');
    final featured = page.m('featured');
    final order = page.strs('sections');
    // With one trip, "featured" and "all trips" would show it twice.
    final showFeatured = order.contains('feat') && trips.length > 1;
    final sections = <Widget>[
      for (final key in order)
        ...switch (key) {
          'help' => _services(context, ref, page),
          'feat' when showFeatured && featured.isNotEmpty => [
            const HueSectionHeader('Start here'),
            _tripCard(context, featured, big: true),
          ],
          'trips' when trips.isNotEmpty => _trips(
            context,
            trips
                .where((t) => !showFeatured || t.s('id') != featured.s('id'))
                .toList(),
          ),
          'group' => _groups(page.l('groups')),
          'gear' => _gear(context, page.l('gear')),
          'reels' => _reels(context, page.m('reelLinks'), trips),
          _ => const <Widget>[],
        },
    ];
    if (sections.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in sections) ...[s, const SizedBox(height: 12)],
        const SizedBox(height: 12),
      ],
    );
  }

  List<Widget> _services(BuildContext context, WidgetRef ref, Json page) {
    final list = page.l('services');
    if (list.isEmpty) return const [];
    final first = name.split(' ').first;
    final stats = page.m('stats');
    final next = page.s('nextCall');
    return [
      HueSectionHeader(
        'Ask $first',
        note: stats.i('replyHours') > 0
            ? 'Usually replies in ${stats.i('replyHours')} h'
            : null,
      ),
      HueCard(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Column(
          children: [
            for (final s in list)
              ListTile(
                leading: Icon(
                  serviceInfo[s.s('kind')]?.icon ?? Icons.forum_outlined,
                  color: Hue.green,
                ),
                title: Text(
                  serviceName(s.s('kind')),
                  style: Hue.body(15, weight: FontWeight.w700),
                ),
                subtitle: Text(
                  s.s('kind') == 'call'
                      ? '${s.i('durationMin')} min${next.isEmpty ? ' · no free times now' : ' · next ${momentLabel(next)}'}'
                      : 'Answer ${withinLabel(s.i('slaHours'))}',
                  style: Hue.body(12, color: Hue.muted),
                ),
                trailing: Text(
                  formatInr(s.d('priceInr')),
                  style: Hue.body(15, weight: FontWeight.w700),
                ),
                onTap: isOwn
                    ? () => context.push('/creator/services')
                    : () => showBookSheet(
                        context,
                        ref,
                        username: username,
                        name: name,
                        service: s,
                        paymentsOpen: page.b('paymentsOpen'),
                      ),
              ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _trips(BuildContext context, List<Json> trips) => trips.isEmpty
      ? const []
      : [
          const HueSectionHeader('Trips'),
          for (final t in trips) _tripCard(context, t),
        ];

  Widget _tripCard(BuildContext context, Json t, {bool big = false}) {
    final price = t.d('price');
    final side = big ? 96.0 : 68.0;
    return HueCard(
      padding: const EdgeInsets.all(12),
      onTap: () => context.push('/t/${t.s('id')}'),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              width: side,
              height: side,
              child: StockArt(t.s('cover')),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.s('title'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.body(big ? 17 : 15, weight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${t.i('days')} days · ${t.strs('places').take(3).join(', ')}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.body(12, color: Hue.muted),
                ),
                const SizedBox(height: 4),
                Text(
                  price == 0 ? 'Free' : formatInr(price),
                  style: Hue.body(
                    13,
                    weight: FontWeight.w700,
                    color: Hue.green,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _groups(List<Json> groups) => groups.isEmpty
      ? const []
      : [
          HueSectionHeader('Group trips', note: 'Travel with $name'),
          for (final g in groups)
            HueCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    g.s('title'),
                    style: Hue.body(15, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${g.s('startsOn')} to ${g.s('endsOn')} · ${g.i('seats') - g.i('filled')} of ${g.i('seats')} seats left',
                    style: Hue.body(12, color: Hue.muted),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${formatInr(g.d('price'))} a person · sign-up opens in the app soon',
                    style: Hue.body(13, color: Hue.green),
                  ),
                ],
              ),
            ),
        ];

  List<Widget> _gear(BuildContext context, List<Json> gear) => gear.isEmpty
      ? const []
      : [
          HueSectionHeader('Things ${name.split(' ').first} uses'),
          HueCard(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Column(
              children: [
                for (final p in gear)
                  ListTile(
                    leading: const KindMark('Buy', size: 36),
                    title: Text(
                      p.s('title'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(14, weight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${p.s('partner')} · Affiliate link',
                      style: Hue.body(12, color: Hue.muted),
                    ),
                    trailing: const Icon(
                      Icons.open_in_new_rounded,
                      size: 18,
                      color: Hue.muted,
                    ),
                    onTap: () => launchUrl(
                      Uri.parse(mediaUrl(p.s('openPath'))),
                      mode: LaunchMode.externalApplication,
                    ),
                  ),
              ],
            ),
          ),
          Text(
            '$name may earn when you buy from these links.',
            style: Hue.body(12, color: Hue.muted),
          ),
        ];

  List<Widget> _reels(BuildContext context, Json links, List<Json> trips) {
    final rows = [
      for (final e in links.entries)
        ...trips.where((t) => t.s('id') == '${e.value}').take(1),
    ];
    return rows.isEmpty
        ? const []
        : [
            const HueSectionHeader('Seen in a reel'),
            for (final t in rows)
              HueCard(
                padding: const EdgeInsets.all(12),
                onTap: () => context.push('/t/${t.s('id')}'),
                child: Row(
                  children: [
                    const KindMark('Reel', size: 36),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        t.s('title'),
                        style: Hue.body(14, weight: FontWeight.w700),
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: Hue.muted),
                  ],
                ),
              ),
          ];
  }
}
