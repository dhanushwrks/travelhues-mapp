import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:travelhues_mapp/core/contrast.dart';
import 'package:travelhues_mapp/core/router.dart';
import 'package:travelhues_mapp/core/theme.dart';
import 'package:travelhues_mapp/data/mock/prototype_catalog.dart';
import 'package:travelhues_mapp/data/mock/prototype_models.dart';
import 'package:travelhues_mapp/features/prototype/explore_screen.dart';
import 'package:travelhues_mapp/features/prototype/hues_screen.dart';
import 'package:travelhues_mapp/features/prototype/profile_screen.dart';
import 'package:travelhues_mapp/features/prototype/saved_screen.dart';
import 'package:travelhues_mapp/features/prototype/trip_detail_screen.dart';
import 'package:travelhues_mapp/features/trips/inbox_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('token contrast', () {
    void expectAtLeast(Color foreground, Color background, double minimum) {
      final ratio = contrastRatio(foreground, background);
      expect(
        ratio,
        greaterThanOrEqualTo(minimum),
        reason: '${foreground.toARGB32().toRadixString(16)} on ${background.toARGB32().toRadixString(16)} is ${ratio.toStringAsFixed(2)}',
      );
    }

    test('body text is at least 4.5:1 and control borders at least 3:1', () {
      const text = 4.5;
      const border = 3.0;
      expectAtLeast(ThColors.foreground, ThColors.background, text);
      expectAtLeast(ThColors.foreground, ThColors.card, text);
      expectAtLeast(ThColors.muted, ThColors.background, text);
      expectAtLeast(ThColors.muted, ThColors.card, text);
      expectAtLeast(ThColors.primaryText, ThColors.card, text);
      expectAtLeast(ThColors.primaryText, ThColors.white, text);
      expectAtLeast(ThColors.onPrimary, ThColors.primary, text);
      expectAtLeast(ThColors.error, ThColors.errorBackground, text);
      expectAtLeast(ThColors.error, ThColors.card, text);
      expectAtLeast(ThColors.success, ThColors.successBackground, text);
      expectAtLeast(ThColors.success, ThColors.card, text);
      expectAtLeast(ThColors.warning, ThColors.warningBackground, text);
      expectAtLeast(ThColors.warning, ThColors.card, text);
      expectAtLeast(ThColors.border, ThColors.card, border);
      expectAtLeast(ThColors.border, ThColors.white, border);
      expect(ThSemantic.light.primaryText, ThColors.primaryText);
      expect(ThSemantic.light.error, ThColors.error);
    });
  });

  group('mock trip edits', () {
    test('a 9-day trip is not capped at a week', () {
      final days = const MockPrototypeCatalog().japanTrip();
      expect(days, hasLength(9));
      expect(inboxDayCount(days.length), 9);
      expect(inboxDayCount(0), 14);
      expect(inboxDayCount(3), 3);
    });

    test('approving a canned reply edits the days and undo restores them', () {
      final days = const MockPrototypeCatalog().japanTrip();
      final proposal = proposalsFor('make day 2 more relaxed', days).single;
      final next = proposal.apply(days);
      final day2 = next[1].items.map((item) => item.id);
      final day3 = next[2].items.map((item) => item.id);
      expect(day2.contains('a1'), isFalse);
      expect(day3.contains('a1'), isTrue);
      expect(days[1].items.map((item) => item.id).contains('a1'), isTrue);
    });
  });

  testWidgets('the shell shows all five labels and switches tabs', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (_, _, shell) => RoleNavShell(navigationShell: shell),
          branches: [
            for (final path in ['/', '/saved', '/plans', '/hues', '/account'])
              StatefulShellBranch(
                routes: [
                  GoRoute(path: path, builder: (_, _) => Text('screen $path')),
                ],
              ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.5), disableAnimations: true),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Explore'), findsWidgets);
    expect(find.text('Saved'), findsOneWidget);
    expect(find.text('Trips'), findsOneWidget);
    expect(find.text('Hues'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();
    expect(find.text('screen /saved'), findsOneWidget);

    await tester.tap(find.text('Trips'));
    await tester.pumpAndSettle();
    expect(find.text('screen /plans'), findsOneWidget);
  });

  testWidgets('explore lists creators and a paid itinerary can be opened', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: PrototypeExploreScreen())));
    await tester.pump();
    expect(find.text('Meera Rao'), findsOneWidget);
    expect(find.text('10 days of Japan by rail'), findsOneWidget);
    expect(find.textContaining('499'), findsWidgets);

    await tester.ensureVisible(find.text('10 days of Japan by rail'));
    await tester.tap(find.text('10 days of Japan by rail'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Unlock'), findsWidgets);
  });

  testWidgets('the fourth reel opens the upgrade prompt', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: PrototypeSavedScreen())));
    await tester.pump();
    expect(find.text('3 of 3 free reels left'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Share a reel (simulate)'));
      await tester.pump();
    }
    expect(find.text('0 of 3 free reels left'), findsOneWidget);
    await tester.tap(find.text('Share a reel (simulate)'));
    await tester.pumpAndSettle();
    expect(find.text("You've used your 3 free reels"), findsOneWidget);
  });

  testWidgets('hues and profile show the sample content', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: PrototypeHuesScreen())));
    await tester.pump();
    expect(find.text('Kyoto at 6 am'), findsOneWidget);

    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: PrototypeProfileScreen())));
    await tester.pump();
    expect(find.text('Passport country'), findsOneWidget);
    expect(find.text('India'), findsOneWidget);
  });

  testWidgets('the Japan trip approves an assistant edit and can undo it', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: PrototypeTripDetailScreen())));
    await tester.pump();
    expect(find.text('Approx. trip cost'), findsOneWidget);
    expect(find.text('Day 1'), findsWidgets);
    expect(find.text('Indian passport → Japan: visa needed'), findsOneWidget);

    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'relax the afternoon');
    await tester.tap(find.byTooltip('Ask'));
    await tester.pumpAndSettle();
    expect(find.text('Move teamLab Planets to Day 3'), findsOneWidget);
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    expect(find.text('Move teamLab Planets to Day 3'), findsWidgets);
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(find.text('Undone'), findsOneWidget);
  });
}
