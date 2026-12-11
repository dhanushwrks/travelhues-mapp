import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../shared/content_repository.dart';
import '../../shared/models/person.dart';
import '../../shared/stock_covers.dart';
import '../../shared/widgets/motion.dart';

/// Dedicated creators catalog: search, country filter, and infinite scroll.
class CreatorsScreen extends ConsumerStatefulWidget {
  const CreatorsScreen({
    super.key,
    this.initialCountry = '',
    this.initialQuery = '',
  });

  final String initialCountry;
  final String initialQuery;

  @override
  ConsumerState<CreatorsScreen> createState() => _CreatorsScreenState();
}

class _CreatorsScreenState extends ConsumerState<CreatorsScreen> {
  static const _pageSize = 12;

  late final TextEditingController _query;
  final _scroll = ScrollController();
  Timer? _debounce;

  var _debounced = '';
  var _country = '';
  var _introOnly = false;
  var _loading = true;
  var _loadingMore = false;
  var _error = '';
  var _page = 1;
  var _hasMore = false;
  var _total = 0;
  final _items = <CreatorListItem>[];
  List<CountryItem> _countries = const [];

  @override
  void initState() {
    super.initState();
    _country = widget.initialCountry.trim().toUpperCase();
    _debounced = widget.initialQuery.trim();
    _query = TextEditingController(text: _debounced);
    _scroll.addListener(_onScroll);
    _bootstrap();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _query.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    try {
      final countries =
          await ref.read(contentRepositoryProvider).loadEnabledCountries();
      if (mounted) setState(() => _countries = countries);
    } catch (_) {}
    await _reload();
  }

