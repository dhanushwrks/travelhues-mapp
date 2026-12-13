import '../../../shared/models/itinerary.dart';
import '../../../shared/models/story.dart';
import 'onboarding_models.dart';

/// A stop on the draft plan. [sample] stops are fillers, not real places.
class DraftStop {
  const DraftStop({
    required this.title,
    required this.why,
    this.lat = 0,
    this.lng = 0,
    this.sample = false,
  });

  final String title;
  final String why;
  final double lat;
  final double lng;
  final bool sample;

  bool get hasCoords => lat.abs() > 0.0001 || lng.abs() > 0.0001;
}

class DraftDay {
  const DraftDay({required this.number, required this.title, required this.stops});

  final int number;
  final String title;
  final List<DraftStop> stops;
}

/// A creator plan the draft was seeded from, when one could be loaded.
class SeedPlan {
  const SeedPlan({
    required this.storySlug,
    required this.itinerarySlug,
    required this.title,
    required this.creatorName,
    required this.dayCount,
    required this.canApply,
  });

  final String storySlug;
  final String itinerarySlug;
  final String title;
  final String creatorName;
  final int dayCount;
  final bool canApply;
}

class DraftPlan {
  const DraftPlan({
    required this.headline,
    required this.days,
    required this.dayPlans,
    required this.placeholder,
    required this.source,
    this.destinationLabel = '',
    this.country = '',
    this.lat = 0,
    this.lng = 0,
    this.note = '',
    this.seed,
    this.shareUrl = '',
  });

  final String headline;
  final String destinationLabel;
  final String country;
  final double lat;
  final double lng;
  final int days;
  final List<DraftDay> dayPlans;
  final bool placeholder;
  final String source;
  final String note;
  final SeedPlan? seed;
  final String shareUrl;

  int get placeCount => dayPlans.fold(0, (sum, day) => sum + day.stops.where((stop) => !stop.sample).length);

  bool get canApply => seed?.canApply ?? false;
}

/// Headline in the form "Your 4-day Goa plan, built around beaches and food."
String draftHeadline(OnboardingAnswers answers, {String? destination}) {
  final days = answers.days;
  final place = (destination ?? answers.destinationName)?.trim();
  final loves = answers.interests.take(2).map((item) => item.toLowerCase()).join(' and ');
  final length = '$days-day';
  if (place != null && place.isNotEmpty && loves.isNotEmpty) {
    return 'Your $length $place plan, built around $loves.';
  }
  if (place != null && place.isNotEmpty) return 'Your $length $place plan.';
  if (loves.isNotEmpty) return 'Ideas for a $length trip, built around $loves.';
  return 'A $length plan from popular creator itineraries.';
}

int stopsForPace(Pace? pace) => (pace ?? Pace.balanced).stops;

/// Builds a day-by-day draft from a loaded creator plan, or a marked placeholder.
DraftPlan buildDraftPlan({
  required OnboardingAnswers answers,
  SeedPlan? seed,
  ItineraryDetail? detail,
  List<Spot> spots = const [],
  String source = 'quiz',
}) {
  final destination = answers.hasDestination ? answers.destinationName!.trim() : '';
  final stops = _stopsFromPlan(detail, spots, answers);
  if (stops.isEmpty) {
    return placeholderDraft(
      answers,
      source: answers.hasDestination ? source : 'popular',
      seed: seed,
    );
  }
  final days = answers.days;
  return DraftPlan(
    headline: draftHeadline(answers, destination: destination.isEmpty ? null : destination),
    destinationLabel: destination,
    country: answers.destinationCountry ?? '',
    lat: answers.lat ?? 0,
    lng: answers.lng ?? 0,
    days: days,
    dayPlans: arrangeStops(stops, days: days, perDay: stopsForPace(answers.pace)),
    placeholder: false,
    source: source,
    seed: seed,
    shareUrl: answers.shareUrl,
    note: seed == null ? '' : 'Built from ${seed.title} by ${seed.creatorName}.',
  );
}

/// A draft that does not pretend its stops are real places.
DraftPlan placeholderDraft(
  OnboardingAnswers answers, {
  String source = 'popular',
  SeedPlan? seed,
  String? destination,
}) {
  final place = destination ?? (answers.hasDestination ? answers.destinationName!.trim() : '');
  final days = answers.days;
  final perDay = stopsForPace(answers.pace);
  final samples = _sampleStops(answers.interests);
  final stops = [
    for (var i = 0; i < days * perDay && i < samples.length; i++)
      DraftStop(title: samples[i], why: 'Sample stop', sample: true),
  ];
  final fromLink = answers.shareUrl.isNotEmpty;
  final note = StringBuffer('Placeholder draft');
  if (fromLink) {
    note.write(' — places from this link are not ready yet');
  } else if (seed != null) {
    note.write(' — ${seed.title} could not be loaded day by day');
  } else {
    note.write(' — no creator itinerary matched this trip yet');
  }
  note.write('.');
  return DraftPlan(
    headline: draftHeadline(answers, destination: place.isEmpty ? null : place),
    destinationLabel: place,
    country: answers.destinationCountry ?? '',
    lat: answers.lat ?? 0,
    lng: answers.lng ?? 0,
    days: days,
    dayPlans: arrangeStops(stops, days: days, perDay: perDay),
    placeholder: true,
    source: source,
    note: note.toString(),
    seed: null,
    shareUrl: answers.shareUrl,
  );
}

