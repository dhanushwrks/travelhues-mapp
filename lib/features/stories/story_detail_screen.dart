import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/env.dart';
import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/content_repository.dart';
import '../../shared/models/story.dart';
import '../../shared/spot_copy.dart';
import '../../shared/widgets/motion.dart';
import '../../shared/widgets/purchase.dart';
import '../../shared/widgets/spot_sheet.dart';
import '../trips/trip_destination.dart';

final storyProvider = FutureProvider.family<Story?, String>((ref, slug) {
  return ref.watch(contentRepositoryProvider).loadStory(slug);
});

class StoryDetailScreen extends ConsumerWidget {
  const StoryDetailScreen({
    super.key,
    required this.creatorUsername,
    required this.slug,
  });

  final String creatorUsername;
  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(storyProvider(slug));

    return Scaffold(
      body: async.when(
        loading: () => const SafeArea(child: ThLoading()),
        error: (e, _) => SafeArea(
          child: ThEmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Could not load this story',
            message: apiErrorMessage(e),
            action: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(140, 48)),
              onPressed: () => ref.invalidate(storyProvider(slug)),
              child: const Text('Try again'),
            ),
          ),
        ),
        data: (story) {
          if (story == null) {
            return SafeArea(
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: BackButton(onPressed: () => _leave(context)),
                  ),
                  const Expanded(
                    child: ThEmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'Story not found',
                      message: 'It may have been archived.',
                    ),
                  ),
                ],
              ),
            );
          }
          return DefaultTabController(
            length: 3,
            child: NestedScrollView(
              headerSliverBuilder: (context, _) => [
                SliverAppBar(
                  expandedHeight: 360,
                  pinned: true,
                  stretch: true,
                  backgroundColor: ThColors.foreground,
                  foregroundColor: Colors.white,
                  automaticallyImplyLeading: false,
                  leadingWidth: 64,
                  leading: Padding(
                    padding: const EdgeInsets.only(left: 16, top: 6, bottom: 6),
                    child: _RoundIconButton(
                      icon: Icons.arrow_back_rounded,
                      onTap: () => _leave(context),
                    ),
                  ),
                  actions: [
                    Padding(
                      padding: const EdgeInsets.only(
                        right: 16,
                        top: 6,
                        bottom: 6,
                      ),
                      child: _RoundIconButton(
                        icon: Icons.ios_share_rounded,
                        onTap: () async {
                          await Clipboard.setData(
                            ClipboardData(
                              text:
                                  '${AppEnv.webBaseUrl}/stories/${story.creator.username}/${story.slug}',
                            ),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Link copied')),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                  flexibleSpace: FlexibleSpaceBar(
                    stretchModes: const [StretchMode.zoomBackground],
                    background: _StoryHero(story: story),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                    child: FadeSlideIn(child: _StoryInfo(story: story)),
                  ),
                ),
                const SyncTabBar(),
              ],
              body: TabBarView(
                children: [
                  _SpotList(story: story),
                  _ItineraryList(story: story),
                  _BlogList(story: story),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _leave(BuildContext context) =>
      context.canPop() ? context.pop() : context.go('/');
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: ThShadows.soft,
        ),
        child: Icon(icon, color: ThColors.foreground, size: 20),
      ),
    );
  }
}

/// Cover photo with an arched lower edge and a row of overlapping circular
/// thumbnails (the story's photos) resting on the arch.
class _StoryHero extends StatelessWidget {
  const _StoryHero({required this.story});

  final Story story;

  List<String> get _photos {
    final seen = <String>{};
    final out = <String>[];
    void add(String url) {
      if (url.isNotEmpty && seen.add(url)) out.add(url);
    }

    add(story.coverUrl);
    story.images.forEach(add);
    for (final spot in story.spots) {
      if (spot.images.isNotEmpty) add(spot.images.first);
    }
    return out.take(5).toList();
  }

  @override
  Widget build(BuildContext context) {
    final photos = _photos;
    return Stack(
      fit: StackFit.expand,
      children: [
        CachedNetworkImage(
          imageUrl: mediaUrl(story.coverUrl),
          fit: BoxFit.cover,
          errorWidget: (_, _, _) => Container(color: ThColors.border),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.center,
              colors: [Color(0x66000000), Colors.transparent],
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: -1,
          height: 70,
          child: CustomPaint(painter: _ArchPainter(ThColors.background)),
        ),
        if (photos.length > 1)
          Positioned(
            left: 0,
            right: 0,
            bottom: 6,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < photos.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: _Bubble(
                      url: photos[i],
                      size: i == (photos.length - 1) ~/ 2 ? 74 : 52,
                      ring: i == (photos.length - 1) ~/ 2,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.url, required this.size, required this.ring});

  final String url;
  final double size;
  final bool ring;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: ring ? Border.all(color: ThColors.primary, width: 2) : null,
        boxShadow: ThShadows.soft,
      ),
      child: ClipOval(
        child: CachedNetworkImage(
          imageUrl: mediaUrl(url),
          fit: BoxFit.cover,
          errorWidget: (_, _, _) => Container(color: ThColors.border),
        ),
      ),
    );
  }
}

class _ArchPainter extends CustomPainter {
  const _ArchPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, size.height * 0.55)
      ..quadraticBezierTo(
        size.width / 2,
        -size.height * 0.35,
        size.width,
        size.height * 0.55,
      )
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _ArchPainter old) => old.color != color;
}

/// Starts trip setup with this story's destination already picked.
class _PlanTripButton extends ConsumerWidget {
  const _PlanTripButton({required this.story});

  final Story story;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final place = story.destination.name.trim();
    final session = ref.watch(sessionProvider).value;
    // Trips are for travelers; guests are asked to sign in first.
    if (place.isEmpty || (session != null && session.role != SessionRole.traveler)) {
      return const SizedBox.shrink();
    }
    final target = planTripFromStory(story.slug);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: FilledButton.icon(
        onPressed: () => context.push(session == null ? signInThen(target) : target),
        icon: const Icon(Icons.luggage_rounded),
        label: Text('Plan a trip to $place'),
      ),
    );
  }
}

