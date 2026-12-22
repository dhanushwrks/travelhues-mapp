import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/session_controller.dart';
import '../../features/auth/auth_repository.dart';
import '../../shared/content_repository.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/models/person.dart';
import '../../shared/people_repository.dart';
import '../onboarding/onboarding_kit.dart';
import '../onboarding/waitlist_screen.dart';
import '../planner/planner_repository.dart';
import 'account_kit.dart';

final meProvider = FutureProvider<Person?>((ref) async {
  final session = ref.watch(sessionProvider).value;
  if (session == null) return null;
  return ref.watch(contentRepositoryProvider).loadMe();
});

String _signInFor(String path) =>
    '/login/user?next=${Uri.encodeComponent(path)}';

/// Profile and settings (`/account`): who you are, how you travel, the account.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    if (session == null) return const _Guest();
    final me = ref.watch(meProvider);
    return HuePage(
      back: true,
      onBack: () => context.canPop() ? context.pop() : context.go('/me'),
      title: 'Profile and settings',
      onRefresh: () async => ref.invalidate(meProvider),
      children: me.when(
        skipLoadingOnReload: true,
        loading: () => const [HueLoading(height: 120), HueLoading(height: 220)],
        error: (e, _) => [
          HueError(error: e, onRetry: () => ref.invalidate(meProvider)),
          _signOut(context, ref),
        ],
        data: (person) => person == null
            ? [
                HueCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Sign in again to see your profile',
                        style: Hue.display(20),
                      ),
                      const SizedBox(height: 14),
                      HueButton(
                        'Sign in',
                        onPressed: () => context.push(_signInFor('/account')),
                      ),
                    ],
                  ),
                ),
                _signOut(context, ref),
              ]
            : _body(context, ref, session, person),
      ),
    );
  }

  List<Widget> _body(
    BuildContext context,
    WidgetRef ref,
    Session session,
    Person person,
  ) {
    final traveler = session.role == SessionRole.traveler;
    final admin = session.role == SessionRole.admin;
    final countries =
        ref.watch(allCountriesProvider).value ?? const <CountryItem>[];
    final passport = countries
        .where((c) => c.code.toUpperCase() == person.country.toUpperCase())
        .firstOrNull;
    final airport = person.homeAirport.trim().toUpperCase();
    return [
      _ProfileCard(person: person, session: session, canEdit: !admin),
      if (!admin)
        HueGroup(
          title: 'How you travel',
          children: [
            HueRow(
              icon: Icons.badge_outlined,
              title: 'Passport',
              value:
                  passport?.name ??
                  (person.country.isEmpty ? 'Add' : person.country),
              sub: 'Decides the visa rules on your trips',
              onTap: countries.isEmpty
                  ? null
                  : () => _pickPassport(context, ref, person, countries),
            ),
            if (traveler)
              HueRow(
                icon: Icons.flight_takeoff_rounded,
                title: 'Home airport',
                value: airport.isEmpty ? 'Add' : _homeCity(airport),
                sub: 'Where your flights start',
                onTap: () =>
                    showHomeLocationSheet(context, current: person.homeAirport),
              ),
            HueRow(
              icon: Icons.favorite_border_rounded,
              title: 'What you go for',
              value: person.hobbies.isEmpty ? 'Add' : person.hobbies.join(', '),
              onTap: () => context.push('/account/edit'),
            ),
          ],
        ),
      HueGroup(
        title: 'Account',
        children: [
          if (person.email.isNotEmpty)
            HueRow(
              icon: Icons.mail_outline_rounded,
              title: 'Email',
              value: person.email,
            ),
          if (!admin)
            HueRow(
              icon: Icons.lock_outline_rounded,
              title: person.hasPassword
                  ? 'Password and account'
                  : 'Set a password',
              sub: person.isCreator
                  ? 'Hide your profile, change password, leave'
                  : 'Change password, disable or delete',
              onTap: () => context.push('/account/settings'),
            ),
          if (session.role == SessionRole.tcc)
            HueRow(
              icon: Icons.storefront_outlined,
              title: 'My public page',
              sub: 'See what travelers see',
              onTap: () => context.push('/u/${person.username}'),
            ),
          if (admin)
            HueRow(
              icon: Icons.admin_panel_settings_outlined,
              title: 'Admin desk',
              sub: 'Waitlist and invites',
              onTap: () => context.go('/admin'),
            ),
        ],
      ),
      HueGroup(
        title: 'More',
        children: [
          if (!admin)
            HueRow(
              icon: Icons.bookmark_border_rounded,
              title: 'Saved',
              sub: 'Finds and itineraries you kept',
              onTap: () => context.push('/account/saved'),
            ),
          HueRow(
            icon: Icons.local_offer_outlined,
            title: 'Flight deals',
            sub: 'Fares in rupees from your city',
            onTap: () => context.push('/deals'),
          ),
          if (!admin)
            HueRow(
              icon: Icons.explore_outlined,
              title: 'How Travelhues works',
              onTap: () => context.push('/intro'),
            ),
          HueRow(
            icon: Icons.description_outlined,
            title: 'Terms',
            onTap: () => openLegal('terms'),
          ),
          HueRow(
            icon: Icons.privacy_tip_outlined,
            title: 'Privacy',
            onTap: () => openLegal('privacy'),
          ),
        ],
      ),
      _signOut(context, ref),
    ];
  }

  Widget _signOut(BuildContext context, WidgetRef ref) => HueGroup(
    children: [
      HueRow(
        icon: Icons.logout_rounded,
        title: 'Sign out',
        warn: true,
        onTap: () => _confirmSignOut(context, ref),
      ),
    ],
  );

  Future<void> _pickPassport(
    BuildContext context,
    WidgetRef ref,
    Person person,
    List<CountryItem> countries,
  ) async {
    final picked = await showCountrySheet(
      context,
      countries: countries,
      selected: {person.country.toUpperCase()},
      multi: false,
    );
    final code = picked?.firstOrNull ?? '';
    if (code.isEmpty || code == person.country.toUpperCase()) return;
    try {
      await ref.read(peopleRepositoryProvider).updateMe({'country': code});
      ref.invalidate(meProvider);
      // Visa rules follow the passport.
      ref.invalidate(entryProvider);
      if (context.mounted) hueToast(context, 'Passport saved');
    } catch (e) {
      if (context.mounted) hueToast(context, hueError(e));
    }
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('You can sign back in any time.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(authRepositoryProvider).logout();
    if (context.mounted) context.go('/login');
  }
}

