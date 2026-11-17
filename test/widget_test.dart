import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:travelhues_mapp/app.dart';

void main() {
  testWidgets('Travelhues app builds', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: TravelhuesApp()));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(TravelhuesApp), findsOneWidget);
  });
}
