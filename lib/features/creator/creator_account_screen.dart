import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api_client.dart';
import '../../core/env.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../features/auth/auth_repository.dart';
import '../../shared/models/person.dart';
import '../../shared/widgets/motion.dart';
import '../account/account_screen.dart';

/// What a profile is still missing before the public page looks finished.
List<(String, bool)> creatorProfileChecklist(Person person) => [
  ('Profile photo', person.avatarUrl.isNotEmpty),
  ('Cover picture', person.coverUrl.isNotEmpty),
  ('Headline', person.headline.trim().isNotEmpty),
  ('About you', person.bio.trim().length >= 20),
  ('Introduction video', person.introVideoUrl.isNotEmpty),
  ('A link to your channel or site', person.socials.isNotEmpty),
];

String creatorPageUrl(String username) => '${AppEnv.webBaseUrl}/u/$username';

/// The creator's Profile tab (`/creator-account`).
class CreatorAccountScreen extends ConsumerWidget {
  const CreatorAccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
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
            if (person == null) {
              return ThEmptyState(
                icon: Icons.lock_outline_rounded,
                title: 'Sign in again',
                message: 'The saved sign-in expired, so your profile could not be loaded.',
                action: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(180, 48),
                  ),
                  onPressed: () => context.push('/login/tcc'),
                  child: const Text('Sign in'),
                ),
              );
            }
            final username = person.username.isNotEmpty
                ? person.username
                : session?.username ?? '';
            final missing = creatorProfileChecklist(person)
                .where((e) => !e.$2)
                .toList();
            var i = 0;
            Widget stagger(Widget child) =>
                FadeSlideIn.index(i++, child: child);
            return RefreshIndicator(
              onRefresh: () async => ref.invalidate(meProvider),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
                children: [
                  stagger(
                    Row(
                      children: [
                        Text(
                          'Profile',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => context.push('/account/edit'),
                          child: const Text('Edit'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  stagger(_ProfileCard(person: person, username: username)),
                  if (person.hidden) ...[
                    const SizedBox(height: 12),
                    stagger(
                      _Banner(
                        icon: Icons.visibility_off_outlined,
                        text: 'Your profile is hidden. Travelers cannot see your page or stories.',
                        action: 'Change',
                        onTap: () => context.push('/account/settings'),
                      ),
                    ),
                  ],
                  if (missing.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    stagger(
                      _Banner(
                        icon: Icons.auto_awesome_outlined,
                        text:
                            'Finish your page: ${missing.map((e) => e.$1.toLowerCase()).join(', ')}.',
                        action: 'Add',
                        onTap: () => context.push('/account/edit'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  stagger(
                    _Tile(
                      icon: Icons.edit_outlined,
                      title: 'Edit profile',
                      subtitle: 'Photo, cover, intro video, bio, links',
                      onTap: () => context.push('/account/edit'),
                    ),
                  ),
                  stagger(
                    _Tile(
                      icon: Icons.sell_outlined,
                      title: 'Services and prices',
                      subtitle: 'DMs, calls, custom itineraries',
                      onTap: () => context.push('/creator/services'),
                    ),
                  ),
                  stagger(
                    _Tile(
                      icon: Icons.schedule_rounded,
                      title: 'Call hours',
                      subtitle: 'When you take calls, and time off',
                      onTap: () => context.push('/creator/hours'),
                    ),
                  ),
                  stagger(
                    _Tile(
                      icon: Icons.storefront_outlined,
                      title: 'My storefront',
                      subtitle: 'See your page the way travelers do',
                      onTap: () => context.go('/storefront/profile'),
                    ),
                  ),
                  if (username.isNotEmpty)
                    stagger(
                      _Tile(
                        icon: Icons.ios_share_rounded,
                        title: 'Share my page',
                        subtitle: creatorPageUrl(username)
                            .replaceFirst(RegExp(r'^https?://'), ''),
                        onTap: () => Share.share(
                          'Plan your next trip with my stories on Travelhues: ${creatorPageUrl(username)}',
                        ),
                      ),
                    ),
                  stagger(
                    _Tile(
                      icon: Icons.manage_accounts_outlined,
                      title: 'Account settings',
                      subtitle: 'Visibility, password, disable or delete',
                      onTap: () => context.push('/account/settings'),
                    ),
                  ),
                  stagger(
                    _Tile(
                      icon: Icons.explore_outlined,
                      title: 'How Travelhues works',
                      subtitle: 'Replay the quick tour',
                      onTap: () => context.push('/intro'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  stagger(
                    _Tile(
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
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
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

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.person, required this.username});

  final Person person;
  final String username;

  @override
  Widget build(BuildContext context) {
    final avatar = mediaUrl(person.avatarUrl);
    final cover = mediaUrl(person.coverUrl);
    final name = person.displayName.isEmpty ? username : person.displayName;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: ThColors.card,
        borderRadius: BorderRadius.circular(28),
        boxShadow: ThShadows.soft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 96,
            width: double.infinity,
            child: cover.isEmpty
                ? Container(color: ThColors.primary.withValues(alpha: 0.08))
                : CachedNetworkImage(imageUrl: cover, fit: BoxFit.cover),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Transform.translate(
                  offset: const Offset(0, -32),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Hero(
                        tag: 'avatar-$username',
                        child: CircleAvatar(
                          radius: 40,
                          backgroundColor: ThColors.card,
                          child: CircleAvatar(
                            radius: 37,
                            backgroundColor: ThColors.background,
                            backgroundImage: avatar.isEmpty
                                ? null
                                : CachedNetworkImageProvider(avatar),
                            child: avatar.isEmpty
                                ? Text(
                                    name.isEmpty ? '?' : name[0].toUpperCase(),
                                    style: const TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  )
                                : null,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (person.introVideoUrl.isNotEmpty)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              Icon(
                                Icons.play_circle_fill_rounded,
                                size: 16,
                                color: ThColors.primary,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Intro video',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: ThColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                Transform.translate(
                  offset: const Offset(0, -22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      if (username.isNotEmpty)
                        Text(
                          '@$username',
                          style: const TextStyle(color: ThColors.muted),
                        ),
                      if (person.headline.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          person.headline,
                          style: const TextStyle(height: 1.4),
                        ),
                      ],
                    ],
                  ),
                ),
                Row(
                  children: [
                    _Count(value: person.storyCount, label: 'Stories'),
                    _Count(value: person.spotCount, label: 'Finds'),
                    _Count(value: person.itineraryCount, label: 'Plans'),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          '$value',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        Text(
          label,
          style: const TextStyle(color: ThColors.muted, fontSize: 12),
        ),
      ],
    ),
  );
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.text,
    required this.action,
    required this.onTap,
  });

  final IconData icon;
  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
      decoration: BoxDecoration(
        color: ThColors.primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(icon, color: ThColors.primary, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
          ),
          TextButton(onPressed: onTap, child: Text(action)),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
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
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: ThColors.muted,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              if (!destructive)
                const Icon(Icons.chevron_right_rounded, color: ThColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
