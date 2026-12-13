import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/content_repository.dart';
import '../../../shared/models/story.dart';
import 'draft_plan.dart';
import 'onboarding_models.dart';
import 'onboarding_store.dart';

class DestinationChoice {
  const DestinationChoice({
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

final onboardingDestinationsProvider = FutureProvider<List<DestinationChoice>>((ref) async {
  try {
    final stories = await ref.watch(contentRepositoryProvider).loadDestinations(limit: 24);
    return destinationChoices(stories);
  } catch (_) {
    return const [];
  }
});

/// Unique catalogue destinations, up to eight, in the order the API returned.
List<DestinationChoice> destinationChoices(List<Story> stories, {int limit = 8}) {
  final seen = <String>{};
  final out = <DestinationChoice>[];
  for (final story in stories) {
    final name = story.destination.name.trim();
    if (name.isEmpty) continue;
    if (!seen.add(name.toLowerCase())) continue;
    out.add(
      DestinationChoice(
        name: name,
        country: story.destination.country,
        lat: story.destination.lat,
        lng: story.destination.lng,
      ),
    );
    if (out.length >= limit) break;
  }
  return out;
}

final draftPlanLoaderProvider = Provider<DraftPlanLoader>((ref) {
  return DraftPlanLoader(ref.watch(contentRepositoryProvider));
});

final draftPlanProvider = FutureProvider<DraftPlan>((ref) async {
  final record = await ref.watch(onboardingControllerProvider.future);
  return ref.watch(draftPlanLoaderProvider).load(record.answers);
});

class DraftPlanLoader {
  DraftPlanLoader(this._content);

  final ContentRepository _content;

  Future<DraftPlan> load(OnboardingAnswers answers) async {
    final source = switch (answers.entry) {
      OnboardingEntry.shareReel => 'reel',
      OnboardingEntry.shareYoutube => 'youtube',
      _ => 'quiz',
    };
    try {
      if (!answers.hasDestination) {
        final stories = await _content.loadStories();
        final story = choosePopularStory(stories, answers.interests);
        if (story == null || story.spots.isEmpty) {
          return placeholderDraft(answers, source: 'popular');
        }
        final seededAnswers = answers.copyWith(
          destinationName: story.destination.name,
          destinationCountry: story.destination.country,
          lat: story.destination.lat,
          lng: story.destination.lng,
          destinationUnsure: false,
        );
        final seed = await _seedForStory(story, seededAnswers.days);
        final built = await _fromSeed(
          seededAnswers,
          seed,
          source: 'popular',
          fallbackSpots: story.spots,
        );
        return built ??
            buildDraftPlan(
              answers: seededAnswers,
              spots: story.spots,
              source: 'popular',
            );
      }
      final plans = await _content.loadDestinationItineraries(
        name: answers.destinationName!,
        country: answers.destinationCountry ?? '',
        lat: answers.lat ?? 0,
        lng: answers.lng ?? 0,
      );
      final seeds = [
        for (final plan in plans)
          SeedPlan(
            storySlug: plan.storySlug,
            itinerarySlug: plan.itinerarySlug,
            title: plan.title,
            creatorName: plan.creatorName,
            dayCount: plan.dayCount,
            canApply: plan.free || plan.owned,
          ),
      ];
      final seed = chooseSeed(seeds, days: answers.days);
      if (seed == null) return placeholderDraft(answers, source: source);
      final built = await _fromSeed(answers, seed, source: source);
      return built ?? placeholderDraft(answers, source: source, seed: seed);
    } catch (_) {
      return placeholderDraft(
        answers,
        source: answers.hasDestination ? source : 'popular',
      );
    }
  }

  Future<SeedPlan?> _seedForStory(Story story, int days) async {
    final open = story.itineraries.where((item) => !item.archived && !item.locked).toList();
    if (open.isEmpty) return null;
    final seeds = [
      for (final item in open)
        SeedPlan(
          storySlug: story.slug,
          itinerarySlug: item.slug,
          title: item.title,
          creatorName: story.creator.displayName,
          dayCount: item.dayCount,
          canApply: !item.purchaseOnly || item.priceInr == 0,
        ),
    ];
    return chooseSeed(seeds, days: days);
  }

  Future<DraftPlan?> _fromSeed(
    OnboardingAnswers answers,
    SeedPlan? seed, {
    required String source,
    List<Spot> fallbackSpots = const [],
  }) async {
    if (seed == null) {
      if (fallbackSpots.isEmpty) return null;
      return buildDraftPlan(answers: answers, spots: fallbackSpots, source: source);
    }
    try {
      final loaded = await _content.loadItinerary(seed.storySlug, seed.itinerarySlug);
      if (loaded == null) {
        if (fallbackSpots.isEmpty) return placeholderDraft(answers, source: source, seed: seed);
        return buildDraftPlan(answers: answers, spots: fallbackSpots, seed: seed, source: source);
      }
      return buildDraftPlan(
        answers: answers,
        seed: seed,
        detail: loaded.itinerary,
        spots: loaded.story.spots,
        source: source,
      );
    } catch (_) {
      if (fallbackSpots.isEmpty) return placeholderDraft(answers, source: source, seed: seed);
      return buildDraftPlan(answers: answers, spots: fallbackSpots, seed: seed, source: source);
    }
  }
}
