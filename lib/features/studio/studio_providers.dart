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

/// Places that already have coordinates, one row per name and country.
final tripPlacesProvider = FutureProvider.autoDispose<List<TripPlace>>((ref) async {
  final stories = await ref.watch(contentRepositoryProvider).loadStories();
  final byKey = <String, TripPlace>{};
  for (final story in stories) {
    final place = story.destination;
    if (place.name.trim().isEmpty) continue;
    if (place.lat.abs() < 0.0001 && place.lng.abs() < 0.0001) continue;
    final country = place.country.toUpperCase();
    byKey['${place.name.trim().toLowerCase()}|$country'] = TripPlace(
      name: place.name.trim(),
      country: country,
      lat: place.lat,
      lng: place.lng,
    );
  }
  final places = byKey.values.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return places;
});

/// A destination the traveler can pick, with the coordinates stored for it.
class TripPlace {
  const TripPlace({
    required this.name,
    required this.country,
    required this.lat,
    required this.lng,
  });

  final String name;
  final String country;
  final double lat;
  final double lng;
}

/// Call after any write so every screen showing the story refreshes.
void refreshStudio(WidgetRef ref) {
  ref.invalidate(myStoriesProvider);
  ref.invalidate(exploreProvider);
  ref.invalidate(profileProvider);
  ref.invalidate(storyProvider);
  ref.invalidate(itineraryPlannerProvider);
}
