import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/content_repository.dart';
import '../../shared/models/glimpse.dart';
import '../../shared/models/person.dart';
import '../../shared/models/story.dart';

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
    required this.deals,
    required this.creators,
    this.me,
  });

  final List<CountryItem> countries;
  final List<Story> stories;
  final List<Glimpse> glimpses;
  final List<FlightDeal> deals;
  final List<CreatorListItem> creators;
  final Person? me;
}

final exploreProvider =
    FutureProvider.family<ExploreData, String>((ref, countryCode) async {
  final repo = ref.watch(contentRepositoryProvider);
  final session = ref.watch(sessionProvider).value;
  final guest = session == null;

  final countries = await repo.loadEnabledCountries();
  final stories = await repo.loadStories();
  final glimpses = await repo.loadGlimpses(limit: 12);
  final me = guest ? null : await repo.loadMe();
  final homeAirport = me?.homeAirport.toUpperCase() ?? '';
  final deals = guest
      ? <FlightDeal>[]
      : await repo.loadFlightDeals(origin: homeAirport.isEmpty ? null : homeAirport, limit: 4);
  final creators = await repo.loadCreators(
    country: countryCode.isEmpty ? null : countryCode,
    limit: guest ? _guestCreatorLimit : 12,
  );

  return ExploreData(
    countries: countries,
    stories: stories,
    glimpses: glimpses,
    deals: deals,
    creators: creators,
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

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider).value;
    final guest = session == null;
    final async = ref.watch(exploreProvider(_country));
    final first = guest ? 'Wanderer' : session.firstName;

    return Scaffold(
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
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
            final destinations = visible
                .where((s) => s.itineraries.isNotEmpty)
                .toList()
              ..sort((a, b) => b.itineraries.length.compareTo(a.itineraries.length));
            final destinationPreview = destinations
                .take(guest ? _guestDestinationLimit : _destinationPreviewLimit)
                .toList();
            final shortPreview =
                data.glimpses.take(guest ? _guestShortsLimit : 6).toList();
            final creatorPreview = data.creators
                .take(guest ? _guestCreatorLimit : _creatorPreviewLimit)
                .toList();

            return RefreshIndicator(
              onRefresh: () async => ref.invalidate(exploreProvider(_country)),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hi, $first',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Where are you wandering today?',
                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                color: ThColors.muted,
                              ),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: _country.isEmpty ? '' : _country,
                          decoration: const InputDecoration(
                            labelText: 'Country',
                          ),
                          items: [
                            const DropdownMenuItem(value: '', child: Text('All countries')),
                            ...data.countries.map(
                              (c) => DropdownMenuItem(
                                value: c.code,
                                child: Text('${c.flag.isEmpty ? '' : '${c.flag} '}${c.name}'),
                              ),
                            ),
                          ],
                          onChanged: (value) => setState(() => _country = value ?? ''),
                        ),
                      ],
                    ),
                  ),
                  if (!guest && data.deals.isNotEmpty) ...[
                    _SectionHeader(
                      title: (data.me?.homeAirport.isNotEmpty ?? false)
                          ? 'Flights from ${data.me!.homeAirport.toUpperCase()}'
                          : 'Flight deals',
                      onViewAll: () => context.push('/deals'),
                    ),
                    SizedBox(
                      height: 140,
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        scrollDirection: Axis.horizontal,
                        itemCount: data.deals.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final deal = data.deals[index];
                          return _DealCard(
                            deal: deal,
                            onTap: () => context.push('/deals/${deal.id}'),
                          );
                        },
                      ),
                    ),
                  ],
                  _SectionHeader(
                    title: 'Hues',
                    onViewAll: guest ? null : () => context.go('/hues'),
                  ),
                  SizedBox(
                    height: 180,
                    child: shortPreview.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 20),
                            child: Text('No hues yet.', style: TextStyle(color: ThColors.muted)),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            scrollDirection: Axis.horizontal,
                            itemCount: shortPreview.length,
                            separatorBuilder: (_, _) => const SizedBox(width: 12),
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
                    height: 220,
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
                            separatorBuilder: (_, _) => const SizedBox(width: 12),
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
                    onViewAll: guest ? () => context.push('/login') : () => context.push('/creators'),
                  ),
                  SizedBox(
                    height: 160,
                    child: creatorPreview.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 20),
                            child: Text('No creators yet.', style: TextStyle(color: ThColors.muted)),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            scrollDirection: Axis.horizontal,
                            itemCount: creatorPreview.length,
                            separatorBuilder: (_, _) => const SizedBox(width: 12),
                            itemBuilder: (context, index) {
                              final creator = creatorPreview[index];
                              return _CreatorCard(
                                creator: creator,
                                onTap: () => context.push('/u/${creator.username}'),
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
            TextButton(
              onPressed: onViewAll,
              child: const Text('View all'),
            ),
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: 180,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: AspectRatio(
                aspectRatio: 3 / 4,
                child: CachedNetworkImage(
                  imageUrl: mediaUrl(story.coverUrl),
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => Container(color: ThColors.border),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              story.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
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
                  ? Text(creator.displayName.isEmpty ? '?' : creator.displayName[0])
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

class _DealCard extends StatelessWidget {
  const _DealCard({required this.deal, required this.onTap});

  final FlightDeal deal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 220,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: ThColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: ThColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${deal.originIata} → ${deal.destinationIata}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              deal.destinationCity,
              style: const TextStyle(color: ThColors.muted, fontSize: 13),
            ),
            const Spacer(),
            Text(
              '₹${deal.priceInr}',
              style: const TextStyle(
                color: ThColors.primary,
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
