import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/travel_scenes.dart';
import 'package:travelhues_mapp/features/planner/writing_page.dart';

const _three = Answers(
  destination: 'Korea',
  more: ['Hong Kong', 'Macao'],
  areas: [
    TripArea(name: 'Seoul', country: 'Korea'),
    TripArea(name: 'Busan', country: 'Korea'),
    TripArea(name: 'Seoul', country: 'Korea'),
    TripArea(name: 'Hong Kong', country: 'Hong Kong'),
    TripArea(name: 'Macao', country: 'Macao'),
  ],
  getting: Getting(from: 'Bengaluru'),
);

Future<void> _show(
  WidgetTester tester, {
  Answers answers = _three,
  Size size = const Size(360, 780),
  double words = 1,
  bool still = false,
  String change = '',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(words),
          disableAnimations: still,
        ),
        child: WritingPage(answers: answers, change: change),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
}

/// The one line to read that is on screen.
String _line(WidgetTester tester) =>
    playfulLines(_three)
        .map((l) => l.text)
        .singleWhere((t) => find.text(t).evaluate().isNotEmpty);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('the words change, and it is honest about a long wait', (
    tester,
  ) async {
    await _show(tester);
    expect(find.text('Planning Korea, Hong Kong and Macao'), findsOneWidget);
    expect(find.text('Reading what you want from the trip'), findsOneWidget);
    final first = _line(tester);
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Putting the places in order'), findsOneWidget);
    expect(_line(tester), isNot(first));
    await tester.pump(const Duration(seconds: 60));
    expect(
      find.text('Still going. It can take up to a minute'),
      findsOneWidget,
    );
  });

  test('the jokes fit how they travel', () {
    Answers by(String mode) => Answers(
      destination: 'India',
      getting: Getting(from: 'Bengaluru', mode: mode),
    );
    const jet = 'Getting your jet ready';
    List<String> said(Answers a, {bool changing = false}) => [
      for (final l in playfulLines(a, changing: changing)) l.text,
    ];
    expect(said(by('')), contains(jet));
    expect(said(by('Flight')), contains(jet));
    for (final mode in ['Drive', 'Taxi', 'Bus', 'Train']) {
      expect(said(by(mode)), isNot(contains(jet)), reason: mode);
      expect(said(by(mode)), contains('Packing your luggage'));
    }
    expect(
      said(by('Flight'), changing: true),
      contains('Unpacking and packing again'),
    );
    expect(said(by('Flight'), changing: true), isNot(contains(jet)));
  });

  testWidgets('it fits small phones and very large words', (tester) async {
    for (final (size, words) in const [
      (Size(320, 568), 1.0),
      (Size(320, 568), 2.0),
      (Size(360, 780), 2.0),
      (Size(780, 360), 1.0),
      (Size(820, 1180), 1.3),
    ]) {
      await _show(tester, size: size, words: words, change: 'More food stops');
      await tester.pump(const Duration(seconds: 9));
      expect(tester.takeException(), isNull, reason: '$size at $words');
    }
  });

  testWidgets('nothing moves when the phone asks for less motion', (
    tester,
  ) async {
    await _show(tester, still: true);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.transientCallbackCount, 0);
    final first = _line(tester);
    await tester.pump(const Duration(seconds: 8));
    expect(_line(tester), isNot(first));
  });

  testWidgets('every line has a picture that draws from start to end', (
    tester,
  ) async {
    expect(
      {
        for (final mode in ['Flight', 'Drive', 'Train'])
          for (final l in playfulLines(
            Answers(
              destination: 'India',
              getting: Getting(mode: mode),
            ),
          ))
            l.scene,
        for (final l in playfulLines(_three, changing: true)) l.scene,
      },
      TravelScene.values.toSet(),
      reason: 'a picture nobody ever sees',
    );
    tester.view.physicalSize = const Size(800, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: ColoredBox(
          color: const Color(0xFF0F191E),
          child: GridView.count(
            crossAxisCount: 5,
            children: [for (final s in TravelScene.values) TravelPicture(s)],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1000));
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(milliseconds: 2000));
    expect(tester.takeException(), isNull);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
