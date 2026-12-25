import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/features/onboarding/onboarding_kit.dart';
import 'package:travelhues_mapp/shared/models/person.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('countries visited: the search is empty again after each pick', (
    tester,
  ) async {
    List<String>? picked;
    CountryItem c(String code, String name) =>
        CountryItem.fromJson({'code': code, 'name': name, 'enabled': true});
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await showCountrySheet(
              context,
              countries: [
                c('TH', 'Thailand'),
                c('NP', 'Nepal'),
                c('JP', 'Japan'),
              ],
              selected: {'JP'},
              multi: true,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    String typed() =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;

    await tester.enterText(find.byType(TextField), 'nep');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Thailand'), findsNothing);
    await tester.tap(find.widgetWithText(ListTile, 'Nepal'));
    await tester.pumpAndSettle();
    expect(typed(), isEmpty);
    expect(find.widgetWithText(ListTile, 'Thailand'), findsOneWidget);
    // Seen above the list, and taken out from there.
    expect(find.widgetWithText(InputChip, 'Nepal'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.widgetWithText(InputChip, 'Japan'),
        matching: find.byIcon(Icons.close_rounded),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done (1)'));
    await tester.pumpAndSettle();
    expect(picked, ['NP']);
  });
}
