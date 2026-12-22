import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/features/planner/packing.dart';
import 'package:travelhues_mapp/features/planner/planner_models.dart';
import 'package:travelhues_mapp/features/planner/planner_repository.dart';

/// Keeps a list the way the server does.
class _Repo extends PlannerRepository {
  _Repo([List<PackingItem>? items]) : items = [...?items], super(Dio());
  List<PackingItem> items;
  bool fail = false;
  Completer<void>? wait;
  int _next = 0;

  static const all = [
    (title: 'Passport', group: 'Documents'),
    (title: 'Sunscreen', group: 'Toiletries'),
  ];

  PackingList get list => PackingList(
    groups: const ['Documents', 'Toiletries', 'Other'],
    items: [...items],
    ideas: [
      for (final i in all)
        if (items.every((x) => x.title != i.title)) i,
    ],
    others: items.isEmpty
        ? const [(planId: 'old', title: 'Goa', count: 1)]
        : const [],
  );

  @override
  Future<PackingList> packing(String planId) async => list;

  @override
  Future<PackingList> addPacking(
    String planId,
    List<PackingIdea> things, {
    bool packed = false,
  }) async {
    for (final t in things) {
      items.add(
        PackingItem(
          id: 'n${_next++}',
          title: t.title,
          group: t.group,
          packed: packed,
        ),
      );
    }
    return list;
  }

  @override
  Future<PackingList> copyPacking(String planId, String from) =>
      addPacking(planId, const [(title: 'Kite', group: 'Other')]);

  @override
  Future<PackingList> unpack(String planId) async {
    for (final i in items) {
      items = list.ticked(i.id, false).items;
    }
    return list;
  }

  @override
  Future<PackingList> editPacking(
    String planId,
    String id,
    Map<String, dynamic> body,
  ) async {
    await wait?.future;
    if (fail) throw Exception('No connection');
    items = [
      for (final i in items)
        i.id != id
            ? i
            : PackingItem(
                id: id,
                title: body['title'] as String? ?? i.title,
                group: body['group'] as String? ?? i.group,
                packed: body['packed'] as bool? ?? i.packed,
              ),
    ];
    return list;
  }

  @override
  Future<PackingList> removePacking(String planId, String id) async {
    items = items.where((i) => i.id != id).toList();
    return list;
  }
}

PackingItem _item(String title, {bool packed = false}) =>
    PackingItem(id: title, title: title, group: 'Other', packed: packed);

Future<void> _open(WidgetTester tester, _Repo repo, {Widget? child}) async {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [plannerRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp.router(
        routerConfig: GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => child ?? const PackingScreen(planId: 'p'),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('commas and lines make separate things', () {
    expect(packingWords(' hat, camera ,\nbook,, '), ['hat', 'camera', 'book']);
    expect(packingWords('salt and pepper'), ['salt and pepper']);
    expect(packingWords(' , '), isEmpty);
  });

  testWidgets('starts from our list, then takes your own things', (
    tester,
  ) async {
    final repo = _Repo();
    await _open(tester, repo);
    expect(find.text('Copy from Goa (1)'), findsOneWidget);
    await tester.tap(find.text('Use this list'));
    await tester.pumpAndSettle();
    expect(find.text('0 of 2 packed'), findsOneWidget);
    expect(find.text('Toiletries'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'hat, camera');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('0 of 4 packed'), findsOneWidget);
    expect(find.text('hat'), findsOneWidget);
    // Your own things come before ours.
    expect(
      tester.getTopLeft(find.text('hat')).dy,
      lessThan(tester.getTopLeft(find.text('Passport')).dy),
    );
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );
  });

  testWidgets('something we know lands in its own group', (tester) async {
    final repo = _Repo([_item('Hat')]);
    await _open(tester, repo);
    await tester.enterText(find.byType(TextField), 'passport');
    await tester.tap(find.byTooltip('Add to the list'));
    await tester.pumpAndSettle();
    expect(repo.items.last.group, 'Documents');
    await tester.tap(find.byTooltip('Add Sunscreen'));
    await tester.pumpAndSettle();
    expect(repo.items.last.title, 'Sunscreen');
  });

  testWidgets('ticks at once, and says so when it did not save', (
    tester,
  ) async {
    final repo = _Repo([_item('Hat'), _item('Book')])..wait = Completer();
    await _open(tester, repo);
    await tester.tap(find.text('Hat'));
    await tester.pump();
    await tester.tap(find.text('Book'));
    await tester.pump();
    expect(find.text('All packed. Have a good trip!'), findsOneWidget);
    repo.wait!.complete();
    await tester.pumpAndSettle();
    expect(repo.items.every((i) => i.packed), isTrue);

    await tester.tap(find.text('Untick all for the way home'));
    await tester.pumpAndSettle();
    expect(find.text('0 of 2 packed'), findsOneWidget);

    repo.fail = true;
    await tester.tap(find.text('Hat'));
    await tester.pumpAndSettle();
    expect(find.text('0 of 2 packed'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('change, move and remove with undo', (tester) async {
    final repo = _Repo([_item('Hat', packed: true), _item('Book')]);
    await _open(tester, repo);
    await tester.tap(find.byTooltip('Change Hat'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Sun hat');
    await tester.tap(find.text('Toiletries'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(repo.items.first.title, 'Sun hat');
    expect(repo.items.first.group, 'Toiletries');

    await tester.tap(find.byTooltip('Change Sun hat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from the list'));
    await tester.pumpAndSettle();
    expect(find.text('Sun hat'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(repo.items.last.title, 'Sun hat');
    expect(repo.items.last.packed, isTrue);
  });

  testWidgets('packed things can be hidden, a group folded or added to', (
    tester,
  ) async {
    final repo = _Repo([
      _item('Hat', packed: true),
      _item('Book'),
      const PackingItem(
        id: 'tickets',
        title: 'Tickets',
        group: 'Documents',
        packed: true,
      ),
    ]);
    await _open(tester, repo);
    // All of it was packed before: it starts folded.
    expect(find.text('All 1 in the bag'), findsOneWidget);
    expect(find.text('Tickets'), findsNothing);
    await tester.tap(find.text('Documents'));
    await tester.pumpAndSettle();
    expect(find.text('Tickets'), findsOneWidget);

    await tester.tap(find.text('Hide packed'));
    await tester.pumpAndSettle();
    expect(find.text('Hat'), findsNothing);
    expect(find.text('Documents'), findsNothing);
    expect(find.text('Book'), findsOneWidget);
    await tester.tap(find.text('Show packed'));
    await tester.pumpAndSettle();
    expect(find.text('Hat'), findsOneWidget);

    await tester.tap(find.byTooltip('Add to Documents'));
    await tester.pumpAndSettle();
    expect(find.text('Adding to Documents'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Photos');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(repo.items.last.group, 'Documents');

    await tester.drag(find.text('Book'), const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(repo.items.map((i) => i.title), isNot(contains('Book')));
    expect(find.text('Removed: Book'), findsOneWidget);
  });

  testWidgets('the card on a trip shows how far you are', (tester) async {
    await _open(
      tester,
      _Repo([_item('Hat', packed: true), _item('Book')]),
      child: const Scaffold(body: PackingCard(planId: 'p')),
    );
    expect(find.text('1 of 2 packed'), findsOneWidget);
  });
}
