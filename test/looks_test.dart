import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelhues_mapp/core/theme.dart';
import 'package:travelhues_mapp/features/account/looks_card.dart';
import 'package:travelhues_mapp/shared/hue/hue_kit.dart';
import 'package:travelhues_mapp/shared/hue/hue_looks.dart';

class _Store implements LooksStore {
  final written = <Looks>[];
  @override
  Future<Looks> read() async => Looks.auto;
  @override
  Future<void> write(Looks looks) async => written.add(looks);
}

/// Never built again by its parent, like most parts of a page.
class _Fixed extends StatelessWidget {
  const _Fixed();
  @override
  Widget build(BuildContext context) =>
      ColoredBox(key: const Key('fixed'), color: Hue.ground);
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

void main() {
  tearDown(() => Hue.dark = false);

  Future<_Store> open(WidgetTester tester, {Looks saved = Looks.auto}) async {
    final store = _Store();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          looksStoreProvider.overrideWithValue(store),
          savedLooksProvider.overrideWithValue(saved),
        ],
        child: HueLooks(
          builder: (_) => MaterialApp(
            theme: buildTravelhuesTheme(),
            themeAnimationDuration: Duration.zero,
            home: const Scaffold(
              body: Column(
                children: [
                  LooksCard(),
                  LooksButton(),
                  TextField(),
                  SizedBox(height: 20, width: 20, child: _Fixed()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return store;
  }

  Color fixed(WidgetTester tester) =>
      tester.widget<ColoredBox>(find.byKey(const Key('fixed'))).color;
  Brightness theme(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(LooksCard))).brightness;

  testWidgets('Dark changes the whole page at once, keeps what was typed and '
      'is remembered', (tester) async {
    final store = await open(tester);
    await tester.enterText(find.byType(TextField), 'Krabi');
    final light = fixed(tester);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(theme(tester), Brightness.dark);
    expect(fixed(tester), isNot(light));
    expect(find.text('Krabi'), findsOneWidget);
    expect(find.text('Always dark'), findsOneWidget);
    expect(store.written, [Looks.dark]);

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(theme(tester), Brightness.light);
    expect(fixed(tester), light);
    expect(store.written, [Looks.dark, Looks.light]);
  });

  testWidgets('Auto follows the phone, also while the app is open', (
    tester,
  ) async {
    final phone = tester.platformDispatcher;
    addTearDown(phone.clearPlatformBrightnessTestValue);
    phone.platformBrightnessTestValue = Brightness.dark;
    await open(tester);
    expect(theme(tester), Brightness.dark);

    phone.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(theme(tester), Brightness.light);

    await tester.tap(find.text('Light'));
    phone.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(theme(tester), Brightness.light);
  });

  testWidgets('the icon on Me switches in one tap, without a message', (
    tester,
  ) async {
    final store = await open(tester);
    await tester.tap(find.bySemanticsLabel('Switch to dark'));
    await tester.pumpAndSettle();
    expect(theme(tester), Brightness.dark);
    expect(find.text('Always dark'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Switch to light'));
    await tester.pumpAndSettle();
    expect(theme(tester), Brightness.light);
    expect(find.byType(SnackBar), findsNothing);
    await tester.tap(find.text('Auto'));
    await tester.pumpAndSettle();
    expect(find.text('Light or dark, as your phone is set'), findsOneWidget);
    expect(store.written, [Looks.dark, Looks.light, Looks.auto]);
  });

  testWidgets('A saved choice is there from the first frame', (tester) async {
    await open(tester, saved: Looks.dark);
    expect(theme(tester), Brightness.dark);
    expect(find.text('Always dark'), findsOneWidget);
  });

  for (final dark in [false, true]) {
    test('Words are easy to read, ${dark ? 'dark' : 'light'}', () {
      Hue.dark = dark;
      final grounds = {'ground': Hue.ground, 'card': Hue.white};
      final words = {
        'ink': Hue.ink,
        'ink2': Hue.ink2,
        'muted': Hue.muted,
        'link': Hue.link,
        'green': Hue.green,
        'rust': Hue.rust,
        'orange': Hue.orange,
        'warn': Hue.warn,
        'clay': Hue.clay,
      };
      void good(String what, Color a, Color b) =>
          expect(_contrast(a, b), greaterThanOrEqualTo(4.5), reason: what);
      for (final g in grounds.entries) {
        for (final w in words.entries) {
          good('${w.key} on ${g.key}', w.value, g.value);
        }
      }
      good('green on mint', Hue.green, Hue.mint);
      good('rust on blush', Hue.rust, Hue.blush);
      // The website's own pair in the light: 4.2, for larger words.
      expect(_contrast(Hue.link, Hue.brandSoft), greaterThanOrEqualTo(4));
      good('ink on sand', Hue.ink, Hue.sand);
      good('muted on sand', Hue.muted, Hue.sand);
      good('ink on lifted', Hue.ink, Hue.lifted);
      for (final fill in [
        Hue.panel,
        Hue.leaf,
        Hue.done,
        Hue.brick,
        Hue.amber,
        Hue.earth,
        Hue.terracotta,
        Hue.slate,
        Hue.brand,
      ]) {
        good('white on $fill', Colors.white, fill);
      }
    });
  }
}
