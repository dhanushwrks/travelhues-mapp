import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/shared/hue/hue_pickers.dart';
import 'package:travelhues_mapp/shared/widgets/pill_nav.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> open(
    WidgetTester tester,
    Future<void> Function(BuildContext) show, {
    double text = 1,
  }) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => show(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('first and last day, and a second try starts over', (
    tester,
  ) async {
    DateTimeRange? got;
    await open(tester, text: 1.5, (context) async {
      got = await showHueDates(
        context,
        title: 'When?',
        first: DateTime(2027, 3, 5),
        last: DateTime(2028, 3, 5),
      );
    });
    expect(find.text('Pick the first day'), findsOneWidget);
    // Before the first date: nothing happens.
    await tester.tap(find.text('4').first);
    await tester.pumpAndSettle();
    expect(find.text('Pick the first day'), findsOneWidget);
    await tester.tap(find.text('16').first);
    await tester.pumpAndSettle();
    expect(find.text('Now pick the last day'), findsOneWidget);
    // Earlier than the first: it becomes the first.
    await tester.tap(find.text('12').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('18').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done, 7 days'));
    await tester.pumpAndSettle();
    expect(got!.start, DateTime(2027, 3, 12));
    expect(got!.end, DateTime(2027, 3, 18));
  });

  testWidgets('one date opens on its month and shows where the trip ends', (
    tester,
  ) async {
    DateTime? got;
    await open(tester, (context) async {
      got = await showHueDate(
        context,
        title: 'Day 1?',
        first: DateTime(2026, 12, 22),
        last: DateTime(2028, 12, 22),
        value: DateTime(2027, 9, 28),
        span: 7,
      );
    });
    expect(find.text('September 2027'), findsOneWidget);
    await tester.tap(find.text('Tue 28 Sep to Mon 4 Oct'));
    await tester.pumpAndSettle();
    expect(got, DateTime(2027, 9, 28));
  });

  testWidgets('a time by wheel and quick minutes, or no time', (tester) async {
    String? got;
    await open(tester, (context) async {
      got = await showHueTime(context, title: 'Departs', value: '18:10');
    });
    expect(find.text('6:10 in the evening'), findsOneWidget);
    await tester.tap(find.text(':45'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set 18:45'));
    await tester.pumpAndSettle();
    expect(got, '18:45');
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove the time'));
    await tester.pumpAndSettle();
    expect(got, '');
  });

  test('times the way people say them', () {
    expect(spokenTime(0, 0), 'Midnight');
    expect(spokenTime(0, 5), '12:05 at night');
    expect(spokenTime(12, 0), 'Noon');
    expect(spokenTime(12, 30), '12:30 in the afternoon');
    expect(spokenTime(21, 0), '9:00 at night');
  });

  testWidgets('the bar names every place and fits large text', (tester) async {
    final taps = <String>[];
    const items = [
      PillNavItem(label: 'Home', icon: Icons.home, selected: Icons.home),
      PillNavItem(label: 'Discover', icon: Icons.map, selected: Icons.map),
      PillNavItem(label: 'Trips', icon: Icons.luggage, selected: Icons.luggage),
      PillNavItem(label: 'Me', icon: Icons.person, selected: Icons.person),
    ];
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: MaterialApp(
          home: Scaffold(
            bottomNavigationBar: PillNav(
              items: items,
              index: 0,
              onSelected: (i) => taps.add(items[i].label),
              action: const PillNavItem(
                label: 'Plan',
                icon: Icons.add,
                selected: Icons.add,
              ),
              onAction: () => taps.add('Plan'),
            ),
          ),
        ),
      ),
    );
    for (final label in ['Trips', 'Me', 'Discover', 'Plan']) {
      await tester.tap(find.text(label));
    }
    await tester.tap(find.byIcon(Icons.add));
    // The top of the button, above the bar itself.
    final bar = tester.getTopLeft(find.byType(PillNav));
    await tester.tapAt(Offset(160, bar.dy - 8));
    await tester.tapAt(Offset(60, bar.dy - 8));
    expect(taps, ['Trips', 'Me', 'Discover', 'Plan', 'Plan', 'Plan']);
  });
}
