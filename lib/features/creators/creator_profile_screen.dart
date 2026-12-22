import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/models/person.dart';
import '../../shared/models/story.dart';
import '../../shared/people_repository.dart';
import '../../shared/stock_covers.dart';
import '../../shared/widgets/motion.dart';
import '../onboarding/waitlist_screen.dart';
import '../orders/orders_repository.dart';
import 'creator_shelves.dart';

final profileProvider =
    FutureProvider.autoDispose.family<Person?, String>((ref, username) {
  // Re-fetch when the signed-in user changes so hidden/own pages resolve correctly.
  ref.watch(sessionProvider);
  return ref.watch(peopleRepositoryProvider).loadProfile(username);
});

/// Public creator page: cover, bio, stats, links and stories.
class CreatorProfileScreen extends ConsumerWidget {
  const CreatorProfileScreen({
    super.key,
    required this.username,
    this.embedded = false,
  });

  final String username;

  /// True when shown as a tab of the creator shell (no back button).
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(profileProvider(username));
    final session = ref.watch(sessionProvider).value;
    final isOwn = session != null && session.username == username;

    return Scaffold(
      body: async.when(
        loading: () => SafeArea(
          child: Column(
            children: [
              if (!embedded)
                Align(
                  alignment: Alignment.centerLeft,
                  child: BackButton(onPressed: () => _leave(context)),
                ),
              const Expanded(child: ThLoading(rows: 3)),
            ],
          ),
        ),
        error: (e, _) => SafeArea(
          child: ThEmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Could not load this page',
            message: apiErrorMessage(e),
            action: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(140, 48)),
              onPressed: () => ref.invalidate(profileProvider(username)),
              child: const Text('Try again'),
            ),
          ),
        ),
        data: (person) {
          if (person == null) {
            return SafeArea(
              child: ThEmptyState(
                icon: Icons.person_search_rounded,
                title: 'Profile not found',
                message: '@$username is not on Travelhues, or the page is hidden.',
                action: embedded
                    ? null
                    : TextButton(
                        onPressed: () => _leave(context),
                        child: const Text('Go back'),
                      ),
              ),
            );
          }
          return _ProfileBody(
            person: person,
            isOwn: isOwn,
            embedded: embedded,
            onRefresh: () async {
              ref.invalidate(profileProvider(username));
              ref.invalidate(creatorPageProvider(username));
            },
          );
        },
      ),
    );
  }

  void _leave(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }
}

class _ProfileBody extends ConsumerWidget {
  const _ProfileBody({
    required this.person,
    required this.isOwn,
    required this.embedded,
    required this.onRefresh,
  });

  final Person person;
  final bool isOwn;
  final bool embedded;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final countries = ref.watch(allCountriesProvider).value ?? const <CountryItem>[];
    String countryName(String code) {
      for (final c in countries) {
        if (c.code.toUpperCase() == code.toUpperCase()) {
          return c.flag.isEmpty ? c.name : '${c.flag} ${c.name}';
        }
      }
      return code.toUpperCase();
    }

    final seed =
        person.username.isEmpty ? person.displayName : person.username;
    final cover = resolveCoverUrl(person.coverUrl, seed: seed);
    final stockFallback = stockCoverUrl(seed);
    final avatar = mediaUrl(person.avatarUrl);
    final stories = person.stories;
    final hasIntro = person.introVideoUrl.trim().isNotEmpty;

    const coverHeight = 220.0;
    const avatarRadius = 44.0;
    const avatarOverlap = 48.0;
    final avatarSize = (avatarRadius + 3 + 4) * 2;