class _Guest extends StatelessWidget {
  const _Guest();

  @override
  Widget build(BuildContext context) => HuePage(
    back: true,
    title: 'Your profile',
    sub: 'Sign in to keep your trips, bookings and saves',
    children: [
      HueButton(
        'Sign in',
        onPressed: () => context.push(_signInFor('/account')),
      ),
      HueButton(
        'Create an account',
        secondary: true,
        onPressed: () => context.push('/signup'),
      ),
      HueGroup(
        children: [
          HueRow(
            icon: Icons.explore_outlined,
            title: 'How Travelhues works',
            onTap: () => context.push('/intro'),
          ),
        ],
      ),
    ],
  );
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.person,
    required this.session,
    required this.canEdit,
  });
  final Person person;
  final Session session;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final name = person.displayName.isEmpty
        ? session.displayName
        : person.displayName;
    final username = person.username.isEmpty
        ? session.username
        : person.username;
    final about = person.headline.isNotEmpty ? person.headline : person.bio;
    final role = switch (session.role) {
      SessionRole.tcc => 'Creator',
      SessionRole.admin => 'Admin',
      SessionRole.traveler => '',
    };
    return HueCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              HueAvatar(name: name, image: person.avatarUrl, size: 72),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.display(22),
                    ),
                    if (username.isNotEmpty)
                      Text('@$username', style: Hue.body(14, color: Hue.muted)),
                    if (role.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      HueBadge(role, bg: Hue.mint, fg: Hue.green),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (about.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(about, style: Hue.body(14, color: Hue.ink2, height: 1.5)),
          ],
          if (canEdit) ...[
            const SizedBox(height: 14),
            HueButton(
              'Edit profile',
              secondary: true,
              icon: Icons.edit_outlined,
              onPressed: () => context.push('/account/edit'),
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> showHomeLocationSheet(
  BuildContext context, {
  required String current,
}) => showHueSheet<void>(
  context,
  title: 'Home airport',
  sub: 'Where your trips start from',
  builder: (_, _) => _HomeLocationSheet(current: current.trim().toUpperCase()),
);

class _HomeLocationSheet extends ConsumerStatefulWidget {
  const _HomeLocationSheet({required this.current});

  final String current;

  @override
  ConsumerState<_HomeLocationSheet> createState() => _HomeLocationSheetState();
}

class _HomeLocationSheetState extends ConsumerState<_HomeLocationSheet> {
  var _pending = '';
  var _error = '';
  var _needsSignIn = false;

  Future<void> _choose(String code) async {
    if (_pending.isNotEmpty) return;
    setState(() {
      _pending = code;
      _error = '';
    });
    try {
      await ref.read(peopleRepositoryProvider).updateMe({'homeAirport': code});
      ref.invalidate(meProvider);
      if (!mounted) return;
      hueToast(context, '${_homeCity(code)} saved as your home airport');
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      final expired = e is DioException && e.response?.statusCode == 401;
      setState(() {
        _needsSignIn = expired;
        _error = expired
            ? 'Sign in again to save your home airport'
            : apiErrorMessage(e, 'Could not save your home airport');
      });
    } finally {
      if (mounted) setState(() => _pending = '');
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      HueGroup(
        children: [
          for (final airport in homeAirports)
            InkWell(
              onTap: () => _choose(airport.$1),
              child: SizedBox(
                height: 54,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        airport.$2,
                        style: Hue.body(15, weight: FontWeight.w600),
                      ),
                    ),
                    Text(airport.$1, style: Hue.body(14, color: Hue.muted)),
                    const SizedBox(width: 12),
                    if (_pending == airport.$1)
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Hue.green,
                        ),
                      )
                    else
                      Icon(
                        widget.current == airport.$1
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        size: 22,
                        color: widget.current == airport.$1
                            ? Hue.green
                            : Hue.faint,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
      if (_error.isNotEmpty) ...[
        const SizedBox(height: 12),
        HueProblem(_error),
        if (_needsSignIn)
          HueButton(
            'Sign in',
            onPressed: () {
              final router = GoRouter.of(context);
              Navigator.pop(context);
              router.push(_signInFor('/account'));
            },
          ),
      ],
    ],
  );
}

String _homeCity(String code) {
  for (final airport in homeAirports) {
    if (airport.$1 == code) return airport.$2;
  }
  return code;
}
