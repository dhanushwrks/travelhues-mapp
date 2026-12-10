import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/models/story.dart';
import '../../studio/studio_repository.dart';
import '../../trips/trip_repository.dart';
import 'draft_plan.dart';
import 'onboarding_models.dart';
import 'preferences_repository.dart';

typedef StoryCreator = Future<Story> Function(Map<String, dynamic> body);
typedef DetailSaver = Future<void> Function(String slug, Map<String, dynamic> body);
typedef ItineraryApplier = Future<void> Function(
  String slug,
  String sourceStorySlug,
  String itinerarySlug,
  int days,
);
typedef InboxAdder = Future<void> Function(String slug, String url);
typedef PreferenceSyncer = Future<void> Function(OnboardingAnswers answers, String? tripSlug);

/// Creates the traveller's trip from the draft once they have an account.
class OnboardingTripCreator {
  const OnboardingTripCreator({
    required this.createStory,
    required this.saveDetails,
    this.applyItinerary,
    this.addInbox,
    this.sync,
    this.slugify,
  });

  final StoryCreator createStory;
  final DetailSaver saveDetails;
  final ItineraryApplier? applyItinerary;
  final InboxAdder? addInbox;
  final PreferenceSyncer? sync;
  final String Function(String title)? slugify;

  Future<String> create({
    required OnboardingAnswers answers,
    DraftPlan? plan,
  }) async {
    final place = _place(answers, plan);
    final title = place.name == 'Trip ideas' ? 'My next trip' : '${place.name} trip';
    final slugSeed = slugify?.call(title) ?? StudioRepository.slugify(title, 'trip');
    final story = await createStory({
      'slug': slugSeed,
      'title': title,
      'summary': plan?.headline ?? '',
      'coverUrl': '',
      'destination': {
        'name': place.name,
        'country': place.country,
        'lat': place.lat,
        'lng': place.lng,
      },
    });
    final slug = story.slug.isEmpty ? slugSeed : story.slug;
    final payload = tripDetailPayload(answers);
    try {
      await saveDetails(slug, payload.extended);
    } catch (_) {
      try {
        await saveDetails(slug, payload.core);
      } catch (_) {}
    }
    final seed = plan?.seed;
    if (plan != null && plan.canApply && seed != null && applyItinerary != null) {
      try {
        await applyItinerary!(slug, seed.storySlug, seed.itinerarySlug, answers.days);
      } catch (_) {}
    }
    final link = answers.shareUrl.trim();
    if (link.isNotEmpty && addInbox != null) {
      try {
        await addInbox!(slug, link);
      } catch (_) {}
    }
    if (sync != null) {
      try {
        await sync!(answers, slug);
      } catch (_) {}
    }
    return slug;
  }
}

class _Place {
  const _Place({required this.name, required this.country, required this.lat, required this.lng});

  final String name;
  final String country;
  final double lat;
  final double lng;
}

_Place _place(OnboardingAnswers answers, DraftPlan? plan) {
  final named = answers.hasDestination ? answers.destinationName!.trim() : '';
  final fromPlan = (plan?.destinationLabel ?? '').trim();
  final name = named.isNotEmpty ? named : (fromPlan.isNotEmpty ? fromPlan : 'Trip ideas');
  final rawCountry = (answers.destinationCountry ?? '').trim().isNotEmpty
      ? answers.destinationCountry!.trim()
      : (plan?.country ?? '');
  final country = rawCountry.toUpperCase();
  final lat = answers.lat ?? plan?.lat;
  final lng = answers.lng ?? plan?.lng;
  final hasPoint = lat != null && lng != null && (lat.abs() > 0.0001 || lng.abs() > 0.0001);
  return _Place(
    name: name,
    country: country.length == 2 ? country : 'IN',
    lat: hasPoint ? lat : 20.5937,
    lng: hasPoint ? lng : 78.9629,
  );
}

final onboardingTripCreatorProvider = Provider<OnboardingTripCreator>((ref) {
  final studio = ref.watch(studioRepositoryProvider);
  final trips = ref.watch(tripRepositoryProvider);
  final prefs = ref.watch(onboardingPreferencesProvider);
  return OnboardingTripCreator(
    createStory: studio.createStory,
    saveDetails: trips.saveDetails,
    applyItinerary: (slug, storySlug, itinerarySlug, days) async {
      await trips.applyItinerary(
        slug,
        sourceStorySlug: storySlug,
        itinerarySlug: itinerarySlug,
        days: days,
      );
    },
    addInbox: (slug, url) async {
      await trips.addInbox(slug, url: url);
    },
    sync: (answers, slug) async {
      await prefs.sync(answers: answers, status: OnboardingStatus.completed);
    },
  );
});