    return RefreshIndicator(
      onRefresh: onRefresh,
      edgeOffset: 120,
      child: CustomScrollView(
        clipBehavior: Clip.none,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        slivers: [
          // Cover, avatar, and intro copy stay in one sliver so the avatar is
          // never clipped at a sliver boundary above or below.
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: coverHeight + avatarSize - avatarOverlap,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: coverHeight,
                        child: _ProfileCover(
                          url: cover,
                          fallbackUrl: stockFallback,
                        ),
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: coverHeight,
                        child: const IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0x66000000),
                                  Colors.transparent,
                                  Color(0x55000000),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (!embedded)
                        Positioned(
                          top: MediaQuery.paddingOf(context).top + 8,
                          left: 8,
                          child: _GlassButton(
                            icon: Icons.arrow_back_rounded,
                            onTap: () => context.canPop()
                                ? context.pop()
                                : context.go('/'),
                          ),
                        ),
                      if (isOwn)
                        Positioned(
                          top: MediaQuery.paddingOf(context).top + 8,
                          right: 8,
                          child: _GlassButton(
                            icon: Icons.edit_outlined,
                            onTap: () => context.push('/account/edit'),
                          ),
                        ),
                      Positioned(
                        left: 20,
                        top: coverHeight - avatarOverlap,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color:
                                hasIntro ? ThColors.primary : ThColors.background,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: ThColors.background,
                              width: 4,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: ThColors.foreground
                                    .withValues(alpha: 0.28),
                                blurRadius: 18,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: CircleAvatar(
                            radius: avatarRadius,
                            backgroundColor: ThColors.card,
                            backgroundImage: avatar.isEmpty
                                ? null
                                : CachedNetworkImageProvider(avatar),
                            child: avatar.isEmpty
                                ? Text(
                                    person.displayName.isEmpty
                                        ? '?'
                                        : person.displayName[0].toUpperCase(),
                                    style: const TextStyle(
                                      color: ThColors.foreground,
                                      fontSize: 30,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  )
                                : null,
                          ),
                        ),
                      ),
                      if (isOwn)
                        Positioned(
                          right: 20,
                          top: coverHeight + 8,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(120, 44),
                            ),
                            onPressed: () => context.push('/account/edit'),
                            child: const Text('Edit profile'),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 80),
                          child: Text(
                            person.displayName,
                            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.3,
                                ),
                          ),
                        ),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 120),
                          child: Text(
                            [
                              '@${person.username}',
                              if (person.country.isNotEmpty) countryName(person.country),
                            ].join('  ·  '),
                            style: const TextStyle(color: ThColors.muted),
                          ),
                        ),
                        if (person.headline.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          FadeSlideIn(
                            delay: const Duration(milliseconds: 160),
                            child: Text(
                              person.headline,
                              style: const TextStyle(fontWeight: FontWeight.w600, height: 1.4),
                            ),
                          ),
                        ],
                        if (person.bio.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          FadeSlideIn(
                            delay: const Duration(milliseconds: 200),
                            child: Text(person.bio, style: const TextStyle(height: 1.55)),
                          ),
                        ],
                        const SizedBox(height: 18),
                        FadeSlideIn(
                          delay: const Duration(milliseconds: 240),
                          child: _StatsRow(
                            stories: person.storyCount == 0 ? stories.length : person.storyCount,
                            finds: person.spotCount,
                            plans: person.itineraryCount,
                          ),
                        ),
                        if (person.socials.any((s) => s.url.isNotEmpty)) ...[
                          const SizedBox(height: 16),
                          FadeSlideIn(
                            delay: const Duration(milliseconds: 280),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final link in person.socials.where((s) => s.url.isNotEmpty))
                                  _SocialPill(link: link),
                              ],
                            ),
                          ),
                        ],
                        if (person.hobbies.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          FadeSlideIn(
                            delay: const Duration(milliseconds: 320),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final hobby in person.hobbies)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: ThColors.primary.withValues(alpha: 0.09),
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Text(
                                      hobby,
                                      style: const TextStyle(
                                        color: ThColors.primary,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                        if (person.countriesTraveled.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          FadeSlideIn(
                            delay: const Duration(milliseconds: 360),
                            child: _CountriesTraveled(
                              labels: person.countriesTraveled.map(countryName).toList(),
                            ),
                          ),
                        ],
                      const SizedBox(height: 24),
                      if (person.isCreator)
                        CreatorShelves(
                          username: person.username,
                          name: person.displayName,
                          isOwn: isOwn,
                        ),
                      Text(
                        'Stories',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (stories.isEmpty)
            SliverToBoxAdapter(
              child: ThEmptyState(
                icon: Icons.menu_book_outlined,
                title: isOwn ? 'No stories yet' : 'No stories to show yet',
                message: isOwn ? 'Your first story will appear here.' : 'Check back soon.',
                action: isOwn
                    ? FilledButton(
                        style: FilledButton.styleFrom(minimumSize: const Size(180, 48)),
                        onPressed: () => context.push('/studio/new'),
                        child: const Text('Write a story'),
                      )
                    : null,
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
              sliver: SliverList.separated(
                itemCount: stories.length,
                separatorBuilder: (_, _) => const SizedBox(height: 14),
                itemBuilder: (context, index) => FadeSlideIn.index(
                  index,
                  child: StoryTile(
                    story: stories[index],
                    onTap: () => context.push(
                      '/stories/${stories[index].creator.username.isEmpty ? person.username : stories[index].creator.username}/${stories[index].slug}',
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ProfileCover extends StatelessWidget {
  const _ProfileCover({required this.url, required this.fallbackUrl});

  final String url;
  final String fallbackUrl;

  @override
  Widget build(BuildContext context) {
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      fadeInDuration: ThMotion.slow,
      placeholder: (_, _) => Container(color: ThColors.border),
      errorWidget: (_, _, _) => CachedNetworkImage(
        imageUrl: fallbackUrl == url ? stockCoverFallbackUrl(url) : fallbackUrl,
        fit: BoxFit.cover,
        placeholder: (_, _) => Container(color: ThColors.border),
        errorWidget: (_, _, _) => CachedNetworkImage(
          imageUrl: stockCoverFallbackUrl(url),
          fit: BoxFit.cover,
          errorWidget: (_, _, _) => Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFFE12E2F), Color(0xFF7B1B28)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.38),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.stories, required this.finds, required this.plans});

  final int stories;
  final int finds;
  final int plans;

  @override
  Widget build(BuildContext context) {
    Widget stat(int value, String label) => Expanded(
          child: Column(
            children: [
              TweenAnimationBuilder<int>(
                tween: IntTween(begin: 0, end: value),
                duration: ThMotion.slow,
                curve: ThMotion.outExpo,
                builder: (_, v, _) => Text(
                  '$v',
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(color: ThColors.muted, fontSize: 12)),
            ],
          ),
        );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: ThColors.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: ThColors.border),
      ),
      child: Row(
        children: [
          stat(stories, 'Stories'),
          Container(width: 1, height: 28, color: ThColors.border),
          stat(finds, 'Finds'),
          Container(width: 1, height: 28, color: ThColors.border),
          stat(plans, 'Plans'),
        ],
      ),
    );
  }
}

class _SocialPill extends StatelessWidget {
  const _SocialPill({required this.link});

  final SocialLink link;

  static const _icons = {
    'instagram': Icons.camera_alt_outlined,
    'youtube': Icons.play_circle_outline,
    'facebook': Icons.facebook_outlined,
    'linkedin': Icons.work_outline,
    'website': Icons.language_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final label = link.platform.isEmpty
        ? 'Link'
        : link.platform[0].toUpperCase() + link.platform.substring(1);
    return Pressable(
      onTap: () {
        final uri = Uri.tryParse(link.url.startsWith('http') ? link.url : 'https://${link.url}');
        if (uri != null) launchUrl(uri, mode: LaunchMode.externalApplication);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: ThColors.card,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: ThColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_icons[link.platform] ?? Icons.link_rounded, size: 16),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

class _CountriesTraveled extends StatelessWidget {
  const _CountriesTraveled({required this.labels});

  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${labels.length} ${labels.length == 1 ? 'country' : 'countries'} travelled',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Text(labels.join('   '), style: const TextStyle(color: ThColors.muted, height: 1.6)),
      ],
    );
  }
}

/// Story card used on profiles, the studio and saved lists.
class StoryTile extends StatelessWidget {
  const StoryTile({super.key, required this.story, required this.onTap, this.trailing});

  final Story story;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final cover = mediaUrl(story.coverUrl);
    return Pressable(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: ThColors.card,
          borderRadius: BorderRadius.circular(24),
          boxShadow: ThShadows.soft,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: cover.isEmpty
                  ? Container(color: ThColors.border)
                  : CachedNetworkImage(
                      imageUrl: cover,
                      fit: BoxFit.cover,
                      fadeInDuration: ThMotion.slow,
                      placeholder: (_, _) => Container(color: ThColors.border),
                      errorWidget: (_, _, _) => Container(color: ThColors.border),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          story.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, height: 1.25),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          [
                            if (story.destination.name.isNotEmpty) story.destination.name,
                            '${story.spots.length} finds',
                            '${story.itineraries.length} plans',
                          ].join('  ·  '),
                          style: const TextStyle(color: ThColors.muted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
