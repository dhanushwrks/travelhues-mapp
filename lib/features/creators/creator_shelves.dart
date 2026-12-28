import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../shared/hue/hue_kit.dart';
import '../creator_studio/service_forms.dart';
import '../creator_studio/studio_api.dart';
import '../orders/book_sheets.dart';
import '../orders/order_labels.dart';
import '../orders/orders_repository.dart';
import '../planner/planner_models.dart';
import '../planner/planner_widgets.dart';
import '../planner/saved_trips.dart';
import 'creator_travels.dart';
import 'promo_shelf.dart';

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
            _Featured(TripCard.fromJson(featured)),
          ],
          'trips' when trips.isNotEmpty => _trips(context, [
            for (final t in trips)
              if (!showFeatured || t.s('id') != featured.s('id'))
                TripCard.fromJson(t),
          ]),
          'group' => _groups(page.l('groups')),
          'gear' when page.l('gear').isNotEmpty => [
            PromoShelf(name: name, items: page.l('gear')),
          ],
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
    final first = name.split(' ').first;
    if (list.isEmpty) {
      return isOwn
          ? const []
          : [
              HueCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                onTap: () => context.push('/orders/ask'),
                child: Row(
                  children: [
                    Icon(Icons.forum_outlined, color: Hue.muted),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$first takes no questions right now',
                            style: Hue.body(14, weight: FontWeight.w700),
                          ),
                          Text(
                            'See creators who do',
                            style: Hue.body(13, color: Hue.link),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: Hue.muted),
                  ],
                ),
              ),
            ];
    }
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
                  color: Hue.link,
                ),
                title: Text(
                  serviceName(s.s('kind')),
                  style: Hue.body(15, weight: FontWeight.w700),
                ),
                subtitle: Text(
                  s.s('kind') == 'call'
                      ? '${s.i('durationMin')} min${next.isEmpty ? ' · no free times now' : ' · next ${momentLabel(next)}'}'
                      : s.s('kind') == 'dm'
                      ? 'Answer ${withinLabel(s.i('slaHours'))}'
                      : 'Ready ${withinLabel(s.i('slaHours'))} once accepted',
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

  /// Side by side, so a long list does not push the rest of the page away.
  List<Widget> _trips(BuildContext context, List<TripCard> trips) {
    if (trips.isEmpty) return const [];
    void open(TripCard t) => context.push('/t/${t.id}');
    return [
      HueSectionHeader(
        'Trips by ${name.split(' ').first}',
        action: trips.length > 3 ? 'See all ${trips.length}' : null,
        onAction: () => showHueSheet<void>(
          context,
          title: 'Trips by ${name.split(' ').first}',
          builder: (sheet, _) => Column(
            children: [
              for (final t in trips) ...[
                TripRow(
                  trip: t,
                  onTap: () {
                    Navigator.of(sheet).pop();
                    open(t);
                  },
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ),
      HueRail(
        height: 200 + MediaQuery.textScalerOf(context).scale(62),
        children: [
          for (final t in trips)
            SizedBox(
              width: 260,
              child: TripListCard(
                trip: t,
                titleLines: 2,
                mark: t.homeCountry,
                onTap: () => open(t),
              ),
            ),
        ],
      ),
    ];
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
                    style: Hue.body(13, color: Hue.link),
                  ),
                ],
              ),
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
                    Icon(Icons.chevron_right_rounded, color: Hue.muted),
                  ],
                ),
              ),
          ];
  }
}

/// The trip the creator puts first, as one large picture.
class _Featured extends StatelessWidget {
  const _Featured(this.trip);
  final TripCard trip;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: EdgeInsets.zero,
    onTap: () => context.push('/t/${trip.id}'),
    child: SizedBox(
      height: 170 + MediaQuery.textScalerOf(context).scale(70),
      child: Stack(
        fit: StackFit.expand,
        children: [
          StockArt(trip.cover),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.35, 1],
                colors: [Color(0x0012232A), Color(0xE612232A)],
              ),
            ),
          ),
          Positioned(left: 14, top: 14, child: HueBadge(trip.homeCountry)),
          Positioned(
            right: 8,
            top: 8,
            child: SaveTripHeart(trip, onPhoto: true),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 14,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  trip.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.display(22, color: Colors.white),
                ),
                const SizedBox(height: 4),
                Text(
                  '${tripMeta(trip)} · ${priceText(trip.price)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.body(13, color: Colors.white),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
