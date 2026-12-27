import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/theme.dart';
import 'package:travelhues_mapp/shared/hue/hue_kit.dart';

Widget _app(Widget home, {bool still = false}) => MaterialApp(
  theme: ThemeData(
    pageTransitionsTheme: buildTravelhuesTheme().pageTransitionsTheme,
  ),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: still),
    child: child!,
  ),
  home: home,
);

/// How strongly [text] shows, with every fade around it.
double _seen(WidgetTester tester, String text) => tester
    .widgetList<FadeTransition>(
      find.ancestor(of: find.text(text), matching: find.byType(FadeTransition)),
    )
    .fold(1, (all, f) => all * f.opacity.value);

Future<void> _tick(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 40));
}

void main() {
  setUp(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('what was loading fades in, the rest stays as it is', (
    tester,
  ) async {
    Widget page(bool loaded) => _app(
      HuePage(
        title: 'Trips',
        children: [
          const Text('Always here'),
          if (loaded) const Text('Arrived') else const HueLoading(),
          if (loaded) const Text('Arrived too'),
        ],
      ),
    );
    await tester.pumpWidget(page(false));
    expect(_seen(tester, 'Always here'), 1);
    await tester.pumpWidget(page(true));
    await _tick(tester);
    expect(_seen(tester, 'Always here'), 1);
    expect(_seen(tester, 'Arrived'), inExclusiveRange(0, 1));
    expect(_seen(tester, 'Arrived too'), inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(_seen(tester, 'Arrived'), 1);
  });

  testWidgets(
    'a late named part fades in and does not disturb the ones below',
    (tester) async {
      Widget page(bool late) => _app(
        HuePage(
          title: 'Home',
          children: [
            if (late) const Text('Late', key: ValueKey('late')),
            const TextField(key: ValueKey('field')),
            const Text('Below', key: ValueKey('below')),
          ],
        ),
      );
      await tester.pumpWidget(page(false));
      await tester.enterText(find.byType(TextField), 'kept');
      await tester.pumpWidget(page(true));
      await _tick(tester);
      expect(_seen(tester, 'Late'), lessThan(1));
      expect(_seen(tester, 'Below'), 1);
      expect(find.text('kept'), findsOneWidget);
    },
  );

  testWidgets('scrolling back to a part plays nothing', (tester) async {
    await tester.pumpWidget(
      _app(
        HuePage(
          title: 'Long',
          children: [
            const Text('Top', key: ValueKey('top')),
            for (var i = 0; i < 6; i++) SizedBox(height: 500, key: ValueKey(i)),
          ],
        ),
      ),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -2500));
    await tester.pumpAndSettle();
    expect(find.text('Top'), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, 2600));
    await tester.pump();
    expect(_seen(tester, 'Top'), 1);
  });

  testWidgets('a tab slides its thumb and fades only what is under it', (
    tester,
  ) async {
    var tab = 'One';
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (_, setState) => HuePage(
            title: 'Tabs',
            tab: tab,
            children: [
              const Text('Above'),
              HueSegment(
                options: const ['One', 'Two'],
                value: tab,
                onChanged: (v) => setState(() => tab = v),
              ),
              Text('$tab is open'),
            ],
          ),
        ),
      ),
    );
    final align = find.byType(AnimatedAlign);
    expect(
      tester.widget<AnimatedAlign>(align).alignment,
      const Alignment(-1, 0),
    );
    await tester.tap(find.text('Two'));
    await _tick(tester);
    expect(
      tester.widget<AnimatedAlign>(align).alignment,
      const Alignment(1, 0),
    );
    expect(_seen(tester, 'Two is open'), lessThan(1));
    expect(_seen(tester, 'Above'), 1);
    await tester.pumpAndSettle();
    expect(_seen(tester, 'Two is open'), 1);
  });

  testWidgets('pages fade in, and back out again', (tester) async {
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Next')),
              ),
            ),
            child: const Text('Go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Go'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(_seen(tester, 'Next'), inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(_seen(tester, 'Next'), 1);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.text('Next'), findsNothing);
  });

  testWidgets('a row that is taken out folds away, and a new one folds open', (
    tester,
  ) async {
    Widget page(List<String> names, {bool still = false}) => _app(
      still: still,
      Scaffold(
        body: HueRows(
          children: [
            for (final n in names)
              SizedBox(key: ValueKey(n), height: 50, child: Text(n)),
          ],
        ),
      ),
    );
    double top(String name) => tester.getTopLeft(find.text(name)).dy;

    await tester.pumpWidget(page(['a', 'b', 'c']));
    expect(top('c'), 100);
    await tester.pumpWidget(page(['a', 'c']));
    await _tick(tester);
    expect(top('c'), inExclusiveRange(50, 100));
    await tester.pumpAndSettle();
    expect(find.text('b'), findsNothing);
    expect(top('c'), 50);

    await tester.pumpWidget(page(['a', 'd', 'c']));
    await _tick(tester);
    expect(top('c'), inExclusiveRange(50, 100));
    await tester.pumpAndSettle();
    expect([top('d'), top('c')], [50, 100]);

    // Put back before it is gone.
    await tester.pumpWidget(page(['a', 'c']));
    await _tick(tester);
    await tester.pumpWidget(page(['a', 'd', 'c']));
    await tester.pumpAndSettle();
    expect([top('d'), top('c')], [50, 100]);

    await tester.pumpWidget(page(['a', 'd', 'c'], still: true));
    await tester.pumpWidget(page(['a', 'c'], still: true));
    await tester.pump();
    expect(top('c'), 50);
    await tester.pump();
    expect(find.text('d'), findsNothing);
  });

  testWidgets('the buttons at the bottom rise in and sink away', (
    tester,
  ) async {
    var taps = 0;
    Widget page(bool ready) => _app(
      HuePage(
        title: 'Reel',
        footer: ready ? HueButton('Save', onPressed: () => taps++) : null,
        children: const [Text('Places')],
      ),
    );
    await tester.pumpWidget(page(false));
    expect(find.text('Save'), findsNothing);
    await tester.pumpWidget(page(true));
    await _tick(tester);
    expect(_seen(tester, 'Save'), lessThan(1));
    await tester.pumpAndSettle();
    expect(_seen(tester, 'Save'), 1);
    await tester.tap(find.text('Save'));
    expect(taps, 1);
    await tester.pumpWidget(page(false));
    await _tick(tester);
    await tester.tap(find.text('Save'), warnIfMissed: false);
    expect(taps, 1);
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsNothing);
  });

  testWidgets('a page without buttons at the bottom shows no shadow there', (
    tester,
  ) async {
    Widget page(bool ready) => _app(
      HuePage(
        title: 'Edit',
        footer: ready ? HueButton('Save', onPressed: () {}) : null,
        children: const [Text('Form')],
      ),
    );
    double shadow() {
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byKey(const Key('page-foot')),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      return (box.decoration as BoxDecoration).boxShadow!.single.color.a;
    }

    await tester.pumpWidget(page(false));
    expect(shadow(), 0);
    await tester.pumpWidget(page(true));
    await tester.pumpAndSettle();
    expect(shadow(), greaterThan(0));
    await tester.pumpWidget(page(false));
    await tester.pumpAndSettle();
    expect(shadow(), 0);
  });

  testWidgets('with less motion everything is there at once', (tester) async {
    Widget page(bool loaded) => _app(
      still: true,
      HuePage(
        title: 'Trips',
        children: [
          if (loaded) const Text('Arrived') else const HueLoading(),
          HueChip('Beach', selected: loaded, onTap: () {}),
          HueTick(done: loaded, color: Hue.green, offColor: Hue.faint),
        ],
      ),
    );
    await tester.pumpWidget(page(false));
    // Nothing breathes, so there is nothing to wait for.
    await tester.pumpAndSettle();
    await tester.pumpWidget(page(true));
    await tester.pump();
    expect(_seen(tester, 'Arrived'), 1);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(find.byIcon(Icons.circle_outlined), findsNothing);
  });

  testWidgets('a held button shrinks a little, and lets go when scrolled', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        HuePage(
          title: 'Press',
          children: [HueButton('Save', onPressed: () {})],
        ),
      ),
    );
    double scale() => tester
        .widget<AnimatedScale>(
          find
              .ancestor(
                of: find.text('Save'),
                matching: find.byType(AnimatedScale),
              )
              .first,
        )
        .scale;
    final finger = await tester.startGesture(
      tester.getCenter(find.text('Save')),
    );
    await tester.pump();
    expect(scale(), lessThan(1));
    await finger.moveBy(const Offset(0, -40));
    await tester.pump();
    expect(scale(), 1);
    await finger.up();
    await tester.pumpAndSettle();
  });
}
