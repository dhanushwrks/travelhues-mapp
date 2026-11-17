import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../shared/content_repository.dart';
import '../../shared/models/story.dart';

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
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(apiErrorMessage(e))),
        data: (story) {
          if (story == null) {
            return const Center(child: Text('Story not found'));
          }
          return DefaultTabController(
            length: 3,
            child: NestedScrollView(
              headerSliverBuilder: (context, _) => [
                SliverAppBar(
                  expandedHeight: 280,
                  pinned: true,
                  flexibleSpace: FlexibleSpaceBar(
                    title: Text(
                      story.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    background: CachedNetworkImage(
                      imageUrl: mediaUrl(story.coverUrl),
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => Container(color: ThColors.border),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${story.destination.name} · ${story.creator.displayName}',
                          style: const TextStyle(color: ThColors.muted),
                        ),
                        const SizedBox(height: 8),
                        Text(story.summary),
                      ],
                    ),
                  ),
                ),
                const SyncTabBar(),
              ],
              body: TabBarView(
                children: [
                  _SpotList(spots: story.spots),
                  _ItineraryList(itineraries: story.itineraries),
                  _BlogList(blogs: story.blogs),
                ],
              ),
            ),
          );
        },
      ),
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
            Tab(text: 'Spots'),
            Tab(text: 'Itineraries'),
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
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Material(color: ThColors.background, child: tabBar);
  }

  @override
  bool shouldRebuild(covariant _TabBarDelegate oldDelegate) => false;
}

class _SpotList extends StatelessWidget {
  const _SpotList({required this.spots});

  final List<Spot> spots;

  @override
  Widget build(BuildContext context) {
    if (spots.isEmpty) {
      return const Center(child: Text('No spots yet.', style: TextStyle(color: ThColors.muted)));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: spots.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final spot = spots[index];
        return Card(
          child: ListTile(
            title: Text(spot.title),
            subtitle: Text('${spot.type} · ${spot.address}'),
            trailing: spot.locked ? const Icon(Icons.lock_outline) : null,
          ),
        );
      },
    );
  }
}

class _ItineraryList extends StatelessWidget {
  const _ItineraryList({required this.itineraries});

  final List<Itinerary> itineraries;

  @override
  Widget build(BuildContext context) {
    if (itineraries.isEmpty) {
      return const Center(
        child: Text('No itineraries yet.', style: TextStyle(color: ThColors.muted)),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: itineraries.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final item = itineraries[index];
        return Card(
          child: ListTile(
            leading: item.coverUrl.isEmpty
                ? null
                : ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: CachedNetworkImage(
                      imageUrl: mediaUrl(item.coverUrl),
                      width: 56,
                      height: 56,
                      fit: BoxFit.cover,
                    ),
                  ),
            title: Text(item.title),
            subtitle: Text(item.summary, maxLines: 2, overflow: TextOverflow.ellipsis),
            trailing: item.locked ? const Icon(Icons.lock_outline) : null,
          ),
        );
      },
    );
  }
}

class _BlogList extends StatelessWidget {
  const _BlogList({required this.blogs});

  final List<StoryBlog> blogs;

  @override
  Widget build(BuildContext context) {
    if (blogs.isEmpty) {
      return const Center(child: Text('No blogs yet.', style: TextStyle(color: ThColors.muted)));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: blogs.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final blog = blogs[index];
        return Card(
          child: ListTile(
            title: Text(blog.title),
            subtitle: Text(blog.body, maxLines: 3, overflow: TextOverflow.ellipsis),
            trailing: blog.locked ? const Icon(Icons.lock_outline) : null,
          ),
        );
      },
    );
  }
}