class _StoryInfo extends StatelessWidget {
  const _StoryInfo({required this.story});

  final Story story;

  @override
  Widget build(BuildContext context) {
    final place = [
      story.destination.name,
      story.destination.country,
    ].where((e) => e.isNotEmpty).join(', ');
    final lockedPrices = <int>[
      for (final s in story.spots)
        if (s.locked) s.priceInr,
      for (final i in story.itineraries)
        if (i.locked) i.priceInr,
      for (final b in story.blogs)
        if (b.locked) b.priceInr,
    ];
    final days = story.itineraries.fold<int>(
      0,
      (m, i) => i.dayCount > m ? i.dayCount : m,
    );
    final stats = <(IconData, String)>[
      if (story.spots.isNotEmpty)
        (Icons.place_outlined, '${story.spots.length} finds'),
      if (story.itineraries.isNotEmpty)
        (Icons.route_outlined, '${story.itineraries.length} plans'),
      if (story.blogs.isNotEmpty)
        (Icons.menu_book_outlined, '${story.blogs.length} blogs'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on_rounded,
                        size: 18,
                        color: ThColors.primary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          place,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    story.title,
                    style: const TextStyle(
                      fontSize: 28,
                      height: 1.12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Pressable(
                    onTap: () => context.push('/u/${story.creator.username}'),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 13,
                          backgroundColor: ThColors.card,
                          backgroundImage: story.creator.avatarUrl.isEmpty
                              ? null
                              : CachedNetworkImageProvider(
                                  mediaUrl(story.creator.avatarUrl),
                                ),
                          child: story.creator.avatarUrl.isEmpty
                              ? Text(
                                  story.creator.displayName.isEmpty
                                      ? '?'
                                      : story.creator.displayName[0]
                                            .toUpperCase(),
                                  style: const TextStyle(fontSize: 11),
                                )
                              : null,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'by ${story.creator.displayName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: ThColors.muted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: ThColors.muted,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFBFE6E9),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        lockedPrices.isEmpty
                            ? 'Free'
                            : formatInr(
                                lockedPrices.reduce((a, b) => a < b ? a : b),
                              ),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (lockedPrices.isNotEmpty)
                        const Text(
                          'unlock from',
                          style: TextStyle(fontSize: 10, color: ThColors.muted),
                        ),
                    ],
                  ),
                ),
                if (days > 0) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCD9F6),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      '$days ${days == 1 ? 'day' : 'days'}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        if (stats.isNotEmpty) ...[
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (icon, label) in stats)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: ThColors.foreground.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 15),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
        _PlanTripButton(story: story),
        const SizedBox(height: 20),
        const Text(
          'About this story',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          story.summary,
          style: const TextStyle(height: 1.55, color: ThColors.muted),
        ),
      ],
    );
  }
}

class SyncTabBar extends StatelessWidget {
  const SyncTabBar({super.key});

