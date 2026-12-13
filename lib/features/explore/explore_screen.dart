import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/content_repository.dart';
import '../../shared/models/glimpse.dart';
import '../../shared/models/person.dart';
import '../../shared/models/story.dart';
import '../../shared/widgets/motion.dart';
import '../trips/country_places.dart';
import '../trips/trip_destination.dart';

const _guestDestinationLimit = 3;
const _guestCreatorLimit = 3;
const _guestShortsLimit = 3;
const _destinationPreviewLimit = 4;
const _creatorPreviewLimit = 4;

class ExploreData {
  const ExploreData({
    required this.countries,
    required this.stories,
    required this.glimpses,
    required this.creators,
    this.me,
  });

  final List<CountryItem> countries;
  final List<Story> stories;
  final List<Glimpse> glimpses;
  final List<CreatorListItem> creators;
  final Person? me;
}

final exploreProvider = FutureProvider.family<ExploreData, String>((
  ref,
  countryCode,
) async {
  final repo = ref.watch(contentRepositoryProvider);
  final session = ref.watch(sessionProvider).value;
  final guest = session == null;

  final countries = await repo.loadEnabledCountries();
  final stories = await repo.loadStories();
  final glimpses = await repo.loadGlimpses(limit: 12);
  final me = guest ? null : await repo.loadMe();
  final creatorsPage = await repo.loadCreators(
    country: countryCode.isEmpty ? null : countryCode,
    limit: guest ? _guestCreatorLimit : 12,
  );

  return ExploreData(
    countries: countries,
    stories: stories,
    glimpses: glimpses,
    creators: creatorsPage.items,
    me: me,
  );
});

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  String _country = '';

  Future<void> _pickCountry(
    BuildContext context,
    List<CountryItem> countries,
  ) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
          children: [
            ListTile(
              leading: const Text('\u{1F30D}', style: TextStyle(fontSize: 22)),
              title: const Text('All countries'),
              trailing: _country.isEmpty
                  ? const Icon(Icons.check_rounded, color: ThColors.primary)
                  : null,
              onTap: () => Navigator.pop(context, ''),
            ),
            for (final c in countries)
              ListTile(
                leading: Text(
                  c.flag.isEmpty ? '\u{1F4CD}' : c.flag,
                  style: const TextStyle(fontSize: 22),
                ),
                title: Text(c.name),
                trailing: c.code == _country
                    ? const Icon(Icons.check_rounded, color: ThColors.primary)
                    : null,
                onTap: () => Navigator.pop(context, c.code),
              ),
          ],
        ),
      ),
    );
    if (picked != null) setState(() => _country = picked);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider).value;
    final guest = session == null;
    final async = ref.watch(exploreProvider(_country));
    final first = guest ? 'Wanderer' : session.firstName;

    return Scaffold(
      body: SafeArea(
        child: async.when(
          loading: () => const ThLoading(),
          error: (e, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(apiErrorMessage(e)),
            ),
          ),
          data: (data) {
            final code = _country.toUpperCase();
            final selected = data.countries.cast<CountryItem?>().firstWhere(
              (c) => c!.code.toUpperCase() == code,
              orElse: () => null,
            );
            final place = selected?.name ?? '';
            final visible = data.stories.where((story) {
              if (code.isEmpty) return true;
              final stored = story.destination.country;
              return stored.toUpperCase() == code ||
                  stored.toLowerCase() == place.toLowerCase();
            }).toList();
            final destinations =
                visible.where((s) => s.itineraries.isNotEmpty).toList()..sort(
                  (a, b) =>
                      b.itineraries.length.compareTo(a.itineraries.length),
                );
            final destinationPreview = destinations
                .take(guest ? _guestDestinationLimit : _destinationPreviewLimit)
                .toList();
            final shortPreview = data.glimpses
                .take(guest ? _guestShortsLimit : 6)
                .toList();
            final planner = session?.role != SessionRole.tcc;
            final places = planner
                ? placesInCountries(
                    data.countries,
                    data.stories,
                    onlyCountry: code,
                  )
                : const <CountryPlace>[];
            final creatorPreview = data.creators
                .take(guest ? _guestCreatorLimit : _creatorPreviewLimit)
                .toList();

            return RefreshIndicator(
              onRefresh: () async => ref.invalidate(exploreProvider(_country)),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  FadeSlideIn.index(
                    0,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              const ThLogo(height: 30),
                              _ProfileOrb(
                                name: first,
                                guest: guest,
                                avatarUrl: data.me?.avatarUrl ?? '',
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          // One line on every phone: shrink a little on narrow
                          // screens instead of wrapping.
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Let\'s plan your trip \u{1F9F3}',
                              maxLines: 1,
                              style: Theme.of(context).textTheme.headlineLarge
                                  ?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    height: 1.1,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  FadeSlideIn.index(
                    1,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                      child: _SearchPill(
                        place: place,
                        onSearch: () => context.go('/search'),
                        onPickCountry: () =>
                            _pickCountry(context, data.countries),
                      ),
                    ),
                  ),
                  FadeSlideIn.index(
                    2,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: SizedBox(
                        height: 104,
                        child: ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          scrollDirection: Axis.horizontal,
                          itemCount: data.countries.length + 1,
                          separatorBuilder: (_, _) => const SizedBox(width: 14),
                          itemBuilder: (context, index) {
                            if (index == 0) {
                              return _CountryBubble(
                                label: 'All',
                                emoji: '\u{1F30D}',
                                imageUrl: '',
                                selected: _country.isEmpty,
                                onTap: () => setState(() => _country = ''),
                              );
                            }
                            final c = data.countries[index - 1];
                            final cover = data.stories
                                .where(
                                  (st) =>
                                      st.destination.country.toUpperCase() ==
                                          c.code.toUpperCase() ||
                                      st.destination.country.toLowerCase() ==
                                          c.name.toLowerCase(),
                                )
                                .map((st) => st.coverUrl)
                                .firstWhere(
                                  (u) => u.isNotEmpty,
                                  orElse: () => '',
                                );
                            return _CountryBubble(
                              label: c.name,
                              emoji: c.flag,
                              imageUrl: cover,
                              selected: c.code.toUpperCase() == code,
                              onTap: () => setState(() => _country = c.code),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                  if (places.isNotEmpty)
                    FadeSlideIn.index(
                      3,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: SizedBox(
                          height: 104,
                          child: ListView.separated(
                            key: ValueKey('places-$code'),
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            scrollDirection: Axis.horizontal,
                            itemCount: places.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 14),
                            itemBuilder: (context, index) {
                              final item = places[index];
                              return _CountryBubble(
                                label: item.place.name,
                                emoji: item.country.flag,
                                imageUrl: item.coverUrl,
                                selected: false,
                                tooltip:
                                    'Plan a trip to ${item.place.name}, ${item.country.name}',
                                onTap: () {
                                  final target = planTripToPlace(item.place);
                                  context.push(
                                    guest ? signInThen(target) : target,
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  if (selected != null && planner)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                      child: OutlinedButton.icon(
                        onPressed: () {
                          final target = planTripInCountry(selected.code);
                          context.push(guest ? signInThen(target) : target);
                        },
                        icon: const Icon(Icons.luggage_outlined),
                        label: Text('Plan a trip in ${selected.name}'),
                      ),
                    ),
                  _SectionHeader(
                    title: 'Hues',
                    onViewAll: guest ? null : () => context.go('/hues'),
                  ),
                  SizedBox(
                    height: 180,
                    child: shortPreview.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 20),
                            child: Text(
                              'No hues yet.',
                              style: TextStyle(color: ThColors.muted),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            scrollDirection: Axis.horizontal,
                            itemCount: shortPreview.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 12),
                            itemBuilder: (context, index) {
                              final g = shortPreview[index];
                              return _HueCard(
                                glimpse: g,
                                onTap: () => context.go('/hues'),
                              );
                            },
                          ),
                  ),
                  _SectionHeader(
                    title: 'Top destinations',
                    onViewAll: guest
                        ? () => context.push('/login')
                        : () => context.push(
                            _country.isEmpty
                                ? '/destinations'
                                : '/destinations?country=$_country',
                          ),
                  ),
                  SizedBox(
                    height: 250,
                    child: destinationPreview.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Text(
                              place.isEmpty
                                  ? 'No destinations with itineraries yet.'
                                  : 'No itineraries in $place yet.',
                              style: const TextStyle(color: ThColors.muted),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            scrollDirection: Axis.horizontal,
                            itemCount: destinationPreview.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 12),
                            itemBuilder: (context, index) {
                              final story = destinationPreview[index];
                              return _StoryCard(
                                story: story,
                                onTap: () => context.push(
                                  '/stories/${story.creator.username}/${story.slug}',
                                ),
                              );
                            },
                          ),
                  ),
                  _SectionHeader(
                    title: 'Top creators',
                    onViewAll: guest
                        ? () => context.push('/login')
                        : () => context.push(
                            _country.isEmpty
                                ? '/creators'
                                : '/creators?country=$_country',
                          ),
                  ),
                  SizedBox(
                    height: 160,
                    child: creatorPreview.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 20),
                            child: Text(
                              'No creators yet.',
                              style: TextStyle(color: ThColors.muted),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            scrollDirection: Axis.horizontal,
                            itemCount: creatorPreview.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 12),
                            itemBuilder: (context, index) {
                              final creator = creatorPreview[index];
                              return _CreatorCard(
                                creator: creator,
                                onTap: () =>
                                    context.push('/u/${creator.username}'),
                              );
                            },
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
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.onViewAll});

  final String title;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleLarge),
          ),
          if (onViewAll != null)
            TextButton(onPressed: onViewAll, child: const Text('View all')),
        ],
      ),
    );
  }
}

class _StoryCard extends StatelessWidget {
  const _StoryCard({required this.story, required this.onTap});

  final Story story;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final plans = story.itineraries.length;
    final place = [
      story.destination.name,
      story.destination.country,
    ].where((e) => e.isNotEmpty).join(', ');
    return Pressable(
      onTap: onTap,
      child: Container(
        width: 250,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: ThColors.card,
          borderRadius: BorderRadius.circular(28),
          boxShadow: ThShadows.soft,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: CachedNetworkImage(
                      imageUrl: mediaUrl(story.coverUrl),
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) =>
                          Container(color: ThColors.border),
                    ),
                  ),
                  Positioned(
                    left: 10,
                    top: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.route_rounded,
                            size: 14,
                            color: ThColors.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '$plans ${plans == 1 ? 'plan' : 'plans'}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 4, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          story.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          place,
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
                  const SizedBox(width: 8),
                  Container(
                    width: 38,
                    height: 38,
                    decoration: const BoxDecoration(
                      color: ThColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.north_east_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileOrb extends StatelessWidget {
  const _ProfileOrb({
    required this.name,
    required this.guest,
    required this.avatarUrl,
  });

  final String name;
  final bool guest;
  final String avatarUrl;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: () => context.go(guest ? '/login' : '/account'),
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: const BoxDecoration(
          color: ThColors.primary,
          shape: BoxShape.circle,
        ),
        child: CircleAvatar(
          radius: 22,
          backgroundColor: ThColors.card,
          backgroundImage: avatarUrl.isEmpty
              ? null
              : CachedNetworkImageProvider(mediaUrl(avatarUrl)),
          child: avatarUrl.isEmpty
              ? Text(
                  name.isEmpty ? '?' : name[0].toUpperCase(),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: ThColors.foreground,
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

class _SearchPill extends StatelessWidget {
  const _SearchPill({
    required this.place,
    required this.onSearch,
    required this.onPickCountry,
  });

  final String place;
  final VoidCallback onSearch;
  final VoidCallback onPickCountry;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
      decoration: BoxDecoration(
        color: ThColors.card,
        borderRadius: BorderRadius.circular(99),
        boxShadow: ThShadows.soft,
      ),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onSearch,
              child: const Row(
                children: [
                  Icon(Icons.search_rounded, color: ThColors.muted),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Search destination',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: ThColors.muted),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Pressable(
            onTap: onPickCountry,
            scale: 0.95,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 150),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: ThColors.primary,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.location_on_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      place.isEmpty ? 'Anywhere' : place,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CountryBubble extends StatelessWidget {
  const _CountryBubble({
    required this.label,
    required this.emoji,
    required this.imageUrl,
    required this.selected,
    required this.onTap,
    this.tooltip,
  });

  final String label;
  final String emoji;
  final String imageUrl;
  final bool selected;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Semantics(
        button: true,
        label: tooltip,
        child: SizedBox(
          width: 72,
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? ThColors.primary : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: ClipOval(
                  child: SizedBox(
                    width: 60,
                    height: 60,
                    child: imageUrl.isEmpty
                        ? Container(
                            color: ThColors.card,
                            alignment: Alignment.center,
                            child: Text(
                              emoji.isEmpty ? '\u{1F4CD}' : emoji,
                              style: const TextStyle(fontSize: 28),
                            ),
                          )
                        : CachedNetworkImage(
                            imageUrl: mediaUrl(imageUrl),
                            fit: BoxFit.cover,
                            errorWidget: (_, _, _) =>
                                Container(color: ThColors.border),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? ThColors.primary : ThColors.foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HueCard extends StatelessWidget {
  const _HueCard({required this.glimpse, required this.onTap});

  final Glimpse glimpse;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: SizedBox(
        width: 120,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: CachedNetworkImage(
                  imageUrl: mediaUrl(glimpse.posterUrl),
                  fit: BoxFit.cover,
                  width: double.infinity,
                  errorWidget: (_, _, _) => Container(color: ThColors.border),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              glimpse.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreatorCard extends StatelessWidget {
  const _CreatorCard({required this.creator, required this.onTap});

  final CreatorListItem creator;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: SizedBox(
        width: 140,
        child: Column(
          children: [
            CircleAvatar(
              radius: 40,
              backgroundImage: creator.avatarUrl.isEmpty
                  ? null
                  : CachedNetworkImageProvider(mediaUrl(creator.avatarUrl)),
              child: creator.avatarUrl.isEmpty
                  ? Text(
                      creator.displayName.isEmpty
                          ? '?'
                          : creator.displayName[0],
                    )
                  : null,
            ),
            const SizedBox(height: 8),
            Text(
              creator.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(
              '@${creator.username}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: ThColors.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
