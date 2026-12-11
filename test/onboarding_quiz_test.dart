import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/features/intro/intro_store.dart';
import 'package:travelhues_mapp/features/onboarding/quiz/budget_presets.dart';
import 'package:travelhues_mapp/features/onboarding/quiz/draft_loader.dart';
import 'package:travelhues_mapp/features/onboarding/quiz/draft_plan.dart';
import 'package:travelhues_mapp/features/onboarding/quiz/onboarding_models.dart';
import 'package:travelhues_mapp/features/onboarding/quiz/onboarding_routing.dart';
import 'package:travelhues_mapp/features/onboarding/quiz/onboarding_store.dart';
import 'package:travelhues_mapp/features/onboarding/quiz/preferences_repository.dart';
import 'package:travelhues_mapp/features/onboarding/quiz/quiz_screen.dart';
import 'package:travelhues_mapp/features/studio/studio_providers.dart';
import 'package:travelhues_mapp/shared/models/itinerary.dart';
import 'package:travelhues_mapp/shared/models/story.dart';

void main() {
  group('budget presets', () {
    test('4 days and 2 people match the placeholder bands', () {
      final options = budgetPresets(days: 4, party: 2);
      expect(options.map((option) => option.label).toList(), [
        'Under ₹10,000',
        '₹10,000–20,000',
        '₹20,000–40,000',
        '₹40,000+',
      ]);
      expect(options.map((option) => option.hint).toList(), [
        'Up to ₹5,000 per person · up to ₹1,250 per person per day',
        '₹5,000–10,000 per person · ₹1,250–2,500 per person per day',
        '₹10,000–20,000 per person · ₹2,500–5,000 per person per day',
        '₹20,000+ per person · ₹5,000+ per person per day',
      ]);
    });

    test('7 days and 4 people scale the same rates', () {
      final options = budgetPresets(days: 7, party: 4);
      expect(options.map((option) => option.label).toList(), [
        'Under ₹35,000',
        '₹35,000–70,000',
        '₹70,000–1,40,000',
        '₹1,40,000+',
      ]);
    });

    test('a typed total becomes per person and per day', () {
      expect(
        budgetHintForCustom(totalInr: 30000, days: 4, party: 4),
        '₹7,500 per person · ₹1,875 per person per day',
      );
    });

    test('a skipped When uses 4 days and says so', () {
      expect(resolvedTripDays(datePrecision: 'unknown', start: null, end: null), 4);
      expect(resolvedTripDays(datePrecision: 'month', start: null, end: null), 4);
      expect(tripDaysAssumed(datePrecision: 'month', start: null, end: null), isTrue);
      final hint = budgetPresets(days: 4, party: 2, daysAssumed: true).first.hint;
      expect(hint, endsWith('assuming 4 days'));
    });

    test('exact dates count inclusive days', () {
      final start = DateTime(2026, 12, 1);
      final end = DateTime(2026, 12, 4);
      expect(resolvedTripDays(datePrecision: 'exact', start: start, end: end), 4);
      expect(tripDaysAssumed(datePrecision: 'exact', start: start, end: end), isFalse);
    });

    test('party size follows who is coming', () {
      expect(resolvedPartySize(companions: null, partySize: null), 1);
      expect(resolvedPartySize(companions: 'solo', partySize: null), 1);
      expect(resolvedPartySize(companions: 'partner', partySize: null), 2);
      expect(resolvedPartySize(companions: 'friends', partySize: null), 4);
      expect(resolvedPartySize(companions: 'friends', partySize: 6), 6);
      expect(resolvedPartySize(companions: 'family_kids', partySize: 3), 3);
    });

    test('friendly rounding uses 5,000 then 10,000 steps', () {
      expect(friendlyRupee(3750), 5000);
      expect(friendlyRupee(10000), 10000);
      expect(friendlyRupee(70000), 70000);
      expect(friendlyRupee(140000), 140000);
    });
  });

  group('quiz progress', () {
    test('each skip moves on, and the sixth finishes', () {
      var progress = const QuizProgress();
      final seen = <OnboardingQuestion>[];
      for (var i = 0; i < QuizProgress.questionCount; i++) {
        seen.add(progress.question);
        expect(progress.index, i);
        final result = progress.skip();
        if (i < QuizProgress.questionCount - 1) {
          expect(result.finished, isFalse);
          progress = result.progress!;
        } else {
          expect(result.finished, isTrue);
          expect(result.finishedAnswers?.hasDestination, isFalse);
        }
      }
      expect(seen, OnboardingQuestion.values);
    });

    test('continue without an answer stays put', () {
      const progress = QuizProgress();
      final result = progress.advance();
      expect(result.needsAnswer, isTrue);
      expect(result.progress?.question, OnboardingQuestion.whereNext);
    });

    test('an answer continues, and back keeps it', () {
      final answered = const QuizProgress().withAnswers(
        const OnboardingAnswers(destinationUnsure: true),
      );
      final next = answered.advance();
      expect(next.progress?.question, OnboardingQuestion.when);
      expect(next.progress?.answers.destinationUnsure, isTrue);
      expect(next.progress?.back()?.question, OnboardingQuestion.whereNext);
    });

    test('interests stop at five', () {
      var chosen = <String>[];
      for (final interest in onboardingInterests) {
        chosen = toggleInterest(chosen, interest);
      }
      expect(chosen, onboardingInterests.take(5).toList());
      chosen = toggleInterest(chosen, 'Food');
      expect(chosen, isNot(contains('Food')));
      expect(chosen, hasLength(4));
    });

    test('budget chips follow the days and party already captured', () {
      final answers = OnboardingAnswers(
        datePrecision: DatePrecision.exact,
        start: DateTime(2026, 6, 1),
        end: DateTime(2026, 6, 7),
        companions: Companion.family,
        partySize: 4,
      );
      expect(answers.days, 7);
      expect(answers.party, 4);
      expect(budgetPresets(days: answers.days, party: answers.party).first.label, 'Under ₹35,000');
    });

    test('not sure, flexible, and a preset all count as answers', () {
      expect(
        const QuizProgress().withAnswers(const OnboardingAnswers(destinationUnsure: true)).hasAnswer,
        isTrue,
      );
      expect(
        QuizProgress(question: OnboardingQuestion.when).withAnswers(
          const OnboardingAnswers(datePrecision: DatePrecision.flexible),
        ).hasAnswer,
        isTrue,
      );
      expect(
        QuizProgress(question: OnboardingQuestion.budget).withAnswers(
          const OnboardingAnswers(budgetSource: BudgetSource.notSure),
        ).hasAnswer,
        isTrue,
      );
    });
  });

  group('routing', () {
    test('a new email or Google signup starts the quiz', () {
      expect(
        postAuthDestination(
          role: SessionRole.traveler,
          signupRoute: true,
          purpose: AuthPurpose.newTraveler,
          status: OnboardingStatus.notStarted,
          freshAccount: false,
          reachedDraft: false,
          returnPath: null,
        ),
        '/onboarding',
      );
      expect(
        postAuthDestination(
          role: SessionRole.traveler,
          signupRoute: false,
          purpose: AuthPurpose.signIn,
          status: OnboardingStatus.notStarted,
          freshAccount: true,
          reachedDraft: false,
          returnPath: null,
        ),
        '/onboarding',
      );
    });

    test('a returning sign-in keeps its destination', () {
      expect(
        postAuthDestination(
          role: SessionRole.traveler,
          signupRoute: false,
          purpose: AuthPurpose.signIn,
          status: OnboardingStatus.notStarted,
          freshAccount: false,
          reachedDraft: false,
          returnPath: '/plans/goa',
        ),
        '/plans/goa',
      );
      expect(
        postAuthDestination(
          role: SessionRole.traveler,
          signupRoute: false,
          purpose: AuthPurpose.signIn,
          status: OnboardingStatus.completed,
          freshAccount: false,
          reachedDraft: true,
          returnPath: null,
        ),
        '/',
      );
    });

    test('saving the draft comes back to the plan', () {
      expect(
        postAuthDestination(
          role: SessionRole.traveler,
          signupRoute: true,
          purpose: AuthPurpose.saveTrip,
          status: OnboardingStatus.inProgress,
          freshAccount: true,
          reachedDraft: true,
          returnPath: '/onboarding/plan',
        ),
        '/onboarding/plan',
      );
    });

    test('admins and creators skip the quiz', () {
      expect(
        postAuthDestination(
          role: SessionRole.admin,
          signupRoute: true,
          purpose: AuthPurpose.newTraveler,
          status: OnboardingStatus.notStarted,
          freshAccount: true,
          reachedDraft: false,
          returnPath: null,
        ),
        '/admin',
      );
      expect(
        postAuthDestination(
          role: SessionRole.tcc,
          signupRoute: false,
          purpose: AuthPurpose.signIn,
          status: null,
          freshAccount: false,
          reachedDraft: false,
          returnPath: null,
        ),
        '/storefront',
      );
    });

    test('a fresh Google account is one created in the last few minutes', () {
      final now = DateTime.utc(2026, 12, 10, 12);
      expect(
        looksLikeNewAccount({
          'user': {'createdAt': now.subtract(const Duration(minutes: 1)).toIso8601String()},
        }, now: now),
        isTrue,
      );
      expect(
        looksLikeNewAccount({
          'user': {'createdAt': now.subtract(const Duration(days: 30)).toIso8601String()},
        }, now: now),
        isFalse,
      );
      expect(looksLikeNewAccount({'isNew': true}, now: now), isTrue);
      expect(looksLikeNewAccount({'user': {}}, now: now), isFalse);
    });

    test('a reel with no trips asks who and budget; an existing trip does not', () {
      expect(
        shareTargetMode(text: 'https://www.instagram.com/reel/abc', tripCount: 0),
        ShareTargetMode.fastPath,
      );
      expect(
        shareTargetMode(text: 'https://youtu.be/abc', tripCount: 0),
        ShareTargetMode.fastPath,
      );
      expect(
        shareTargetMode(text: 'https://youtube.com/watch?v=abc', tripCount: 2),
        ShareTargetMode.pickTrip,
      );
      expect(
        shareTargetMode(text: 'https://example.com/post', tripCount: 0),
        ShareTargetMode.pickTrip,
      );
      expect(classifyShare('https://instagram.com/reel/1'), ShareKind.reel);
      expect(entryForShare('https://youtu.be/1'), OnboardingEntry.shareYoutube);
    });

    test('the welcome still only greets a signed-out first open of Home', () {
      expect(shouldShowIntro(seen: false, signedIn: false, path: '/'), isTrue);
      expect(shouldShowIntro(seen: false, signedIn: false, path: '/plans/share'), isFalse);
      expect(shouldShowIntro(seen: false, signedIn: false, path: '/onboarding'), isFalse);
    });
  });

  group('draft plan', () {
    test('a creator plan becomes days, and an empty catalogue is a placeholder', () {
      final answers = OnboardingAnswers(
        destinationName: 'Goa',
        destinationCountry: 'IN',
        lat: 15.4,
        lng: 73.8,
        interests: const ['Beaches', 'Food'],
        pace: Pace.balanced,
      );
      final detail = ItineraryDetail(
        slug: 'goa-week',
        title: 'Goa week',
        summary: '',
        coverUrl: '',
        days: [
          PlanDay(title: 'One', blocks: [const SpotBlock(spotId: 'a', body: '')]),
          PlanDay(title: 'Two', blocks: [const SpotBlock(spotId: 'b', body: '')]),
        ],
      );
      final spots = [
        const Spot(
          id: 'a',
          type: 'activity',
          title: 'Palolem',
          description: 'A beach',
          images: [],
          lat: 15.01,
          lng: 74.02,
          address: '',
          avgMinutes: 60,
          avgCostThb: 0,
          tags: ['Beaches'],
        ),
        const Spot(
          id: 'b',
          type: 'activity',
          title: 'Fish curry',
          description: 'Lunch',
          images: [],
          lat: 15.2,
          lng: 74.1,
          address: '',
          avgMinutes: 40,
          avgCostThb: 500,
          tags: ['Food'],
        ),
      ];
      final plan = buildDraftPlan(answers: answers, detail: detail, spots: spots);
      expect(plan.placeholder, isFalse);
      expect(plan.headline, 'Your 4-day Goa plan, built around beaches and food.');
      expect(plan.placeCount, 2);
      expect(plan.dayPlans.first.stops.first.why, 'Because you like beaches');

      final empty = placeholderDraft(const OnboardingAnswers());
      expect(empty.placeholder, isTrue);
      expect(empty.note, contains('Placeholder draft'));
      expect(empty.dayPlans.expand((day) => day.stops).every((stop) => stop.sample), isTrue);
    });

    test('not sure picks the story that matches interests', () {
      Story story(String name, List<String> tags) => Story(
            slug: name,
            title: name,
            summary: '',
            coverUrl: '',
            destination: Destination(name: name, country: 'IN', lat: 1, lng: 2),
            creator: const Creator(username: 'a', displayName: 'A', bio: '', avatarUrl: ''),
            spots: [
              Spot(
                id: name,
                type: 'activity',
                title: name,
                description: '',
                images: const [],
                lat: 1,
                lng: 2,
                address: '',
                avgMinutes: 10,
                avgCostThb: 0,
                tags: tags,
              ),
            ],
            itineraries: const [],
          );
      final picked = choosePopularStory(
        [story('Jaipur', ['Heritage']), story('Goa', ['Beaches'])],
        ['Beaches'],
      );
      expect(picked?.destination.name, 'Goa');
    });
  });

  group('preferences sync', () {
    test('profile hobbies are saved, and a missing remote table stays local', () async {
      final patches = <Map<String, dynamic>>[];
      final repo = OnboardingPreferencesRepository(
        updateProfile: (patch) async => patches.add(patch),
        lookupUserId: () async => 'user-1',
        writeRemotePreferences: (_) async => throw StateError('relation traveler_preferences does not exist'),
      );
      final result = await repo.sync(
        answers: const OnboardingAnswers(interests: ['Food'], homeAirport: 'BLR', pace: Pace.slow),
        status: OnboardingStatus.completed,
      );
      expect(result.profileSaved, isTrue);
      expect(result.remoteSaved, isFalse);
      expect(patches.single['hobbies'], ['Food']);
      expect(patches.single['homeAirport'], 'BLR');
    });

    test('trip payload keeps the old fields and adds the budget columns', () {
      final payload = tripDetailPayload(
        OnboardingAnswers(
          companions: Companion.partner,
          budgetSource: BudgetSource.preset,
          budgetBand: BudgetBand.comfort,
          budgetTotalInr: 20000,
          pace: Pace.balanced,
          homeAirport: 'BLR',
          datePrecision: DatePrecision.flexible,
        ),
      );
      expect(payload.core['days'], 4);
      expect(payload.core['origin'], 'Bengaluru');
      expect(payload.core.containsKey('budgetTotalInr'), isFalse);
      expect(payload.extended['budgetTotalInr'], 20000);
      expect(payload.extended['budgetIncludesTravel'], isTrue);
      expect(payload.extended['budgetCurrency'], 'INR');
      expect(payload.extended['budgetSource'], 'preset');
      expect(payload.extended['budgetBand'], 'comfort');
      expect(payload.extended['companions'], 'partner');
      expect(payload.extended['pace'], 'balanced');
    });
  });

  group('analytics', () {
    test('events are stored on the device under the install id', () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final analytics = LocalOnboardingAnalytics(storage);
      await analytics.track(
        OnboardingEvent(
          name: OnboardingEvents.stepViewed,
          step: 'destination',
          installId: 'install-1',
          entry: 'organic',
          at: DateTime.utc(2026, 12, 10),
          props: const {'step_index': 0},
        ),
      );
      final saved = await analytics.readLocal();
      expect(saved.single.name, OnboardingEvents.stepViewed);
      expect(saved.single.installId, 'install-1');
      expect(saved.single.props['step_index'], 0);
    });
  });

  testWidgets('the quiz shows a question, then Skip moves to the next one', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          onboardingDestinationsProvider.overrideWith((ref) async => const [
                DestinationChoice(name: 'Goa', country: 'IN', lat: 15.4, lng: 73.8),
              ]),
          openCountriesProvider.overrideWith((ref) async => []),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const QuizScreen(tweak: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("Where's your next trip?"), findsOneWidget);
    expect(find.text('Goa'), findsOneWidget);
    expect(find.text('1/6'), findsOneWidget);

    await tester.tap(find.text('Skip for now'));
    await tester.pumpAndSettle();

    expect(find.text('When are you going?'), findsOneWidget);
    expect(find.text('2/6'), findsOneWidget);
  });
}
