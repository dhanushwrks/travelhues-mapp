import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/models/person.dart';
import '../../shared/models/story.dart';
import '../../shared/people_repository.dart';
import '../../shared/stock_covers.dart';
import '../onboarding/waitlist_screen.dart';
import '../orders/orders_repository.dart';
import 'creator_shelves.dart';

final profileProvider = FutureProvider.autoDispose.family<Person?, String>((
  ref,
  username,
) {
  // Re-fetch when the signed-in user changes so hidden/own pages resolve correctly.
  ref.watch(sessionProvider);
  return ref.watch(peopleRepositoryProvider).loadProfile(username);
});

/// Someone's public page (`/u/:username`): who they are, then what they offer.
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
    final page = ref.watch(profileProvider(username));
    final session = ref.watch(sessionProvider).value;
    final isOwn = session != null && session.username == username;
    return HuePage(
      back: !embedded,
      onBack: () => context.canPop() ? context.pop() : context.go('/'),
      title: page.value?.displayName ?? '@$username',
      titleScrolls: true,
      actions: [
        if (isOwn)
          HueRoundButton(
            icon: Icons.edit_outlined,
            label: 'Edit profile',
            onTap: () => context.push('/account/edit'),
          ),
      ],
      onRefresh: () async {
        ref.invalidate(creatorPageProvider(username));
        ref.invalidate(profileProvider(username));
        // What went wrong is shown on the page itself.
        await ref
            .read(profileProvider(username).future)
            .then((_) {}, onError: (_) {});
      },
      children: page.when(
        skipLoadingOnReload: true,
        loading: () => const [HueLoading(height: 280), HueLoading(height: 160)],
        error: (e, _) => [
          HueError(
            error: e,
            onRetry: () => ref.invalidate(profileProvider(username)),
          ),
        ],
        data: (person) => person == null
            ? [
                HueCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('No such page', style: Hue.display(20)),
                      const SizedBox(height: 4),
                      Text(
                        '@$username is not on Travelhues, or has hidden the page.',
                        style: Hue.body(14, color: Hue.muted, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ]
            : _body(context, ref, person, isOwn),
      ),
    );
  }

  List<Widget> _body(
    BuildContext context,
    WidgetRef ref,
    Person person,
    bool isOwn,
  ) {
    final countries =
        ref.watch(allCountriesProvider).value ?? const <CountryItem>[];
    String countryName(String code) =>
        countries
            .where((c) => c.code.toUpperCase() == code.toUpperCase())
            .firstOrNull
            ?.name ??
        code.toUpperCase();
    final links = person.socials.where((s) => s.url.isNotEmpty).toList();
    return [
      _Header(
        person: person,
        from: person.country.isEmpty ? '' : countryName(person.country),
        links: links,
      ),
      if (person.isCreator)
        CreatorShelves(
          username: person.username,
          name: person.displayName,
          isOwn: isOwn,
        ),
      if (person.countriesTraveled.isNotEmpty)
        HueCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                person.countriesTraveled.length == 1
                    ? 'Been to 1 country'
                    : 'Been to ${person.countriesTraveled.length} countries',
                style: Hue.body(15, weight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                person.countriesTraveled.map(countryName).join(', '),
                style: Hue.body(14, color: Hue.muted, height: 1.5),
              ),
            ],
          ),
        ),
      if (person.stories.isNotEmpty) ...[
        const HueSectionHeader('Stories'),
        for (final story in person.stories)
          StoryTile(
            story: story,
            onTap: () => context.push(
              '/stories/${story.creator.username.isEmpty ? person.username : story.creator.username}/${story.slug}',
            ),
          ),
      ],
    ];
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.person,
    required this.from,
    required this.links,
  });

  final Person person;
  final String from;
  final List<SocialLink> links;

  @override
  Widget build(BuildContext context) {
    final seed = person.username.isEmpty ? person.displayName : person.username;
    return HueCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 176,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 136,
                  child: person.coverUrl.trim().isEmpty
                      ? StockArt(stockCoverUrl(seed))
                      : StockArt(
                          person.coverUrl,
                          fallback: StockArt(stockCoverUrl(seed)),
                        ),
                ),
                Positioned(
                  left: 16,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Hue.white,
                      shape: BoxShape.circle,
                    ),
                    child: HueAvatar(
                      name: person.displayName,
                      image: person.avatarUrl,
                      size: 80,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    '@${person.username}',
                    if (from.isNotEmpty) 'From $from',
                  ].join(' · '),
                  style: Hue.body(13, color: Hue.muted),
                ),
                if (person.headline.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    person.headline,
                    style: Hue.body(16, weight: FontWeight.w700, height: 1.35),
                  ),
                ],
                if (person.bio.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    person.bio,
                    style: Hue.body(14, color: Hue.ink2, height: 1.5),
                  ),
                ],
                if (person.hobbies.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final hobby in person.hobbies)
                        HueBadge(hobby, bg: Hue.mint, fg: Hue.green),
                    ],
                  ),
                ],
                if (links.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final link in links)
                        HueButton(
                          _linkName(link),
                          secondary: true,
                          expand: false,
                          icon: _linkIcons[link.platform] ?? Icons.link_rounded,
                          onPressed: () => _open(context, link),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static const _linkIcons = {
    'instagram': Icons.camera_alt_outlined,
    'youtube': Icons.play_circle_outline,
    'facebook': Icons.facebook_outlined,
    'linkedin': Icons.work_outline,
    'website': Icons.language_rounded,
  };

  static String _linkName(SocialLink link) => switch (link.platform) {
    '' => 'Link',
    'youtube' => 'YouTube',
    'linkedin' => 'LinkedIn',
    final p => p[0].toUpperCase() + p.substring(1),
  };

  Future<void> _open(BuildContext context, SocialLink link) async {
    final uri = Uri.tryParse(
      link.url.startsWith('http') ? link.url : 'https://${link.url}',
    );
    var opened = false;
    try {
      opened =
          uri != null &&
          await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Said below.
    }
    if (!opened && context.mounted) {
      hueToast(context, 'Could not open the link');
    }
  }
}

/// Story card used on profiles, the studio and saved lists.
class StoryTile extends StatelessWidget {
  const StoryTile({
    super.key,
    required this.story,
    required this.onTap,
    this.trailing,
  });

  final Story story;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: EdgeInsets.zero,
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: 160, child: StockArt(story.coverUrl)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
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
                      style: Hue.body(16, weight: FontWeight.w700, height: 1.3),
                    ),
                    if (story.destination.name.isNotEmpty)
                      Text(
                        story.destination.name,
                        style: Hue.body(13, color: Hue.muted),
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
  );
}
