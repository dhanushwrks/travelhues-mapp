import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../shared/content_repository.dart';
import '../../shared/models/story.dart';

final destinationsProvider =
    FutureProvider.autoDispose.family<List<Story>, String>((ref, country) {
  return ref.watch(contentRepositoryProvider).loadDestinations(
        country: country.isEmpty ? null : country,
        limit: 40,
      );
});

class DestinationsScreen extends ConsumerWidget {
  const DestinationsScreen({super.key, this.country = ''});

  final String country;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(destinationsProvider(country.toUpperCase()));
    return Scaffold(
      appBar: AppBar(
        title: Text(
          country.isEmpty ? 'Destinations' : 'Destinations · ${country.toUpperCase()}',
        ),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(apiErrorMessage(e))),
        data: (stories) {
          if (stories.isEmpty) {
            return const Center(
              child: Text(
                'No destinations with itineraries yet.',
                style: TextStyle(color: ThColors.muted),
              ),
            );
          }
          return GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.72,
            ),
            itemCount: stories.length,
            itemBuilder: (context, index) {
              final story = stories[index];
              return InkWell(
                onTap: () => context.push(
                  '/stories/${story.creator.username}/${story.slug}',
                ),
                borderRadius: BorderRadius.circular(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: CachedNetworkImage(
                          imageUrl: mediaUrl(story.coverUrl),
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) =>
                              Container(color: ThColors.border),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      story.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      story.destination.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: ThColors.muted, fontSize: 12),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
