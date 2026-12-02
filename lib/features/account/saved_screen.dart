import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/models/people.dart';
import '../../shared/people_repository.dart';
import '../../shared/widgets/motion.dart';

final savedMarksProvider = FutureProvider.autoDispose<List<ContentMark>>((ref) async {
  final session = ref.watch(sessionProvider).value;
  if (session == null) return const [];
  final marks = await ref.watch(peopleRepositoryProvider).loadMarks();
  return marks.where((m) => m.action == 'save').toList();
});

/// Saved finds and itineraries.
class SavedScreen extends ConsumerWidget {
  const SavedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(savedMarksProvider);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(title: const Text('Saved')),
        body: async.when(
          loading: () => const ThLoading(rows: 4),
          error: (e, _) => ThEmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Could not load your saved items',
            message: apiErrorMessage(e),
            action: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(140, 48)),
              onPressed: () => ref.invalidate(savedMarksProvider),
              child: const Text('Try again'),
            ),
          ),
          data: (marks) {
            final spots = marks.where((m) => m.isSpot).toList();
            final plans = marks.where((m) => !m.isSpot).toList();
            return Column(
              children: [
                TabBar(
                  tabs: [
                    Tab(text: 'Finds (${spots.length})'),
                    Tab(text: 'Itineraries (${plans.length})'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _MarkList(
                        marks: spots,
                        icon: Icons.place_outlined,
                        emptyTitle: 'No saved finds yet',
                        emptyBody: 'Save a find from a story and it lands here.',
                        onRefresh: () async => ref.invalidate(savedMarksProvider),
                      ),
                      _MarkList(
                        marks: plans,
                        icon: Icons.route_outlined,
                        emptyTitle: 'No saved itineraries yet',
                        emptyBody: 'Save an itinerary from a destination and it lands here.',
                        onRefresh: () async => ref.invalidate(savedMarksProvider),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MarkList extends StatelessWidget {
  const _MarkList({
    required this.marks,
    required this.icon,
    required this.emptyTitle,
    required this.emptyBody,
    required this.onRefresh,
  });

  final List<ContentMark> marks;
  final IconData icon;
  final String emptyTitle;
  final String emptyBody;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    if (marks.isEmpty) {
      return ThEmptyState(
        icon: icon,
        title: emptyTitle,
        message: emptyBody,
        action: OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(160, 48)),
          onPressed: () => context.go('/'),
          child: const Text('Explore stories'),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
        itemCount: marks.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final mark = marks[index];
          return FadeSlideIn.index(
            index,
            child: Pressable(
              onTap: () => context.push(
                mark.isSpot
                    ? '/stories/_/${mark.storySlug}'
                    : '/stories/_/${mark.storySlug}/itineraries/${mark.itinerarySlug}',
              ),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: ThColors.card,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: ThColors.border),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: ThColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(icon, color: ThColors.primary),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            mark.title.isEmpty ? mark.storyTitle : mark.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if (mark.storyTitle.isNotEmpty && mark.title.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                mark.storyTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: ThColors.muted, fontSize: 13),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: ThColors.muted),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
