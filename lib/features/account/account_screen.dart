import 'package:cached_network_image/cached_network_image.dart';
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
import '../../shared/widgets/motion.dart';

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
                    stagger(_AirportCard(airport: person?.homeAirport ?? '')),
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
                        onTap: () => context.push('/account/edit'),
                      ),
                    ),
                  ],
                  stagger(
                    _ActionTile(
                      icon: Icons.flight_takeoff_rounded,
                      title: 'Flight deals',
                      subtitle: 'Fares in rupees from your city',
                      onTap: () => context.push('/deals'),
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
  const _AirportCard({required this.airport});

  final String airport;

  @override
  Widget build(BuildContext context) {
    final set = airport.isNotEmpty;
    return Pressable(
      onTap: () => context.push('/account/edit'),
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
              child: Text(
                set
                    ? 'Home airport: ${airport.toUpperCase()}'
                    : 'Set your home airport to see fares from your city',
                style: const TextStyle(fontWeight: FontWeight.w600, height: 1.35),
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: ThColors.muted),
          ],
        ),
      ),
    );
  }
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
