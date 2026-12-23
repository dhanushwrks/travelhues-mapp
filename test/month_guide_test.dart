import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/features/planner/month_guide_models.dart';
import 'package:travelhues_mapp/features/planner/month_guides_rail.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';

/// What the API answered for Hanoi on a trial run, with numbers we set.
final _sample = jsonDecode(
  File('test/fixtures/month_guide.json').readAsStringSync(),
) as Map<String, dynamic>;

class _Planner extends PlannerRepository {
  _Planner() : super(Dio());

  @override
  Future<PlacePhoto?> placePhoto(PlaceAsk ask) async => null;
}

Future<List<String>> _open(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(390, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final went = <String>[];
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => child),
      for (final path in ['/place/:id'])
        GoRoute(
          path: path,
          builder: (_, state) {
            went.add('${state.uri}');
            return const SizedBox();
          },
        ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [plannerRepositoryProvider.overrideWithValue(_Planner())],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await _settle(tester);
  return went;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets('Home shows the month\u2019s places and opens one', (
    tester,
  ) async {
    final month = MonthGuides.fromJson(
      (_sample['list'] as Map).cast<String, dynamic>(),
    );
    final went = await _open(
      tester,
      Scaffold(body: MonthGuidesRail(month: month)),
    );
    expect(find.text('Best places in January'), findsOneWidget);
    expect(find.text('Dry, 20° by day'), findsOneWidget);
    expect(find.text('Trending'), findsOneWidget);
    await tester.tap(find.text('Hanoi'));
    await _settle(tester);
    expect(went, ['/place/hanoi?month=1']);
  });
}
