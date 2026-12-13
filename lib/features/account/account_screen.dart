import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../features/auth/auth_repository.dart';
import '../../shared/content_repository.dart';
import '../../shared/models/person.dart';
import '../../shared/people_repository.dart';
import '../../shared/widgets/motion.dart';
import '../onboarding/onboarding_kit.dart';

final meProvider = FutureProvider<Person?>((ref) async {
  final session = ref.watch(sessionProvider).value;
  if (session == null) return null;
  return ref.watch(contentRepositoryProvider).loadMe();
});

class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    if (session == null) {
      return Scaffold(
        body: SafeArea(
          child: ThEmptyState(
            icon: Icons.person_outline_rounded,
            title: 'Your Travelhues profile',
            message: 'Sign in to save finds, build plans and manage your profile.',
            action: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(200, 52)),
                  onPressed: () => context.push('/login/user'),
                  child: const Text('Sign in'),
                ),
                TextButton(
                  onPressed: () => context.push('/signup'),
                  child: const Text('Create an account'),
                ),
                TextButton(
                  onPressed: () => context.push('/intro'),
                  child: const Text('How Travelhues works'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final meAsync = ref.watch(meProvider);

    return Scaffold(
      body: SafeArea(
        child: meAsync.when(
          loading: () => const ThLoading(rows: 3),
          error: (e, _) => ThEmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Could not load your profile',
            message: apiErrorMessage(e),
            action: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(140, 48)),
              onPressed: () => ref.invalidate(meProvider),
              child: const Text('Try again'),
            ),
          ),
          data: (person) {
            final name = person?.displayName.isNotEmpty == true
                ? person!.displayName
                : session.displayName;
            final username = person?.username.isNotEmpty == true
                ? person!.username
                : session.username;
            final avatar = mediaUrl(person?.avatarUrl ?? '');

            var i = 0;
            Widget stagger(Widget child) => FadeSlideIn.index(i++, child: child);

            return RefreshIndicator(
              onRefresh: () async => ref.invalidate(meProvider),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
                children: [
                  stagger(
                    Row(
                      children: [
                        Text(
                          'Profile',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => context.push(
                            person == null
                                ? '/login/user?next=${Uri.encodeComponent('/account/edit')}'
                                : '/account/edit',
                          ),
                          child: Text(person == null ? 'Sign in' : 'Update'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  stagger(
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: ThColors.card,
                        borderRadius: BorderRadius.circular(28),
                        boxShadow: ThShadows.soft,
                      ),
                      child: Row(
                        children: [
                          Hero(
                            tag: 'avatar-$username',
                            child: CircleAvatar(
                              radius: 36,
                              backgroundColor: ThColors.background,
                              backgroundImage: avatar.isEmpty ? null : CachedNetworkImageProvider(avatar),
                              child: avatar.isEmpty
                                  ? Text(
                                      name.isEmpty ? '?' : name[0].toUpperCase(),
                                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
                                    )
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                if (username.isNotEmpty)
                                  Text('@$username', style: const TextStyle(color: ThColors.muted)),
                                const SizedBox(height: 8),
                                _RolePill(role: session.role),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (person?.bio.isNotEmpty == true) ...[
                    const SizedBox(height: 16),
                    stagger(Text(person!.bio, style: const TextStyle(height: 1.55))),
                  ],
                  if (session.role == SessionRole.traveler) ...[
                    const SizedBox(height: 16),
                    stagger(
                      _AirportCard(
                        airport: person?.homeAirport ?? '',
                        loaded: person != null,
                        onTap: () {
                          if (person == null) {
                            context.push(
                              '/login/user?next=${Uri.encodeComponent('/account')}',
                            );
                            return;
                          }
                          showHomeLocationSheet(
                            context,
                            current: person.homeAirport,
                          );
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  if (session.role == SessionRole.tcc)
                    stagger(
                      _ActionTile(
                        icon: Icons.storefront_outlined,
                        title: 'My public page',
                        subtitle: 'See what travelers see',
                        onTap: () => context.push('/u/$username'),
                      ),
                    ),
                  if (session.role == SessionRole.admin)
                    stagger(
                      _ActionTile(
                        icon: Icons.admin_panel_settings_outlined,
                        title: 'Admin desk',
                        subtitle: 'Waitlist and invites',
                        onTap: () => context.go('/admin'),
                      ),
                    ),
                  if (session.role != SessionRole.admin) ...[
                    stagger(
                      _ActionTile(
                        icon: Icons.bookmark_outline_rounded,
                        title: 'Saved',
                        subtitle: 'Finds and itineraries you kept',
                        onTap: () => context.push('/account/saved'),
                      ),
                    ),
                    stagger(
                      _ActionTile(
                        icon: Icons.edit_outlined,
                        title: 'Edit profile',
                        subtitle: 'Photo, bio, interests',
                        onTap: () => context.push(
                          person == null
                              ? '/login/user?next=${Uri.encodeComponent('/account/edit')}'
                              : '/account/edit',
                        ),
                      ),
                    ),
                  ],
                  if (session.role != SessionRole.admin && person != null)
                    stagger(
                      _ActionTile(
                        icon: Icons.manage_accounts_outlined,
                        title: 'Account settings',
                        subtitle: 'Password, disable or delete',
                        onTap: () => context.push('/account/settings'),
                      ),
                    ),
                  stagger(
                    _ActionTile(
                      icon: Icons.flight_takeoff_rounded,
                      title: 'Flight deals',
                      subtitle: 'Fares in rupees from your city',
                      onTap: () => context.push('/deals'),
                    ),
                  ),
                  if (session.role != SessionRole.admin)
                    stagger(
                      _ActionTile(
                        icon: Icons.explore_outlined,
                        title: 'How Travelhues works',
                        subtitle: 'Replay the quick tour',
                        onTap: () => context.push('/intro'),
                      ),
                    ),
                  const SizedBox(height: 12),
                  stagger(
                    _ActionTile(
                      icon: Icons.logout_rounded,
                      title: 'Sign out',
                      destructive: true,
                      onTap: () => _confirmSignOut(context, ref),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('You can sign back in any time.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(110, 44)),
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

class _RolePill extends StatelessWidget {
  const _RolePill({required this.role});

  final SessionRole role;

  @override
  Widget build(BuildContext context) {
    final label = switch (role) {
      SessionRole.tcc => 'Creator',
      SessionRole.admin => 'Admin',
      SessionRole.traveler => 'Traveler',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: ThColors.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: ThColors.primary,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}

class _AirportCard extends StatelessWidget {
  const _AirportCard({
    required this.airport,
    required this.loaded,
    required this.onTap,
  });

  final String airport;
  final bool loaded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final code = airport.trim().toUpperCase();
    final set = code.isNotEmpty;
    final city = set ? _homeCity(code) : '';
    final title = !loaded
        ? 'Sign in again to update your home location'
        : set
            ? city
            : 'Add your home location';
    final subtitle = !loaded
        ? 'Sign in again, then choose your city'
        : set
            ? 'Home location · $code'
            : 'Choose the city you fly from';
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: set ? ThColors.card : ThColors.primary.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: set ? ThColors.border : ThColors.primary.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            const Icon(Icons.flight_takeoff_rounded, color: ThColors.primary),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700, height: 1.3)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(color: ThColors.muted, fontSize: 13)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: ThColors.muted),
          ],
        ),
      ),
    );
  }
}

Future<void> showHomeLocationSheet(
  BuildContext context, {
  required String current,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => _HomeLocationSheet(current: current.trim().toUpperCase()),
  );
}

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
      Navigator.pop(context);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('${_homeCity(code)} saved as your home location')));
    } catch (e) {
      if (!mounted) return;
      final expired = e is DioException && e.response?.statusCode == 401;
      setState(() {
        _needsSignIn = expired;
        _error = expired
            ? 'Sign in again to save your home location'
            : apiErrorMessage(e, 'Could not save your home location');
      });
    } finally {
      if (mounted) setState(() => _pending = '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Home location',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text(
            'This is the city your trips start from.',
            style: TextStyle(color: ThColors.muted),
          ),
          const SizedBox(height: 16),
          for (final airport in homeAirports)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _CityRow(
                city: airport.$2,
                code: airport.$1,
                selected: widget.current == airport.$1,
                pending: _pending == airport.$1,
                onTap: () => _choose(airport.$1),
              ),
            ),
          if (_error.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(_error, style: const TextStyle(color: ThColors.primary)),
            if (_needsSignIn)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () {
                    final router = GoRouter.of(context);
                    Navigator.pop(context);
                    router.push('/login/user?next=${Uri.encodeComponent('/account')}');
                  },
                  child: const Text('Sign in'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _CityRow extends StatelessWidget {
  const _CityRow({
    required this.city,
    required this.code,
    required this.selected,
    required this.pending,
    required this.onTap,
  });

  final String city;
  final String code;
  final bool selected;
  final bool pending;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: pending ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? ThColors.primary.withValues(alpha: 0.08) : ThColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? ThColors.primary : ThColors.border,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                city,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            Text(code, style: const TextStyle(color: ThColors.muted, fontWeight: FontWeight.w600)),
            const SizedBox(width: 10),
            if (pending)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Icon(
                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                color: selected ? ThColors.primary : ThColors.muted,
              ),
          ],
        ),
      ),
    );
  }
}

String _homeCity(String code) {
  for (final airport in homeAirports) {
    if (airport.$1 == code) return airport.$2;
  }
  return code;
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle = '',
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? ThColors.primary : ThColors.foreground;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Pressable(
        onTap: onTap,
        scale: 0.98,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: ThColors.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: ThColors.border),
          ),
          child: Row(
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontWeight: FontWeight.w600, color: color)),
                    if (subtitle.isNotEmpty)
                      Text(subtitle, style: const TextStyle(color: ThColors.muted, fontSize: 12)),
                  ],
                ),
              ),
              if (!destructive) const Icon(Icons.chevron_right_rounded, color: ThColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