  @override
  Widget build(BuildContext context) {
    return const SliverPersistentHeader(
      pinned: true,
      delegate: _TabBarDelegate(
        TabBar(
          labelColor: ThColors.primary,
          unselectedLabelColor: ThColors.muted,
          indicatorColor: ThColors.primary,
          tabs: [
            Tab(text: 'Finds'),
            Tab(text: 'Plans'),
            Tab(text: 'Blogs'),
          ],
        ),
      ),
    );
  }
}

class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  const _TabBarDelegate(this.tabBar);

  final TabBar tabBar;

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Material(color: ThColors.background, child: tabBar);
  }

  @override
  bool shouldRebuild(covariant _TabBarDelegate oldDelegate) => false;
}

Future<void> _unlock(
  BuildContext context,
  WidgetRef ref, {
  required Story story,
  required String kind,
  required String itemId,
  required String title,
  required int price,
}) async {
  final done = await showPurchaseSheet(
    context,
    ref,
    storySlug: story.slug,
    kind: kind,
    itemId: itemId,
    title: title,
    priceInr: price,
  );
  if (done) {
    ref.invalidate(storyProvider(story.slug));
    if (kind == 'itinerary' && context.mounted) {
      final use = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Use it now?'),
          content: const Text('Start a trip from this plan. You can change the dates.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Not now')),
            FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Use it')),
          ],
        ),
      );
      if (use == true && context.mounted) {
        context.push('/plans/new?story=${story.slug}&itinerary=$itemId');
      }
    }
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(text, style: const TextStyle(color: ThColors.muted)),
    );
  }
}

class _SpotList extends ConsumerStatefulWidget {
  const _SpotList({required this.story});

  final Story story;

  @override
  ConsumerState<_SpotList> createState() => _SpotListState();
}

class _SpotListState extends ConsumerState<_SpotList> {
  var _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final story = widget.story;
    if (story.spots.isEmpty) return const _Empty('No finds yet.');
    final categories = <String>{for (final s in story.spots) s.type}.toList()
      ..sort();
    final spots = story.spots
        .where((s) => _filter == 'all' || s.type == _filter)
        .toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        if (categories.length > 1)
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final c in ['all', ...categories])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        c == 'all'
                            ? 'All'
                            : '${c[0].toUpperCase()}${c.substring(1)}',
                      ),
                      selected: _filter == c,
                      onSelected: (_) => setState(() => _filter = c),
                    ),
                  ),
              ],
            ),
          ),
        for (var i = 0; i < spots.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: FadeSlideIn.index(
              i,
              key: ValueKey('$_filter-${spots[i].id}'),
              child: _PieceTile(
                image: spots[i].images.isEmpty ? '' : spots[i].images.first,
                eyebrow: spots[i].type,
                title: spots[i].title,
                body: spots[i].locked
                    ? ''
                    : unpackSpotDescription(spots[i].description).summary,
                meta: spots[i].locked
                    ? null
                    : [
                        if (spots[i].avgMinutes > 0)
                          formatDuration(
                            spots[i].avgMinutes,
                            type: spots[i].type,
                          ),
                        if (spots[i].avgCostThb > 0)
                          formatInr(spots[i].avgCostThb),
                      ].join(' · '),
                lockedPrice: spots[i].locked ? spots[i].priceInr : null,
                onTap: () => spots[i].locked
                    ? _unlock(
                        context,
                        ref,
                        story: story,
                        kind: 'spot',
                        itemId: spots[i].id,
                        title: spots[i].title,
                        price: spots[i].priceInr,
                      )
                    : showSpotSheet(context, spots[i]),
              ),
            ),
          ),
      ],
    );
  }
}

class _ItineraryList extends ConsumerWidget {
  const _ItineraryList({required this.story});

  final Story story;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = story.itineraries;
    if (items.isEmpty) return const _Empty('No plans yet.');
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final item = items[index];
        return FadeSlideIn.index(
          index,
          child: _PieceTile(
            image: item.coverUrl.isEmpty ? story.coverUrl : item.coverUrl,
            eyebrow: item.dayCount > 0
                ? '${item.dayCount} ${item.dayCount == 1 ? 'day' : 'days'}'
                : 'Plan',
            title: item.title,
            body: item.summary,
            lockedPrice: item.locked ? item.priceInr : null,
            onTap: () => item.locked
                ? _unlock(
                    context,
                    ref,
                    story: story,
                    kind: 'itinerary',
                    itemId: item.slug,
                    title: item.title,
                    price: item.priceInr,
                  )
                : context.push(
                    '/stories/${story.creator.username}/${story.slug}/itineraries/${item.slug}',
                  ),
          ),
        );
      },
    );
  }
}