  void _onScroll() {
    if (!_hasMore || _loading || _loadingMore) return;
    if (!_scroll.hasClients) return;
    final extent = _scroll.position.maxScrollExtent;
    if (_scroll.position.pixels >= extent - 320) {
      _loadMore();
    }
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      setState(() => _debounced = value.trim());
      _reload();
    });
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = '';
      _items.clear();
      _hasMore = false;
      _total = 0;
    });
    try {
      var pageNum = 1;
      var hasMore = true;
      var total = 0;
      final collected = <CreatorListItem>[];
      var sweeps = 0;

      while (mounted && hasMore && sweeps < 5) {
        sweeps += 1;
        final page = await ref.read(contentRepositoryProvider).loadCreators(
              q: _debounced,
              country: _country.isEmpty ? null : _country,
              page: pageNum,
              limit: _pageSize,
            );
        total = page.total;
        hasMore = page.hasMore;
        collected.addAll(_filterIntro(page.items));
        // Intro filter is client-side — keep fetching until we have a
        // first screen of matches or the catalog ends.
        if (!_introOnly || collected.length >= 4 || !hasMore) {
          pageNum = page.page;
          break;
        }
        pageNum = page.page + 1;
      }

      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(collected);
        _page = pageNum;
        _hasMore = hasMore;
        _total = total;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = apiErrorMessage(e, 'Creators are not available yet');
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      var pageNum = _page;
      var hasMore = _hasMore;
      final collected = <CreatorListItem>[];

      while (mounted && hasMore && collected.length < (_introOnly ? 4 : 1)) {
        final next = pageNum + 1;
        final page = await ref.read(contentRepositoryProvider).loadCreators(
              q: _debounced,
              country: _country.isEmpty ? null : _country,
              page: next,
              limit: _pageSize,
            );
        pageNum = next;
        hasMore = page.hasMore;
        collected.addAll(_filterIntro(page.items));
        if (!_introOnly) break;
      }

      if (!mounted) return;
      setState(() {
        _items.addAll(collected);
        _page = pageNum;
        _hasMore = hasMore;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  List<CreatorListItem> _filterIntro(List<CreatorListItem> items) {
    if (!_introOnly) return items;
    return items.where((c) => c.hasIntro).toList();
  }

  Future<void> _pickCountry() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.55,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Text(
                    'Filter by country',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                ),
                ListTile(
                  leading:
                      const Text('\u{1F30D}', style: TextStyle(fontSize: 22)),
                  title: const Text('All countries'),
                  trailing: _country.isEmpty
                      ? const Icon(Icons.check_rounded, color: ThColors.primary)
                      : null,
                  onTap: () => Navigator.pop(context, ''),
                ),
                for (final c in _countries)
                  ListTile(
                    leading: Text(
                      c.flag.isEmpty ? '\u{1F4CD}' : c.flag,
                      style: const TextStyle(fontSize: 22),
                    ),
                    title: Text(c.name),
                    trailing: c.code.toUpperCase() == _country
                        ? const Icon(Icons.check_rounded,
                            color: ThColors.primary)
                        : null,
                    onTap: () => Navigator.pop(context, c.code.toUpperCase()),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (picked == null || !mounted) return;
    if (picked == _country) return;
    setState(() => _country = picked);
    await _reload();
  }

  String get _countryLabel {
    if (_country.isEmpty) return 'Anywhere';
    final match = _countries.cast<CountryItem?>().firstWhere(
          (c) => c!.code.toUpperCase() == _country,
          orElse: () => null,
        );
    if (match == null) return _country;
    return match.flag.isEmpty ? match.name : '${match.flag} ${match.name}';
  }

  @override
  Widget build(BuildContext context) {
    final activeFilters = (_country.isNotEmpty ? 1 : 0) + (_introOnly ? 1 : 0);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Creators'),
        actions: [
          if (activeFilters > 0)
            TextButton(
              onPressed: () {
                setState(() {
                  _country = '';
                  _introOnly = false;
                });
                _reload();
              },
              child: const Text('Clear'),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _query,
                  decoration: InputDecoration(
                    hintText: 'Search by name',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _query.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _query.clear();
                              setState(() => _debounced = '');
                              _reload();
                            },
                            icon: const Icon(Icons.close_rounded),
                          ),
                  ),
                  textInputAction: TextInputAction.search,
                  onChanged: (value) {
                    setState(() {});
                    _onQueryChanged(value);
                  },
                  onSubmitted: (value) {
                    _debounce?.cancel();
                    setState(() => _debounced = value.trim());
                    _reload();
                  },
                ),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterChip(
                        label: _countryLabel,
                        icon: Icons.public_rounded,
                        selected: _country.isNotEmpty,
                        chevron: true,
                        onTap: _pickCountry,
                      ),
                      const SizedBox(width: 8),
                      _FilterChip(
                        label: 'Intro video',
                        icon: Icons.play_circle_outline_rounded,
                        selected: _introOnly,
                        onTap: () {
                          setState(() => _introOnly = !_introOnly);
                          _reload();
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (!_loading || _items.isNotEmpty)
                  Text(
                    _resultLabel,
                    style: const TextStyle(color: ThColors.muted, fontSize: 13),
                  ),
                if (_error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _error,
                      style: const TextStyle(color: ThColors.primary, fontSize: 13),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  String get _resultLabel {
    if (_introOnly) {
      final n = _items.length;
      final more = _hasMore ? '+' : '';
      return '$n$more with intro video';
    }
    final n = _total;
    return '$n ${n == 1 ? 'creator' : 'creators'}';
  }

  Widget _buildBody() {
    if (_loading && _items.isEmpty) {
      return const ThLoading(rows: 5);
    }

    if (_items.isEmpty && !_loading) {
      return RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(height: MediaQuery.sizeOf(context).height * 0.18),
            ThEmptyState(
              icon: Icons.people_outline_rounded,
              title: _debounced.isEmpty && _country.isEmpty && !_introOnly
                  ? 'No creators yet'
                  : 'No creators match',
              message: _debounced.isEmpty && _country.isEmpty && !_introOnly
                  ? 'Travel creators will show up here as they publish stories.'
                  : 'Try another name, country, or clear filters.',
              action: (_debounced.isNotEmpty ||
                      _country.isNotEmpty ||
                      _introOnly)
                  ? TextButton(
                      onPressed: () {
                        _query.clear();
                        setState(() {
                          _debounced = '';
                          _country = '';
                          _introOnly = false;
                        });
                        _reload();
                      },
                      child: const Text('Clear filters'),
                    )
                  : null,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView.separated(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        itemCount: _items.length + (_loadingMore || _hasMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 14),
        itemBuilder: (context, index) {
          if (index >= _items.length) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              ),
            );
          }
          final creator = _items[index];
          return FadeSlideIn.index(
            index,
            child: _CreatorBrowseCard(
              creator: creator,
              onTap: () => context.push('/u/${creator.username}'),
            ),
          );
        },
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.chevron = false,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final bool chevron;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? Colors.white : ThColors.foreground;
    final muted = selected ? Colors.white : ThColors.muted;
    return Pressable(
      onTap: onTap,
      scale: 0.96,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? ThColors.primary : ThColors.card,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: selected ? ThColors.primary : ThColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: muted),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: foreground,
                ),
              ),
            ),
            if (chevron) ...[
              const SizedBox(width: 2),
              Icon(Icons.expand_more_rounded, size: 16, color: muted),
            ] else if (selected) ...[
              const SizedBox(width: 4),
              Icon(Icons.check_rounded, size: 15, color: muted),
            ],
          ],
        ),
      ),
    );
  }
}