/// Spreads [stops] across [days], never more than [perDay] on a day.
List<DraftDay> arrangeStops(List<DraftStop> stops, {required int days, required int perDay}) {
  final safeDays = days.clamp(1, 60);
  final cap = perDay.clamp(1, 12);
  final pool = stops.take(safeDays * cap).toList();
  final daysOut = <DraftDay>[];
  var cursor = 0;
  for (var index = 0; index < safeDays; index++) {
    final remainingDays = safeDays - index;
    final remaining = pool.length - cursor;
    final count = remaining <= 0 ? 0 : (remaining / remainingDays).ceil().clamp(0, cap);
    final slice = pool.skip(cursor).take(count).toList();
    cursor += slice.length;
    daysOut.add(DraftDay(number: index + 1, title: 'Day ${index + 1}', stops: slice));
  }
  return daysOut;
}

/// Picks a free (or owned) creator plan closest to the traveller's day count.
SeedPlan? chooseSeed(List<SeedPlan> plans, {required int days}) {
  final usable = plans.where((plan) => plan.storySlug.isNotEmpty && plan.itinerarySlug.isNotEmpty).toList();
  if (usable.isEmpty) return null;
  final open = usable.where((plan) => plan.canApply).toList();
  final pool = open.isEmpty ? usable : open;
  pool.sort((a, b) {
    final gap = (a.dayCount - days).abs().compareTo((b.dayCount - days).abs());
    if (gap != 0) return gap;
    if (a.canApply != b.canApply) return a.canApply ? -1 : 1;
    return a.title.compareTo(b.title);
  });
  return pool.first;
}

/// For "not sure yet": the story whose places overlap the chosen interests.
Story? choosePopularStory(List<Story> stories, List<String> interests) {
  Story? best;
  var bestScore = -1;
  for (final story in stories) {
    if (story.archived || story.spots.isEmpty) continue;
    final score = _interestScore(story, interests);
    if (score > bestScore) {
      best = story;
      bestScore = score;
    }
  }
  return best;
}

List<DraftStop> _stopsFromPlan(ItineraryDetail? detail, List<Spot> spots, OnboardingAnswers answers) {
  if (detail == null && spots.isEmpty) return const [];
  final byId = {for (final spot in spots) spot.id: spot};
  final found = <DraftStop>[];
  if (detail != null) {
    for (final day in detail.days) {
      for (final block in day.blocks) {
        if (block is! SpotBlock) continue;
        final spot = byId[block.spotId];
        final title = (spot?.title ?? '').trim().isNotEmpty
            ? spot!.title.trim()
            : block.body.trim();
        if (title.isEmpty) continue;
        found.add(
          DraftStop(
            title: title,
            why: _why(spot, answers),
            lat: spot?.lat ?? 0,
            lng: spot?.lng ?? 0,
          ),
        );
      }
    }
  }
  if (found.isEmpty) {
    for (final spot in spots) {
      if (spot.archived || spot.title.trim().isEmpty) continue;
      found.add(
        DraftStop(
          title: spot.title.trim(),
          why: _why(spot, answers),
          lat: spot.lat,
          lng: spot.lng,
        ),
      );
    }
  }
  return found;
}

String _why(Spot? spot, OnboardingAnswers answers) {
  if (spot == null) return 'From a creator itinerary';
  final interests = answers.interests.map((item) => item.toLowerCase()).toList();
  for (final tag in spot.tags) {
    if (interests.contains(tag.toLowerCase())) {
      return 'Because you like ${tag.toLowerCase()}';
    }
  }
  final haystack = '${spot.title} ${spot.description}'.toLowerCase();
  for (final interest in interests) {
    if (haystack.contains(interest)) return 'Because you like $interest';
  }
  if (answers.pace != null) return 'Fits a ${answers.pace!.label.toLowerCase()} day';
  return 'From a creator itinerary';
}

int _interestScore(Story story, List<String> interests) {
    if (interests.isEmpty) return story.spots.isNotEmpty ? 1 : 0;
  final wanted = interests.map((item) => item.toLowerCase()).toSet();
  var score = 0;
  for (final spot in story.spots) {
    for (final tag in spot.tags) {
      if (wanted.contains(tag.toLowerCase())) score += 2;
    }
    final text = '${spot.title} ${spot.description} ${story.destination.name}'.toLowerCase();
    for (final interest in wanted) {
      if (text.contains(interest)) score += 1;
    }
  }
  return score;
}

List<String> _sampleStops(List<String> interests) {
  final themed = <String>[
    if (interests.any((item) => item.toLowerCase() == 'beaches')) 'A beach morning',
    if (interests.any((item) => item.toLowerCase() == 'food')) 'A long lunch',
    if (interests.any((item) => item.toLowerCase() == 'cafes' || item.toLowerCase() == 'café hopping'))
      'A café stop',
    if (interests.any((item) => item.toLowerCase() == 'temples' || item.toLowerCase() == 'heritage'))
      'A heritage hour',
    if (interests.any((item) => item.toLowerCase() == 'markets')) 'A market wander',
    if (interests.any((item) => item.toLowerCase() == 'hiking' || item.toLowerCase() == 'nature'))
      'A short trail',
    if (interests.any((item) => item.toLowerCase() == 'nightlife')) 'An evening out',
  ];
  const fillers = [
    'A neighbourhood walk',
    'A lookout for sunset',
    'One paid experience',
    'A slow morning',
    'A local find',
    'Time to wander',
  ];
  final seen = <String>{};
  final out = <String>[];
  for (final title in [...themed, ...fillers]) {
    if (seen.add(title)) out.add(title);
  }
  return out;
}
