import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/features/planner/journey_pass.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/shared/hue/hue_kit.dart';

Widget _app(Widget child, {bool still = false, double scale = 1}) =>
    MaterialApp(
      builder: (context, page) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: still,
          textScaler: TextScaler.linear(scale),
        ),
        child: page!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: child,
        ),
      ),
    );

PlanItem _journey(Map<String, dynamic> more) => PlanItem.fromJson({
  'id': 'i1',
  'day': 1,
  'time': '06:40',
  'kind': 'Flight',
  'title': 'BLR to HAN',
  'booking': 'attached',
  ...more,
});

void _narrow(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('a journey knows its ends from the booking, or from its title', () {
    expect(
      journeyEnds(
        _journey({
          'title': 'Morning flight',
          'details': {'from': 'BLR', 'to': 'BKK'},
        }),
      ),
      (from: 'BLR', to: 'BKK'),
    );
    expect(journeyEnds(_journey({})), (from: 'BLR', to: 'HAN'));
    expect(journeyEnds(_journey({'title': 'Bengaluru to Bangkok, 6E 1055'})), (
      from: 'Bengaluru',
      to: 'Bangkok',
    ));
    // Not a place to start from.
    expect(journeyEnds(_journey({'title': 'Flight to Hanoi'})), isNull);
    expect(journeyEnds(_journey({'title': 'Return to Delhi'})), isNull);
    expect(journeyEnds(_journey({'title': 'IndiGo'})), isNull);
    expect(journeyEnds(_journey({'kind': 'Stay'})), isNull);
  });

  testWidgets('a pass says when it lands the next day', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      _app(
        JourneyPass(
          item: _journey({
            'time': '23:10',
            'details': {
              'from': 'BLR',
              'to': 'BKK',
              'carrier': '6E',
              'number': '6E 1055',
              'arrive': '04:25',
            },
          }),
          when: 'Sat 6 Mar',
          actions: const Text('code'),
          onTap: () => opened++,
        ),
      ),
    );
    // The airline is not said twice.
    expect(find.text('Flight 6E 1055'), findsOneWidget);
    expect(find.text('04:25, next day'), findsOneWidget);
    await tester.tap(find.text('BLR'));
    expect(opened, 1);
    await tester.tap(find.text('code'), warnIfMissed: false);
    expect(opened, 1);
  });

  testWidgets('a number typed into the title stays on the pass', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        JourneyPass(
          item: _journey({'title': 'Bengaluru to Jaipur, 6E 1055'}),
          actions: const SizedBox(),
        ),
      ),
    );
    expect(find.text('Flight 6E 1055'), findsOneWidget);
    expect(find.text('Jaipur'), findsOneWidget);
  });

  testWidgets('the new parts turn dark with the app', (tester) async {
    Hue.dark = true;
    addTearDown(() => Hue.dark = false);
    await tester.pumpWidget(
      _app(
        Column(
          children: [
            JourneyPass(item: _journey({}), actions: const SizedBox()),
            HueHoldButton('Hold to delete', onHeld: () {}),
          ],
        ),
        still: true,
      ),
    );
    final card = tester.widget<Material>(
      find
          .descendant(
            of: find.byType(HueTicket),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(card.color, Hue.white);
    expect(card.color!.computeLuminance(), lessThan(0.1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('long names and large text fit a small phone', (tester) async {
    _narrow(tester);
    await tester.pumpWidget(
      _app(
        scale: 1.6,
        Column(
          children: [
            JourneyPass(
              item: _journey({
                'title': 'Thiruvananthapuram to Kuala Lumpur, AK 12',
                'details': {'arrive': '04:25'},
              }),
              when: 'Sat 26 December',
              actions: const Icon(Icons.qr_code_2_rounded),
            ),
            const HueStats([
              ('128', 'days to go'),
              ('4', 'places'),
              ('11 of 14', 'booked'),
            ]),
            HueEmpty(
              title: 'No saved itineraries yet',
              sub: 'Save one and it lands here.',
              art: 'tea',
              action: 'Look around',
              onAction: () {},
            ),
            HueHoldButton('Hold to delete', onHeld: () {}),
            for (final h in [40.0, 56.0, 120.0, 150.0, 420.0])
              HueLoading(height: h),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });

  group('hold to delete', () {
    testWidgets('a tap or a short hold does nothing', (tester) async {
      var held = 0;
      await tester.pumpWidget(
        _app(HueHoldButton('Hold to delete', onHeld: () => held++)),
      );
      await tester.tap(find.text('Hold to delete'));
      await tester.pumpAndSettle();
      final finger = await tester.startGesture(
        tester.getCenter(find.text('Hold to delete')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await finger.up();
      await tester.pumpAndSettle();
      expect(held, 0);
    });

    testWidgets('sliding away stops it, staying does it once', (tester) async {
      var held = 0;
      await tester.pumpWidget(
        // The wait stays, also when the phone asks for less motion.
        _app(
          HueHoldButton('Hold to delete', onHeld: () => held++),
          still: true,
        ),
      );
      final at = tester.getCenter(find.text('Hold to delete'));
      final away = await tester.startGesture(at);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(held, 0);
      await away.moveBy(const Offset(0, 80));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      await away.up();
      expect(held, 0);

      final stay = await tester.startGesture(at);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump(const Duration(seconds: 2));
      await stay.up();
      await tester.pumpAndSettle();
      expect(held, 1);
    });

    testWidgets('a screen reader does it with its own tap', (tester) async {
      final reader = tester.ensureSemantics();
      var held = 0;
      await tester.pumpWidget(
        _app(HueHoldButton('Hold to delete', onHeld: () => held++)),
      );
      tester.semantics.tap(find.semantics.byLabel('Hold to delete'));
      await tester.pump();
      expect(held, 1);
      reader.dispose();
    });
  });

  testWidgets('a counter shows only the new number while it rolls', (
    tester,
  ) async {
    var nights = 2;
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (_, setState) => HueCounter(
            text: '$nights nights',
            onLess: null,
            onMore: () => setState(() => nights++),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('More'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('3 nights'), findsOneWidget);
    expect(find.text('2 nights'), findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('loading stands still with less motion', (tester) async {
    await tester.pumpWidget(_app(const HueLoading(), still: true));
    // Would time out if anything still moved.
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
  });
}