class _CreatorBrowseCard extends StatelessWidget {
  const _CreatorBrowseCard({required this.creator, required this.onTap});

  final CreatorListItem creator;
  final VoidCallback onTap;

  static const _coverAspect = 16 / 9;
  static const _avatarOverlap = 28.0;

  @override
  Widget build(BuildContext context) {
    final seed =
        creator.username.isEmpty ? creator.displayName : creator.username;
    final coverUrl = resolveCoverUrl(creator.coverUrl, seed: seed);
    final stockFallback = stockCoverUrl(seed);

    return Pressable(
      onTap: onTap,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final coverHeight = constraints.maxWidth / _coverAspect;
          return Container(
            decoration: BoxDecoration(
              color: ThColors.card,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: ThColors.border),
              boxShadow: ThShadows.soft,
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(23),
                      ),
                      child: AspectRatio(
                        aspectRatio: _coverAspect,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _CoverPhoto(
                              url: coverUrl,
                              fallbackUrl: stockFallback,
                            ),
                            if (creator.hasIntro)
                              Positioned(
                                right: 12,
                                top: 12,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: ThColors.foreground
                                        .withValues(alpha: 0.72),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.play_arrow_rounded,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                      SizedBox(width: 2),
                                      Text(
                                        'Intro',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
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
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 40, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            creator.displayName.isEmpty
                                ? '@${creator.username}'
                                : creator.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '@${creator.username} · ${creator.stories} ${creator.stories == 1 ? 'story' : 'stories'}',
                            style: const TextStyle(
                              color: ThColors.muted,
                              fontSize: 13,
                            ),
                          ),
                          if (creator.blurb.trim().isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              creator.blurb.trim(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: ThColors.muted,
                                fontSize: 13,
                                height: 1.35,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              _Stat(
                                icon: Icons.public_rounded,
                                value: creator.countries,
                                label: creator.countries == 1
                                    ? 'country'
                                    : 'countries',
                              ),
                              const Spacer(),
                              _MiniStat(label: 'Finds', value: creator.spots),
                              _Dot(),
                              _MiniStat(
                                label: 'Plans',
                                value: creator.itineraries,
                              ),
                              _Dot(),
                              _MiniStat(label: 'Reads', value: creator.blogs),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                // Drawn after the column so the avatar sits above cover + body.
                Positioned(
                  left: 14,
                  top: coverHeight - _avatarOverlap,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color:
                              ThColors.foreground.withValues(alpha: 0.28),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: _AvatarRing(
                      url: creator.avatarUrl,
                      name: creator.displayName,
                      hasIntro: creator.hasIntro,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CoverPhoto extends StatelessWidget {
  const _CoverPhoto({required this.url, required this.fallbackUrl});

  final String url;
  final String fallbackUrl;

  @override
  Widget build(BuildContext context) {
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      fadeInDuration: const Duration(milliseconds: 180),
      placeholder: (_, _) => Container(color: ThColors.border),
      errorWidget: (_, _, _) {
        if (url == fallbackUrl) {
          return Container(color: ThColors.border);
        }
        return CachedNetworkImage(
          imageUrl: fallbackUrl,
          fit: BoxFit.cover,
          placeholder: (_, _) => Container(color: ThColors.border),
          errorWidget: (_, _, _) => Container(color: ThColors.border),
        );
      },
    );
  }
}

class _AvatarRing extends StatelessWidget {
  const _AvatarRing({
    required this.url,
    required this.name,
    required this.hasIntro,
  });

  final String url;
  final String name;
  final bool hasIntro;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: hasIntro ? ThColors.primary : ThColors.card,
        boxShadow: ThShadows.soft,
      ),
      child: CircleAvatar(
        radius: 24,
        backgroundColor: ThColors.card,
        backgroundImage:
            url.isEmpty ? null : CachedNetworkImageProvider(mediaUrl(url)),
        child: url.isEmpty
            ? Text(
                name.isEmpty ? '?' : name[0].toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.w700),
              )
            : null,
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: ThColors.primary),
        const SizedBox(width: 4),
        Text(
          '$value',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        const SizedBox(width: 3),
        Text(
          label,
          style: const TextStyle(color: ThColors.muted, fontSize: 12),
        ),
      ],
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: label,
            style: const TextStyle(color: ThColors.muted, fontSize: 12),
          ),
          const TextSpan(text: ' '),
          TextSpan(
            text: '$value',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 12,
              color: ThColors.foreground,
            ),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 6),
      child: Text(
        '·',
        style: TextStyle(color: ThColors.muted, fontWeight: FontWeight.w700),
      ),
    );
  }
}