class _BlogList extends ConsumerWidget {
  const _BlogList({required this.story});

  final Story story;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blogs = story.blogs;
    if (blogs.isEmpty) return const _Empty('No blogs yet.');
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      itemCount: blogs.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final blog = blogs[index];
        return FadeSlideIn.index(
          index,
          child: _PieceTile(
            image: blog.coverUrl,
            eyebrow: 'Blog',
            title: blog.title,
            body: blog.locked ? '' : blog.body.replaceAll(RegExp(r'\s+'), ' '),
            lockedPrice: blog.locked ? blog.priceInr : null,
            onTap: () => blog.locked
                ? _unlock(
                    context,
                    ref,
                    story: story,
                    kind: 'blog',
                    itemId: blog.slug,
                    title: blog.title,
                    price: blog.priceInr,
                  )
                : context.push(
                    '/stories/${story.creator.username}/${story.slug}/blogs/${blog.slug}',
                  ),
          ),
        );
      },
    );
  }
}

/// Shared row for finds, plans and blogs.
class _PieceTile extends StatelessWidget {
  const _PieceTile({
    required this.image,
    required this.eyebrow,
    required this.title,
    required this.body,
    required this.onTap,
    this.meta,
    this.lockedPrice,
  });

  final String image;
  final String eyebrow;
  final String title;
  final String body;
  final String? meta;
  final int? lockedPrice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: ThColors.card,
          borderRadius: BorderRadius.circular(22),
          boxShadow: ThShadows.soft,
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                width: 84,
                height: 84,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    image.isEmpty
                        ? Container(color: ThColors.border)
                        : CachedNetworkImage(
                            imageUrl: mediaUrl(image),
                            fit: BoxFit.cover,
                            errorWidget: (_, _, _) =>
                                Container(color: ThColors.border),
                          ),
                    if (lockedPrice != null)
                      Container(
                        color: Colors.black.withValues(alpha: 0.35),
                        child: const Icon(
                          Icons.lock_rounded,
                          color: Colors.white,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    eyebrow.toUpperCase(),
                    style: const TextStyle(
                      color: ThColors.primary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  if (lockedPrice != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Unlock for ${formatInr(lockedPrice!)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ] else if (body.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: ThColors.muted,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                  if (meta != null && meta!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      meta!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Icon(
              lockedPrice != null
                  ? Icons.lock_outline_rounded
                  : Icons.chevron_right_rounded,
              color: ThColors.muted,
            ),
          ],
        ),
      ),
    );
  }
}

/// A blog, read full screen.
class BlogScreen extends ConsumerWidget {
  const BlogScreen({
    super.key,
    required this.storySlug,
    required this.blogSlug,
  });

  final String storySlug;
  final String blogSlug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(storyProvider(storySlug));
    return Scaffold(
      appBar: AppBar(),
      body: async.when(
        loading: () => const ThLoading(rows: 2),
        error: (e, _) => ThEmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load this blog',
          message: apiErrorMessage(e),
        ),
        data: (story) {
          final blog = story?.blogs
              .where((b) => b.slug == blogSlug)
              .firstOrNull;
          if (story == null || blog == null) {
            return const ThEmptyState(
              icon: Icons.search_off_rounded,
              title: 'Blog not found',
            );
          }
          if (blog.locked) {
            return LockedGate(
              title: blog.title,
              noun: 'blog',
              priceInr: blog.priceInr,
              onUnlock: () => _unlock(
                context,
                ref,
                story: story,
                kind: 'blog',
                itemId: blog.slug,
                title: blog.title,
                price: blog.priceInr,
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 48),
            children: [
              if (blog.coverUrl.isNotEmpty)
                FadeSlideIn(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: AspectRatio(
                      aspectRatio: 16 / 10,
                      child: CachedNetworkImage(
                        imageUrl: mediaUrl(blog.coverUrl),
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) =>
                            Container(color: ThColors.border),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              FadeSlideIn.index(
                1,
                child: Text(
                  blog.title,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              FadeSlideIn.index(
                2,
                child: Pressable(
                  onTap: () => context.push('/u/${story.creator.username}'),
                  child: Text(
                    'By ${story.creator.displayName} · ${story.title}',
                    style: const TextStyle(color: ThColors.muted),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              FadeSlideIn.index(
                3,
                child: SelectableText(
                  blog.body,
                  style: const TextStyle(fontSize: 16, height: 1.65),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
