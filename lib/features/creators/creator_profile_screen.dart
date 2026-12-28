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
import '../account/travel_picks.dart';
import '../onboarding/waitlist_screen.dart';
import '../orders/orders_repository.dart';
import 'creator_marks.dart';
import 'creator_shelves.dart';
import 'creator_travels.dart';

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
      // The card says the name, beside the face.
      title: page.value == null ? '@$username' : '',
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
    String countryName(String code) {
      final c = countries
          .where((c) => c.code.toUpperCase() == code.toUpperCase())
          .firstOrNull;
      return c == null ? code.toUpperCase() : '${c.name} ${c.flag}'.trim();
    }

    final links = person.socials.where((s) => s.url.isNotEmpty).toList();
    return [
      _Header(
        person: person,
        from: person.country.isEmpty ? '' : countryName(person.country),
        links: links,
        isOwn: isOwn,
      ),
      if (person.isCreator && (isOwn || person.countriesTraveled.isNotEmpty))
        CreatorBeen(person: person, isOwn: isOwn),
      if (person.isCreator)
        CreatorShelves(
          username: person.username,
          name: person.displayName,
          isOwn: isOwn,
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
    required this.isOwn,
  });

  final Person person;
  final String from;
  final List<SocialLink> links;

  final bool isOwn;

  @override
  Widget build(BuildContext context) {
    // More of them would not fit next to the face.
    final beside = links.isNotEmpty && links.length <= 3;
    final seed = person.username.isEmpty ? person.displayName : person.username;
    return HueCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 188,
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
                    decoration: BoxDecoration(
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
                if (beside)
                  Positioned(
                    right: 16,
                    bottom: 0,
                    child: SocialRow(
                      links: links,
                      onOpen: (l) => _open(context, l),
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
                Text(person.displayName, style: Hue.display(26)),
                const SizedBox(height: 2),
                Text(
                  [
                    '@${person.username}',
                    if (from.isNotEmpty) 'From $from',
                  ].join(' · '),
                  style: Hue.body(14, color: Hue.muted),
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
                  const SizedBox(height: 14),
                  CreatorExplores(person: person),
                ] else if (isOwn && person.isCreator) ...[
                  const SizedBox(height: 6),
                  TextButton.icon(
                    onPressed: () => pickInterests(context, person),
                    style: TextButton.styleFrom(
                      foregroundColor: Hue.link,
                      padding: EdgeInsets.zero,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: Text(
                      'Add how you explore',
                      style: Hue.body(
                        14,
                        weight: FontWeight.w700,
                        color: Hue.link,
                      ),
                    ),
                  ),
                ],
                if (!beside && links.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  SocialRow(links: links, onOpen: (l) => _open(context, l)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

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
