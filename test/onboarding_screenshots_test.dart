import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:travelhues_mapp/core/theme.dart';
import 'package:travelhues_mapp/features/intro/intro_screen.dart';
import 'package:travelhues_mapp/features/onboarding/quiz/draft_loader.dart';
import 'package:travelhues_mapp/features/onboarding/quiz/draft_plan.dart';
import 'package:travelhues_mapp/features/onboarding/quiz/draft_screen.dart';
import 'package:travelhues_mapp/features/onboarding/quiz/onboarding_models.dart';
import 'package:travelhues_mapp/features/onboarding/quiz/quiz_screen.dart';
import 'package:travelhues_mapp/features/studio/studio_providers.dart';
import 'package:travelhues_mapp/shared/models/itinerary.dart';
import 'package:travelhues_mapp/shared/models/story.dart';

void main() {
  testWidgets('captures the welcome, each quiz step, and the draft plan', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final shot = GlobalKey();
    final answers = OnboardingAnswers(
      destinationName: 'Goa',
      destinationCountry: 'IN',
      interests: const ['Beaches', 'Food'],
      companions: Companion.partner,
      pace: Pace.balanced,
      datePrecision: DatePrecision.flexible,
    );
    final draft = buildDraftPlan(
      answers: answers,
      detail: ItineraryDetail(
        slug: 'goa',
        title: 'A beach week',
        summary: '',
        coverUrl: '',
        days: [
          PlanDay(title: 'Day 1', blocks: const [SpotBlock(spotId: 'a', body: '')]),
          PlanDay(title: 'Day 2', blocks: const [SpotBlock(spotId: 'b', body: '')]),
        ],
      ),
      spots: const [
        Spot(
          id: 'a',
          type: 'activity',
          title: 'Palolem beach',
          description: 'A long beach morning',
          images: [],
          lat: 0,
          lng: 0,
          address: '',
          avgMinutes: 90,
          avgCostThb: 0,
          tags: ['Beaches'],
        ),
        Spot(
          id: 'b',
          type: 'activity',
          title: 'Fish thali',
          description: 'Lunch',
          images: [],
          lat: 0,
          lng: 0,
          address: '',
          avgMinutes: 60,
          avgCostThb: 400,
          tags: ['Food'],
        ),
      ],
    );

    final router = GoRouter(
      initialLocation: '/intro',
      routes: [
        GoRoute(path: '/intro', builder: (_, _) => const IntroScreen()),
        GoRoute(
          path: '/onboarding',
          builder: (_, state) => QuizScreen(tweak: state.uri.queryParameters['tweak'] == '1'),
          routes: [
            GoRoute(path: 'plan', builder: (_, _) => const DraftPlanScreen()),
          ],
        ),
        GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('home'))),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          onboardingDestinationsProvider.overrideWith(
            (ref) async => const [
              DestinationChoice(name: 'Goa', country: 'IN', lat: 15.4, lng: 73.8),
              DestinationChoice(name: 'Jaipur', country: 'IN', lat: 26.9, lng: 75.8),
            ],
          ),
          openCountriesProvider.overrideWith((ref) async => []),
          draftPlanProvider.overrideWith((ref) async => draft),
        ],
        child: MaterialApp.router(
          theme: buildTravelhuesTheme(),
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: RepaintBoundary(key: shot, child: child ?? const SizedBox.shrink()),
          ),
        ),
      ),
    );

    Future<void> capture(String name) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final boundary = shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File('/opt/cursor/artifacts/onboarding-$name.png');
        try {
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
        } catch (_) {
          // Screenshot files are for the review. The assertions below still run.
        }
      });
    }

    await capture('welcome');
    await tester.tap(find.text('Plan my next trip'));
    await capture('where');
    await tester.tap(find.text('Goa'));
    await tester.tap(find.text('Continue'));
    await capture('when');
    await tester.tap(find.text('Flexible'));
    await tester.tap(find.text('Continue'));
    await capture('who');
    await tester.tap(find.text('Partner'));
    await tester.tap(find.text('Continue'));
    await capture('budget');
    expect(find.text('Under ₹10,000'), findsOneWidget);
    await tester.tap(find.text('Under ₹10,000'));
    await tester.tap(find.text('Continue'));
    await capture('love');
    await tester.tap(find.text('Beaches'));
    await tester.tap(find.text('Food'));
    await tester.tap(find.text('Continue'));
    await capture('pace');
    await tester.tap(find.text('Balanced'));
    await tester.tap(find.text('Bengaluru'));
    await tester.tap(find.text('See my plan'));
    await capture('draft');
    expect(find.text('Your 4-day Goa plan, built around beaches and food.'), findsOneWidget);
    expect(find.text('Save my trip'), findsOneWidget);
  });
}
