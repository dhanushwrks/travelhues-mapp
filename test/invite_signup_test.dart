import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:travelhues_mapp/core/session.dart';
import 'package:travelhues_mapp/core/session_controller.dart';
import 'package:travelhues_mapp/features/onboarding/invite_screen.dart';
import 'package:travelhues_mapp/features/onboarding/waitlist_screen.dart';
import 'package:travelhues_mapp/features/onboarding/onboarding_kit.dart';
import 'package:travelhues_mapp/shared/models/people.dart';
import 'package:travelhues_mapp/shared/models/person.dart';
import 'package:travelhues_mapp/shared/people_repository.dart';

class _People extends Fake implements PeopleRepository {
  Map<String, dynamic>? sent;

  @override
  Future<InviteLookup> lookupInvite(String token) async =>
      const InviteLookup.open(
        InvitePrefill(
          name: 'Nila Rao',
          handle: 'nila',
          country: 'IN',
          dateOfBirth: '1996-04-02',
          socials: [
            SocialLink(
              platform: 'instagram',
              url: 'https://instagram.com/nila',
            ),
          ],
        ),
      );
  @override
  Future<Session> redeemInvite(String token, Map<String, dynamic> body) async {
    sent = body;
    return const Session(
      token: 't',
      refreshToken: 'r',
      role: SessionRole.tcc,
      username: 'nila',
      displayName: 'Nila Rao',
    );
  }
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('a creator signs up in four steps, then goes to setup', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final people = _People();
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pump();
      await tester.tap(find.text(text));
      await settle();
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          peopleRepositoryProvider.overrideWithValue(people),
          allCountriesProvider.overrideWith(
            (ref) async => const [CountryItem(code: 'IN', name: 'India')],
          ),
        ],
        child: MaterialApp.router(
          routerConfig: GoRouter(
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => const InviteScreen(token: 'x'),
              ),
              GoRoute(
                path: '/creator/setup',
                builder: (_, _) => const Scaffold(body: Text('SETUP')),
              ),
            ],
          ),
        ),
      ),
    );
    await settle();
    final fields = find.byType(EditableText);
    await tester.enterText(fields.at(0), 'nila@example.test');
    await tester.enterText(fields.at(1), 'only-a-test');
    await tap('Continue');
    expect(find.text(consentMessage), findsOneWidget);
    tester.widget<ConsentRow>(find.byType(ConsentRow)).onChanged(true);
    await settle();
    await tap('Continue');
    expect(find.text('Your name and handle'), findsOneWidget);
    await tap('Continue');
    await tap('Continue');
    expect(find.text('Your main channel'), findsOneWidget);
    await tap('Create account');

    expect(people.sent!['handle'], 'nila');
    expect(people.sent!['bio'], '');
    expect(people.sent!['socials'], [
      {'platform': 'instagram', 'url': 'https://instagram.com/nila'},
    ]);
    await tester.pump(const Duration(seconds: 3));
    await tap('Set up my page');
    expect(find.text('SETUP'), findsOneWidget);
  });

  testWidgets('someone signed in keeps their account, and types no password', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final people = _People();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_Traveller.new),
          peopleRepositoryProvider.overrideWithValue(people),
          allCountriesProvider.overrideWith(
            (ref) async => const [CountryItem(code: 'IN', name: 'India')],
          ),
        ],
        child: const MaterialApp(home: InviteScreen(token: 'x')),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pump();
      await tester.tap(find.text(text));
      await settle();
    }

    await settle();
    expect(find.text('Use the account you have'), findsOneWidget);
    expect(find.byType(EditableText), findsNothing);
    tester.widget<ConsentRow>(find.byType(ConsentRow)).onChanged(true);
    await settle();
    for (var i = 0; i < 3; i++) {
      await tap('Continue');
    }
    await tap('Open my creator side');
    expect(people.sent!.containsKey('email'), isFalse);
    expect(people.sent!.containsKey('password'), isFalse);
    expect(people.sent!['handle'], 'nila');
    await tester.pump(const Duration(seconds: 3));
  });
}

class _Traveller extends SessionController {
  @override
  Future<Session?> build() async => const Session(
    token: 't',
    role: SessionRole.traveler,
    username: 'nila-r',
    displayName: 'Nila Rao',
  );
}
