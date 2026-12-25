import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:travelhues_mapp/features/creator_studio/promo_group_card.dart';
import 'package:travelhues_mapp/features/creator_studio/promo_group_screen.dart';
import 'package:travelhues_mapp/features/creator_studio/studio_api.dart';
import 'package:travelhues_mapp/features/creators/promo_shelf.dart';

/// One green dot.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

class _Studio extends StudioApi {
  _Studio([this.rows = const []]) : super(Dio());
  final List<Json> rows;
  final saved = <Json>[];
  final photos = <String>[];

  /// The next group is refused.
  var refuse = false;

  @override
  Future<List<Json>> products() async => rows;
  @override
  Future<String> sendProductPhoto(String dataUrl) async {
    photos.add(dataUrl);
    return '/media/photo${photos.length}.png';
  }

  @override
  Future<void> saveProductGroup(Json body) async {
    if (refuse) {
      refuse = false;
      throw DioException(requestOptions: RequestOptions());
    }
    saved.add(body);
  }
}

const _bag = <Json>[
  {'id': 'p1', 'group': 'My beach bag', 'title': 'Straw hat', 'description': 'Folds flat in a day bag', 'url': 'https://amzn.to/hat', 'partner': 'Amazon', 'photos': <String>[], 'listed': true, 'clicks': 3, 'openPath': '/r/products/p1'},
  {'id': 'p2', 'group': 'My beach bag', 'title': 'Dry bag', 'description': '', 'url': 'https://www.decathlon.in/bag', 'partner': 'Decathlon', 'photos': <String>[], 'listed': false, 'clicks': 0, 'openPath': '/r/products/p2'},
  {'id': 'p3', 'group': '', 'title': 'eSIM', 'description': '', 'url': 'https://sim.test/x', 'partner': 'sim.test', 'photos': <String>[], 'listed': true, 'clicks': 0, 'openPath': '/r/products/p3'},
];

