import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../shared/content_repository.dart';
import '../../shared/widgets/motion.dart';

final creatorsListProvider = FutureProvider.autoDispose((ref) {
  return ref.watch(contentRepositoryProvider).loadCreators(limit: 40);
});

class CreatorsScreen extends ConsumerWidget {
  const CreatorsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(creatorsListProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Creators')),
      body: async.when(
        loading: () => const ThLoading(),
        error: (e, _) => Center(child: Text(apiErrorMessage(e))),
        data: (creators) {
          if (creators.isEmpty) {
            return const Center(
              child: Text('No creators yet.', style: TextStyle(color: ThColors.muted)),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: creators.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final creator = creators[index];
              return ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: ThColors.border),
                ),
                tileColor: ThColors.card,
                leading: CircleAvatar(
                  backgroundImage: creator.avatarUrl.isEmpty
                      ? null
                      : CachedNetworkImageProvider(mediaUrl(creator.avatarUrl)),
                  child: creator.avatarUrl.isEmpty
                      ? Text(creator.displayName.isEmpty
                          ? '?'
                          : creator.displayName[0])
                      : null,
                ),
                title: Text(creator.displayName),
                subtitle: Text(
                  '@${creator.username} · ${creator.stories} stories',
                  style: const TextStyle(color: ThColors.muted),
                ),
                onTap: () => context.push('/u/${creator.username}'),
              );
            },
          );
        },
      ),
    );
  }
}
