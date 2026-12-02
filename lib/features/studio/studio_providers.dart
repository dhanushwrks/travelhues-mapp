import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session_controller.dart';
import '../../shared/content_repository.dart';
import '../../shared/models/story.dart';
import '../creators/creator_profile_screen.dart';
import '../explore/explore_screen.dart';
import '../plans/itinerary_planner_screen.dart' show itineraryPlannerProvider;
import '../stories/story_detail_screen.dart' show storyProvider;

/// Every story or trip the signed-in user owns, archived pieces included.
/// Creators see these as "Stories", travelers as "My plans".
final myStoriesProvider = FutureProvider.autoDispose<List<Story>>((ref) async {
  final session = ref.watch(sessionProvider).value;
  if (session == null) return const [];
  return ref.watch(contentRepositoryProvider).loadMyStories();
});

/// One owned story by slug (null once it is gone).
final myStoryProvider = Provider.autoDispose.family<AsyncValue<Story?>, String>((ref, slug) {
  return ref.watch(myStoriesProvider).whenData(
        (list) => list.where((s) => s.slug == slug).firstOrNull,
      );
});

/// Countries open for stories.
final openCountriesProvider = FutureProvider.autoDispose((ref) {
  return ref.watch(contentRepositoryProvider).loadEnabledCountries();
});

/// Call after any write so every screen showing the story refreshes.
void refreshStudio(WidgetRef ref) {
  ref.invalidate(myStoriesProvider);
  ref.invalidate(exploreProvider);
  ref.invalidate(profileProvider);
  ref.invalidate(storyProvider);
  ref.invalidate(itineraryPlannerProvider);
}