Future<List<String>> _open(
  WidgetTester tester,
  Widget child,
  _Studio studio, {
  int picks = 1,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final went = <String>[];
  final router = GoRouter(
    initialLocation: '/form',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('BEFORE')),
        routes: [GoRoute(path: 'form', builder: (_, _) => child)],
      ),
      GoRoute(
        path: '/creator/promo',
        builder: (_, s) {
          went.add('${s.uri}');
          return const Scaffold(body: Text('FORM'));
        },
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        studioApiProvider.overrideWithValue(studio),
        promoPhotoPickerProvider.overrideWithValue(
          (_) async => [
            for (var i = 0; i < picks; i++)
              XFile.fromData(_png, name: '$i.png', mimeType: 'image/png'),
          ],
        ),
      ],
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

Future<void> _type(WidgetTester tester, String key, String text) async {
  // The page gives its own wrapper the same key.
  final field = find.byWidgetPredicate(
    (w) => w is TextField && w.key == ValueKey(key),
  );
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await _settle(tester);
}

Future<void> _tap(WidgetTester tester, Finder at) async {
  await tester.ensureVisible(at);
  await _settle(tester);
  await tester.tap(at);
  await _settle(tester);
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('links people paste', () {
    expect(promoLink('amzn.to/xyz'), 'https://amzn.to/xyz');
    expect(promoLink(' https://a.in/x?tag=1 '), 'https://a.in/x?tag=1');
    for (final no in ['', 'sunscreen', 'my hat a.in', 'mailto:a@b.in']) {
      expect(promoLink(no), '', reason: no);
    }
  });

  testWidgets('a new group: name, two products, a photo, saved at once', (
    tester,
  ) async {
    final studio = _Studio();
    await _open(tester, const PromoGroupScreen(), studio);
    await _tap(tester, find.text('Save group'));
    expect(find.text('Give the group a name'), findsWidgets);
    expect(studio.saved, isEmpty);

    await _type(tester, 'group-name', 'My beach bag');
    await _type(tester, 'product-name-0', 'Straw hat');
    await tester.pump(const Duration(seconds: 5));
    await _tap(tester, find.text('Save group'));
    expect(find.text('Add the link to buy it'), findsWidgets);
    await _type(tester, 'product-link-0', 'amzn.to/hat');
    await _type(tester, 'product-about-0', 'Folds flat');
    await _tap(tester, find.bySemanticsLabel('Add photos'));
    expect(find.text('1 of 5'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await _tap(tester, find.text('Add another product'));
    // The first one folds up.
    expect(find.text('amzn.to'), findsOneWidget);
    await _type(tester, 'product-name-1', 'Dry bag');
    await _type(tester, 'product-link-1', 'https://www.decathlon.in/bag');
    // Left empty: not sent.
    await _tap(tester, find.text('Add another product'));

    // After a mistake the photo is not sent a second time.
    studio.refuse = true;
    await _tap(tester, find.text('Save group'));
    await tester.pump(const Duration(seconds: 5));
    await _tap(tester, find.text('Save group'));
    expect(studio.photos, hasLength(1));
    expect(studio.photos.single, startsWith('data:image/png;base64,'));
    expect(studio.saved.single, {
      'name': 'My beach bag',
      'items': [
        {'title': 'Straw hat', 'description': 'Folds flat', 'url': 'https://amzn.to/hat', 'photos': ['/media/photo1.png']},
        {'title': 'Dry bag', 'description': '', 'url': 'https://www.decathlon.in/bag', 'photos': <String>[]},
      ],
    });
    expect(find.text('BEFORE'), findsOneWidget);
  });

  testWidgets('changing a group keeps ids; leaving asks first', (tester) async {
    final studio = _Studio(_bag);
    await _open(tester, const PromoGroupScreen(group: 'My beach bag'), studio);
    expect(find.text('Straw hat'), findsOneWidget);
    expect(find.text('eSIM'), findsNothing);
    await _tap(tester, find.byTooltip('Remove Dry bag'));
    await _tap(tester, find.bySemanticsLabel('Back'));
    expect(find.text('Leave without saving?'), findsOneWidget);
    await _tap(tester, find.text('Keep editing'));
    await _tap(tester, find.text('Save group'));
    expect(studio.saved.single['was'], 'My beach bag');
    expect((studio.saved.single['items'] as List).single, containsPair('id', 'p1'));
  });

  testWidgets('a group can be deleted, after a question', (tester) async {
    final studio = _Studio(_bag);
    await _open(tester, const PromoGroupScreen(group: 'My beach bag'), studio);
    await _tap(tester, find.bySemanticsLabel('Delete this group'));
    await _tap(tester, find.text('Delete'));
    expect(studio.saved.single, {
      'was': 'My beach bag',
      'name': 'My beach bag',
      'items': <Json>[],
    });
  });

  testWidgets('no more photos than a product can have', (tester) async {
    await _open(tester, const PromoGroupScreen(), _Studio(), picks: 7);
    await _tap(tester, find.bySemanticsLabel('Add photos'));
    expect(find.byTooltip('Remove photo'), findsWidgets);
    expect(find.text('A product can have 5 photos'), findsOneWidget);
    expect(find.bySemanticsLabel('Add photos'), findsNothing);
  });

  testWidgets("a creator's cards: a group, and one product to put in one", (
    tester,
  ) async {
    final hidden = <String>[];
    final went = await _open(
      tester,
      Scaffold(
        body: ListView(
          children: [
            for (final (name, items) in promoGroups(_bag))
              PromoGroupCard(
                name: name,
                items: items,
                onHide: (p) => hidden.add(p.s('id')),
              ),
          ],
        ),
      ),
      _Studio(),
    );
    expect(find.text('2 products · 3 clicks'), findsOneWidget);
    expect(find.text('Decathlon · Hidden'), findsOneWidget);
    await _tap(tester, find.byTooltip('Show Dry bag'));
    expect(hidden, ['p2']);
    await _tap(tester, find.text('Not in a group'));
    expect(went, ['/creator/promo?item=p3']);
  });

  testWidgets('travellers see groups, the words, and who may earn', (
    tester,
  ) async {
    await _open(
      tester,
      Scaffold(
        body: ListView(
          children: const [PromoShelf(name: 'Nila Rao', items: _bag)],
        ),
      ),
      _Studio(),
    );
    expect(find.text('Things Nila uses'), findsOneWidget);
    expect(find.text('My beach bag'), findsOneWidget);
    expect(find.text('Amazon · Affiliate link'), findsOneWidget);
    await _tap(tester, find.text('Straw hat'));
    expect(find.text('Folds flat in a day bag'), findsOneWidget);
    expect(find.text('See it at Amazon'), findsOneWidget);
    expect(find.textContaining('Nila may earn'), findsWidgets);
  });
}
