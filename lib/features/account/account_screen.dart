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
import '../planner/trip_offline.dart' show waitingOf;
import '../planner/planner_models.dart' show TravelerProfile;
import '../planner/planner_repository.dart';
import 'account_kit.dart';
import 'looks_card.dart';
import 'me_screen.dart';

final meProvider = FutureProvider<Person?>((ref) async {
  final session = ref.watch(sessionProvider).value;
  if (session == null) return null;
  return ref.watch(contentRepositoryProvider).loadMe();
});

/// The sign-in page, coming back to [path] after.
String signInFor(String path, {bool creator = false}) =>
    '/login/${creator ? 'tcc' : 'user'}?next=${Uri.encodeComponent(path)}';

/// Settings (`/account`): email, password, the small print and signing out.
/// Travelers have the rest on Me, creators on Profile.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    // Nothing here for guests: Me has the sign-in and the small print.
    if (session == null) return const MeScreen();
    final me = ref.watch(meProvider);
    return HuePage(
      back: true,
      onBack: () => context.canPop()
          ? context.pop()
          : context.go(
              session.role == SessionRole.tcc ? '/creator-account' : '/me',
            ),
      title: 'Settings',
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
                SignInAgain(
                  next: '/account',
                  creator: session.role == SessionRole.tcc,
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
    return [
      if (admin) ProfileCard(person: person, session: session, canEdit: false),
      HueGroup(
        title: 'Account',
        children: [
          if (person.email.isNotEmpty)
            _EmailRow(person.email),
          if (!admin)
            HueRow(
              icon: Icons.lock_outline_rounded,
              title: 'Password and account',
              sub: person.isCreator
                  ? 'Hide your profile, change password, leave'
                  : person.hasPassword
                  ? 'Change password, pause or delete your account'
                  : 'Set a password, pause or delete your account',
              onTap: () => context.push('/account/settings'),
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
      const LooksCard(),
      HueGroup(
        title: 'About Travelhues',
        children: [
          if (!admin && !traveler)
            HueRow(
              icon: Icons.bookmark_border_rounded,
              title: 'Saved',
              sub: 'What you kept for later',
              onTap: () => context.push('/account/saved'),
            ),
          if (!admin)
            HueRow(
              icon: Icons.explore_outlined,
              title: 'How Travelhues works',
              onTap: () => context.push('/how'),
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
          HueRow(
            icon: Icons.handshake_outlined,
            title: 'How we earn',
            onTap: () => openLegal('affiliate-disclosure'),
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

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final waiting = waitingOf(ref);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: Text(
          waiting == 0
              ? 'You can sign back in any time.'
              : '$waiting ${waiting == 1 ? 'thing you added to a trip has' : 'things you added to a trip have'} not been sent yet and will be lost. Connect to the internet first to keep ${waiting == 1 ? 'it' : 'them'}.',
        ),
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

/// Hidden until tapped: settings get opened next to other people.
class _EmailRow extends StatefulWidget {
  const _EmailRow(this.email);
  final String email;

  @override
  State<_EmailRow> createState() => _EmailRowState();
}

class _EmailRowState extends State<_EmailRow> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) => HueRow(
    icon: Icons.mail_outline_rounded,
    title: 'Email',
    value: _shown ? widget.email : maskedEmail(widget.email),
    sub: _shown ? 'Tap to hide' : 'Tap to show',
    onTap: () => setState(() => _shown = !_shown),
  );
}

/// "asha@example.com" as "as***@example.com".
String maskedEmail(String email) => email.replaceFirstMapped(
  RegExp(r'^([^@]{1,2})[^@]*'),
  (m) => '${m[1]}***',
);

/// The sign-in ran out while the app still knows the person.
class SignInAgain extends StatelessWidget {
  const SignInAgain({super.key, required this.next, this.creator = false});
  final String next;
  final bool creator;

  @override
  Widget build(BuildContext context) => HueCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Sign in again to see your profile', style: Hue.display(20)),
        const SizedBox(height: 14),
        HueButton(
          'Sign in',
          onPressed: () => context.push(signInFor(next, creator: creator)),
        ),
      ],
    ),
  );
}

/// What every trip starts from: passport, airport, interests.
class HowYouTravel extends ConsumerWidget {
  const HowYouTravel({super.key, required this.person});
  final Person person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final countries =
        ref.watch(allCountriesProvider).value ?? const <CountryItem>[];
    final passport = countries
        .where((c) => c.code.toUpperCase() == person.country.toUpperCase())
        .firstOrNull;
    final airport = person.homeAirport.trim().toUpperCase();
    final people = ref.watch(travelersProvider).asData?.value.length ?? 0;
    return HueGroup(
      title: 'How you travel',
      children: [
        HueRow(
          icon: Icons.badge_outlined,
          title: 'Passport',
          value:
              passport?.name ??
              (person.country.isEmpty ? 'Add' : person.country),
          sub: 'Decides the visa rules on your trips',
          onTap: () => _pickPassport(context, ref),
        ),
        if (!person.isCreator) ...[
          HueRow(
            icon: Icons.group_outlined,
            title: 'Travellers',
            value: people == 0 ? 'Add' : '$people',
            sub: 'Who you go with, their passports and visas',
            onTap: () => context.push('/account/travelers'),
          ),
          HueRow(
            icon: Icons.flight_takeoff_rounded,
            title: 'Home airport',
            value: airport.isEmpty ? 'Add' : _homeCity(airport),
            sub: 'Where your flights start',
            onTap: () =>
                showHomeLocationSheet(context, current: person.homeAirport),
          ),
        ],
        if (!person.isCreator)
          HueRow(
            icon: Icons.public_rounded,
            title: 'Countries visited',
            value: person.countriesTraveled.isEmpty
                ? 'Add'
                : '${person.countriesTraveled.length}',
            sub: 'Only you see them',
            onTap: () => _pickVisited(context, ref),
          ),
        HueRow(
          icon: Icons.favorite_border_rounded,
          title: 'What you go for',
          value: person.hobbies.isEmpty ? 'Add' : person.hobbies.join(', '),
          onTap: () => _pickHobbies(context, ref),
        ),
      ],
    );
  }

  Future<void> _pickPassport(BuildContext context, WidgetRef ref) async {
    try {
      // Waits for the list, or tries it again, instead of ignoring the tap.
      final list = ref.read(allCountriesProvider);
      if (list.hasError) ref.invalidate(allCountriesProvider);
      final countries = await ref.read(allCountriesProvider.future);
      if (!context.mounted) return;
      final picked = await showCountrySheet(
        context,
        countries: countries,
        selected: {person.country.toUpperCase()},
        multi: false,
      );
      final code = picked?.firstOrNull ?? '';
      if (code.isEmpty || code == person.country.toUpperCase()) return;
      await ref.read(peopleRepositoryProvider).updateMe({'country': code});
      // The same passport is on the travellers list: keep the two in step.
      final mine = (ref.read(travelersProvider).asData?.value ?? const [])
          .where((t) => t.isMe && t.passportCountry.toUpperCase() != code)
          .firstOrNull;
      if (mine != null) {
        await ref
            .read(plannerRepositoryProvider)
            .saveTraveler(
              TravelerProfile(
                id: mine.id,
                name: mine.name,
                passportCountry: code,
                // The old passport's date says nothing about this one.
                isMe: true,
                visas: mine.visas,
              ),
            );
        ref.invalidate(travelersProvider);
      }
      ref.invalidate(meProvider);
      // Visa rules follow the passport.
      ref.invalidate(entryProvider);
      if (!context.mounted) return;
      hueToast(
        context,
        mine != null && mine.passportExpiry.isNotEmpty
            ? 'Passport saved. Add its expiry date too'
            : 'Passport saved',
      );
    } catch (e) {
      if (context.mounted) hueToast(context, hueError(e));
    }
  }

  Future<void> _pickVisited(BuildContext context, WidgetRef ref) async {
    try {
      final list = ref.read(allCountriesProvider);
      if (list.hasError) ref.invalidate(allCountriesProvider);
      final countries = await ref.read(allCountriesProvider.future);
      if (!context.mounted) return;
      final picked = await showCountrySheet(
        context,
        countries: countries,
        selected: {
          for (final code in person.countriesTraveled) code.toUpperCase(),
        },
        multi: true,
      );
      if (picked == null) return;
      await ref.read(peopleRepositoryProvider).updateMe({
        'countriesTraveled': picked,
      });
      ref.invalidate(meProvider);
      if (context.mounted) hueToast(context, 'Countries saved');
    } catch (e) {
      if (context.mounted) hueToast(context, hueError(e));
    }
  }

  Future<void> _pickHobbies(BuildContext context, WidgetRef ref) =>
      showHueSheet<void>(
        context,
        title: 'What you go for',
        sub: 'New trips lean towards these',
        builder: (_, _) => _Hobbies(current: person.hobbies),
      );
}

class _Hobbies extends ConsumerStatefulWidget {
  const _Hobbies({required this.current});
  final List<String> current;

  @override
  ConsumerState<_Hobbies> createState() => _HobbiesState();
}

class _HobbiesState extends ConsumerState<_Hobbies> {
  late var _picked = [...widget.current];
  bool _busy = false;
  String _error = '';

  bool _has(String hobby) =>
      _picked.any((e) => e.toLowerCase() == hobby.toLowerCase());

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    final navigator = Navigator.of(context);
    try {
      await ref.read(peopleRepositoryProvider).updateMe({'hobbies': _picked});
      ref.invalidate(meProvider);
      navigator.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = hueError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      HueChipWrap(
        options: hobbyChoices,
        isSelected: _has,
        onTap: (hobby) => setState(() {
          _picked = _has(hobby)
              ? _picked
                    .where((e) => e.toLowerCase() != hobby.toLowerCase())
                    .toList()
              : [..._picked, hobby].take(12).toList();
        }),
      ),
      const SizedBox(height: 18),
      HueProblem(_error),
      HueButton('Save', busy: _busy, onPressed: _busy ? null : _save),
    ],
  );
}

/// Your photo and name. A tap edits them.
class ProfileCard extends StatelessWidget {
  const ProfileCard({
    super.key,
    required this.person,
    required this.session,
    this.canEdit = true,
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
      onTap: canEdit ? () => context.push('/account/edit') : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              HueAvatar(name: name, image: person.avatarUrl, size: 64),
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
              if (canEdit) ...[
                const SizedBox(width: 8),
                Text(
                  'Edit',
                  style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
                ),
              ],
            ],
          ),
          if (about.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(about, style: Hue.body(14, color: Hue.ink2, height: 1.5)),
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
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Hue.link,
                        ),
                      )
                    else
                      Icon(
                        widget.current == airport.$1
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        size: 22,
                        color: widget.current == airport.$1
                            ? Hue.link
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
              router.push(signInFor('/account'));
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
