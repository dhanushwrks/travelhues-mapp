import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelhues_mapp/features/studio/plan_form_screen.dart';
import 'package:travelhues_mapp/features/studio/studio_providers.dart';
import 'package:travelhues_mapp/shared/models/story.dart';

void main() {
  group('settleCommutesAfterReorder', () {
    test('a stop that becomes first loses its leg', () {
      final a = PlanBlockDraft.stop('a');
      final b = PlanBlockDraft.stop('b', commute: {'mode': 'cab', 'minutes': 20});
      final before = [a, b];
      final after = [b, a];
      settleCommutesAfterReorder(before, after);
      expect(b.commute, isNull);
    });

    test('a stop with a new previous stop keeps mode, cost and notes but not time', () {
      final a = PlanBlockDraft.stop('a');
      final b = PlanBlockDraft.stop('b');
      final c = PlanBlockDraft.stop('c', commute: {
        'mode': 'walk',
        'minutes': 12,
        'mapsMinutes': 12,
        'costThb': 50,
        'notes': 'Take the river path',
        'minutesSource': 'maps',
      });
      final stale = settleCommutesAfterReorder([a, b, c], [b, a, c]);
      expect(c.commute, {'mode': 'walk', 'notes': 'Take the river path', 'costThb': 50});
      expect(stale, contains(c));
    });

    test('a note between stops does not change the previous stop', () {
      final a = PlanBlockDraft.stop('a');
      final note = PlanBlockDraft.note('Lunch break by the beach');
      final b = PlanBlockDraft.stop('b', commute: {'mode': 'cab', 'minutes': 20});
      final stale = settleCommutesAfterReorder([a, b, note], [a, note, b]);
      expect(stale, isEmpty);
      expect(b.commute?['minutes'], 20);
    });

    test('flights are left alone', () {
      final a = PlanBlockDraft.stop('a');
      final b = PlanBlockDraft.stop('b');
      final c = PlanBlockDraft.stop('c', commute: {'mode': 'flight', 'minutes': 90});
      final stale = settleCommutesAfterReorder([a, b, c], [b, a, c]);
      expect(stale, isEmpty);
      expect(c.commute?['minutes'], 90);
    });
  });

  test('priorStopId skips notes', () {
    final blocks = [PlanBlockDraft.stop('a'), PlanBlockDraft.note('A short break'), PlanBlockDraft.stop('b')];
    expect(priorStopId(blocks, 0), isNull);
    expect(priorStopId(blocks, 2), 'a');
  });

  test('removing a day shifts reservations onto the days left', () {
    final next = shiftReservationsAfterRemovingDay([
      {'title': 'Villa', 'fromDay': 0, 'toDay': 3},
      {'title': 'Scooter', 'fromDay': 2, 'toDay': 2},
      {'title': 'Flight', 'fromDay': 3, 'toDay': 3},
    ], 1, 3);
    expect(next[0], containsPair('toDay', 2));
    expect(next[1], allOf(containsPair('fromDay', 1), containsPair('toDay', 1)));
    expect(next[2], allOf(containsPair('fromDay', 2), containsPair('toDay', 2)));
  });

  test('commuteSummary reads like the web chip', () {
    expect(
      commuteSummary({'mode': 'cab', 'minutes': 25, 'costThb': 200, 'mapsDistanceM': 3400, 'minutesSource': 'maps'}),
      contains('Cab'),
    );
    expect(commuteSummary({'mode': 'cab', 'mapsDistanceM': 3400, 'minutesSource': 'maps'}), contains('3.4 km'));
    expect(commuteSummary({'mode': 'walk', 'mapsDistanceM': 400, 'minutesSource': 'maps'}), contains('400 m'));
  });

  group('the itinerary builder', () {
    final story = Story.fromJson({
      'slug': 'bali-trip',
      'title': 'Bali trip',
      'spots': [
        {'id': 's1', 'title': 'Tegallalang rice terraces', 'type': 'activity', 'lat': -8.43, 'lng': 115.28},
        {'id': 's2', 'title': 'Ubud market', 'type': 'shopping', 'lat': -8.50, 'lng': 115.26},
      ],
    });

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [myStoryProvider('bali-trip').overrideWithValue(AsyncValue.data(story))],
        child: const MaterialApp(
          home: PlanFormScreen(storySlug: 'bali-trip', trip: true, initialDays: 3),
        ),
      ));
      await tester.pump();
    }

    testWidgets('starts with the trip name and one tab for each trip day', (tester) async {
      await open(tester);
      expect(find.text('New itinerary'), findsOneWidget);
      expect(find.text('Bali trip'), findsOneWidget);
      expect(find.text('Day 1'), findsOneWidget);
      expect(find.text('Day 3'), findsOneWidget);
      expect(find.text('Nothing on this day yet. Add a find or a note.'), findsOneWidget);
    });

    testWidgets('asks for the same things as the web form before saving', (tester) async {
      await open(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Create'));
      await tester.pump();
      expect(find.text('About needs at least a sentence'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'About it'), 'Three slow days around Ubud for first timers.');
      await tester.tap(find.widgetWithText(FilledButton, 'Create'));
      await tester.pump();
      expect(find.text('Day 1 needs a title'), findsOneWidget);
    });

    testWidgets('adds a note to the day', (tester) async {
      await open(tester);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Text'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Short');
      await tester.tap(find.text('Add note'));
      await tester.pump();
      expect(find.text('Write a bit more for the note'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, 'Start early to beat the crowds');
      await tester.tap(find.text('Add note'));
      await tester.pumpAndSettle();
      expect(find.text('Start early to beat the crowds'), findsOneWidget);
      expect(find.text('TEXT'), findsOneWidget);
    });

    testWidgets('adds a spot from the story finds', (tester) async {
      await open(tester);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Add a spot'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ubud market'));
      await tester.pumpAndSettle();
      expect(find.text('FIND'), findsWidgets);
      expect(find.text('Ubud market'), findsOneWidget);
    });
  });
}
