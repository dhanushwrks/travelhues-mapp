import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/models/people.dart';
import '../../shared/people_repository.dart';

final savedMarksProvider = FutureProvider.autoDispose<List<ContentMark>>((
  ref,
) async {
  final session = ref.watch(sessionProvider).value;
  if (session == null) return const [];
  final marks = await ref.watch(peopleRepositoryProvider).loadMarks();
  return marks.where((m) => m.action == 'save').toList();
});

/// Saved finds and itineraries.
class SavedScreen extends ConsumerStatefulWidget {
  const SavedScreen({super.key});

  @override
  ConsumerState<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends ConsumerState<SavedScreen> {
  bool _finds = true;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(savedMarksProvider);
    return HuePage(
      back: true,
      onBack: () => context.canPop() ? context.pop() : context.go('/me'),
      title: 'Saved',
      onRefresh: () async => ref.invalidate(savedMarksProvider),
      children: async.when(
        skipLoadingOnReload: true,
        loading: () => const [HueLoading(height: 90), HueLoading(height: 90)],
        error: (e, _) => [
          HueError(error: e, onRetry: () => ref.invalidate(savedMarksProvider)),
        ],
        data: (marks) {
          final finds = marks.where((m) => m.isSpot).toList();
          final plans = marks.where((m) => !m.isSpot).toList();
          final options = [
            'Finds (${finds.length})',
            'Itineraries (${plans.length})',
          ];
          final list = _finds ? finds : plans;
          return [
            HueSegment(
              options: options,
              value: options[_finds ? 0 : 1],
              onChanged: (v) => setState(() => _finds = v == options.first),
            ),
            if (list.isEmpty)
              HueCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _finds
                          ? 'No saved finds yet'
                          : 'No saved itineraries yet',
                      style: Hue.display(20),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _finds
                          ? 'Save a place from a story and it lands here.'
                          : 'Save an itinerary from a story and it lands here.',
                      style: Hue.body(14, color: Hue.muted, height: 1.4),
                    ),
                    const SizedBox(height: 14),
                    HueButton(
                      'Look around',
                      onPressed: () => context.go('/discover'),
                    ),
                  ],
                ),
              )
            else
              for (final mark in list) _Mark(mark: mark),
          ];
        },
      ),
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark({required this.mark});
  final ContentMark mark;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.all(14),
    onTap: () => context.push(
      mark.isSpot
          ? '/stories/_/${mark.storySlug}'
          : '/stories/_/${mark.storySlug}/itineraries/${mark.itinerarySlug}',
    ),
    child: Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Hue.mint,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            mark.isSpot ? Icons.place_outlined : Icons.route_outlined,
            color: Hue.green,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mark.title.isEmpty ? mark.storyTitle : mark.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(15, weight: FontWeight.w700),
              ),
              if (mark.storyTitle.isNotEmpty && mark.title.isNotEmpty)
                Text(
                  mark.storyTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.body(13, color: Hue.muted),
                ),
            ],
          ),
        ),
        const Icon(Icons.chevron_right_rounded, color: Hue.muted),
      ],
    ),
  );
}
