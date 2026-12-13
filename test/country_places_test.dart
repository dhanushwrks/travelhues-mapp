import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/explore/explore_screen.dart';
import 'package:travelhues_mapp/features/studio/studio_providers.dart';
import 'package:travelhues_mapp/features/trips/country_places.dart';
import 'package:travelhues_mapp/features/trips/trip_destination.dart';
import 'package:travelhues_mapp/features/trips/trip_setup_screen.dart';
import 'package:travelhues_mapp/shared/models/person.dart';
import 'package:travelhues_mapp/shared/models/story.dart';

Story _story(String place, String country, {double lat = 1, double lng = 1}) =>
    Story.fromJson({
      'slug': place.toLowerCase(),
      'title': '$place story',
      'coverUrl': '/covers/${place.toLowerCase()}.jpg',
      'destination': {
        'name': place,
        'country': country,
        'lat': lat,
        'lng': lng,
      },
    });

void main() {
  const countries = [
    CountryItem(code: 'TH', name: 'Thailand'),
    CountryItem(code: 'ID', name: 'Indonesia'),
    CountryItem(code: 'SG', name: 'Singapore'),
  ];

  group('places in countries', () {
    test(
      'lists the well-known places of each open country, in country order',
      () {
        final names = placesInCountries(
          countries,
          const [],
        ).map((p) => p.place.name).toList();
        expect(names, [
          'Bangkok',
          'Phuket',
          'Bali',
          'Jakarta',
          'Singapore City',
          'Sentosa',
        ]);
      },
    );

    test('leaves out places in countries that are not open', () {
      final names = placesInCountries(const [
        CountryItem(code: 'ID', name: 'Indonesia'),
      ], const []).map((p) => p.place.name);
      expect(names, ['Bali', 'Jakarta']);
    });

    test('narrows to one country', () {
      final places = placesInCountries(countries, const [], onlyCountry: 'sg');
      expect(places.map((p) => p.place.name), ['Singapore City', 'Sentosa']);
      expect(places.every((p) => p.country.name == 'Singapore'), isTrue);
    });

    test('adds story destinations once and borrows their covers', () {
      final places = placesInCountries(countries, [
        _story('Chiang Mai', 'Thailand'),
        _story('Bali', 'ID'),
        _story('Nowhere', 'ID', lat: 0, lng: 0),
      ], onlyCountry: 'TH');
      expect(places.map((p) => p.place.name), [
        'Bangkok',
        'Phuket',
        'Chiang Mai',
      ]);
      expect(places.last.place.country, 'TH');
      final bali = placesInCountries(countries, [
        _story('Bali', 'ID'),
      ], onlyCountry: 'ID');
      expect(bali.map((p) => p.place.name), ['Bali', 'Jakarta']);
      expect(bali.first.coverUrl, '/covers/bali.jpg');
    });

    test('links a place into trip setup with its country and coordinates', () {
      final uri = Uri.parse(planTripToPlace(popularPlaces.first));
      expect(uri.path, '/plans/new');
      expect(uri.queryParameters['country'], 'ID');
      expect(uri.queryParameters['place'], 'Bali');
      expect(
        double.parse(uri.queryParameters['lat']!),
        closeTo(-8.4095, 0.0001),
      );
      final back = Uri.parse(signInThen(uri.toString()))
          .queryParameters['next'];
      expect(safeReturnPath(back), uri.toString());
    });

    test('finds a well-known place by name and country', () {
      expect(findKnownPlace('phuket', 'th')?.lat, closeTo(7.8804, 0.0001));
      expect(findKnownPlace('Phuket', 'ID'), isNull);
    });
  });

  testWidgets(
    'trip setup opens with the tapped place picked under its country',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            openCountriesProvider.overrideWith((ref) async => countries),
            sessionProvider.overrideWith(_SignedIn.new),
          ],
          child: const MaterialApp(
            home: TripSetupScreen(country: 'TH', place: 'Phuket'),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Where in Thailand?'), findsOneWidget);
      expect(find.text('Phuket'), findsWidgets);
      expect(find.text('Thailand'), findsOneWidget);
    },
  );

  testWidgets('Explore lists places and a tap opens planning for that place', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const ExploreScreen()),
        GoRoute(
          path: '/plans/new',
          builder: (_, state) => Text(
            'setup ${state.uri.queryParameters['place']} in ${state.uri.queryParameters['country']}',
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_SignedIn.new),
          exploreProvider.overrideWith(
            (ref, code) async => const ExploreData(
              countries: countries,
              stories: [],
              glimpses: [],
              creators: [],
            ),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Bangkok'), findsOneWidget);
    expect(find.text('Sentosa'), findsOneWidget);
    await tester.tap(find.text('Indonesia'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Bangkok'), findsNothing);
    await tester.tap(find.text('Bali'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('setup Bali in ID'), findsOneWidget);
  });
}

class _SignedIn extends SessionController {
  @override
  Future<Session?> build() async => const Session(
    token: 't',
    role: SessionRole.traveler,
    username: 'dhanush',
    displayName: 'Dhanush',
  );
}
