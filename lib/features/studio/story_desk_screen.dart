import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/models/story.dart';
import '../../shared/spot_copy.dart';
import '../../shared/widgets/motion.dart';
import '../../shared/widgets/spot_sheet.dart';
import '../trips/trip_hub.dart';
import 'studio_kit.dart';
import 'studio_providers.dart';
import 'story_highlight.dart';
import 'studio_repository.dart';

enum _Tab { finds, plans, blogs }

/// A story's desk: its finds, plans and blogs, with add / edit / archive.
/// [trip] switches the copy and routes for a traveler's private trip.
class StoryDeskScreen extends ConsumerStatefulWidget {
  const StoryDeskScreen({super.key, required this.slug, this.trip = false});

  final String slug;
  final bool trip;

  @override
  ConsumerState<StoryDeskScreen> createState() => _StoryDeskScreenState();
}

class _StoryDeskScreenState extends ConsumerState<StoryDeskScreen> {
  var _tab = _Tab.finds;
  var _filter = 'all';

  String get _home => widget.trip ? '/plans' : '/studio';

  List<_Tab> get _tabs => widget.trip ? const [_Tab.finds, _Tab.plans] : _Tab.values;

  String _label(_Tab tab) => switch (tab) {
        _Tab.finds => 'Finds',
        _Tab.plans => widget.trip ? 'Itineraries' : 'Plans',
        _Tab.blogs => 'Blogs',
      };

  Future<void> _archive(Story story, String kind, String id, String noun, bool archived) async {
    if (!await confirmArchive(context, noun: noun, archived: archived)) return;
    try {
      await ref.read(studioRepositoryProvider).setArchived(story.slug, kind, id, !archived);
      refreshStudio(ref);
      if (mounted) showNote(context, archived ? 'Restored' : 'Archived');
    } catch (e) {
      if (mounted) showNote(context, apiErrorMessage(e, 'Could not update that'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(myStoryProvider(widget.slug));
    final username = ref.watch(sessionProvider).value?.username ?? '';

    return Scaffold(
      body: async.when(
        loading: () => const SafeArea(child: ThLoading(rows: 3)),
        error: (e, _) => SafeArea(
          child: ThEmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Could not load this ${widget.trip ? 'trip' : 'story'}',
            message: apiErrorMessage(e),
            action: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(140, 48)),
              onPressed: () => ref.invalidate(myStoriesProvider),
              child: const Text('Try again'),
            ),
          ),
        ),
        data: (story) {
          if (story == null) {
            return SafeArea(
              child: Column(
                children: [
                  Align(alignment: Alignment.centerLeft, child: BackButton(onPressed: () => context.go(_home))),
                  Expanded(
                    child: ThEmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'Not on your desk',
                      message: 'That ${widget.trip ? 'trip' : 'story'} is not in your list.',
                    ),
                  ),
                ],
              ),
            );
          }
          return _buildDesk(context, story, username);
        },
      ),
    );
  }

  Widget _buildDesk(BuildContext context, Story story, String username) {
    final tab = _tabs.contains(_tab) ? _tab : _Tab.finds;
    final categories = <String>{for (final s in story.spots) s.type}.toList()..sort();

    final viewing = widget.trip && story.isViewer;
    final cards = <Widget>[
      if (!viewing)
        _AddCard(
        label: switch (tab) {
          _Tab.finds => 'Add a find',
          _Tab.plans => widget.trip ? 'Add an itinerary' : 'Add a plan',
          _Tab.blogs => 'Add a blog',
        },
        hint: switch (tab) {
          _Tab.finds => 'A place to stay, eat, or see.',
          _Tab.plans => 'The days, built from your finds.',
          _Tab.blogs => 'A note from the trip.',
        },
        onTap: () {
          if (tab == _Tab.plans && story.spots.isEmpty) {
            showNote(context, 'Add a find first, then build days from it');
            setState(() => _tab = _Tab.finds);
            return;
          }
          context.push('$_home/${story.slug}/${switch (tab) {
            _Tab.finds => 'spots',
            _Tab.plans => 'plans',
            _Tab.blogs => 'blogs',
          }}/new');
        },
      ),
      if (tab == _Tab.finds)
        for (final spot in story.spots.where((s) => _filter == 'all' || s.type == _filter))
          _PieceCard(
            image: spot.images.isEmpty ? '' : spot.images.first,
            title: spot.title,
            detail: unpackSpotDescription(spot.description).summary,
            archived: spot.archived,
            locked: spot.purchaseOnly,
            onTap: () => showSpotSheet(context, spot),
            onEdit: viewing ? null : () => context.push('$_home/${story.slug}/spots/${spot.id}'),
            onArchive: viewing ? null : () => _archive(story, 'spots', spot.id, 'find', spot.archived),
          ),
      if (tab == _Tab.plans)
        for (final plan in story.itineraries)
          _PieceCard(
            image: plan.coverUrl.isEmpty ? story.coverUrl : plan.coverUrl,
            title: plan.title,
            detail: '${plan.dayCount} ${plan.dayCount == 1 ? 'day' : 'days'}',
            archived: plan.archived,
            locked: plan.purchaseOnly,
            onTap: () => context.push(
              widget.trip
                  ? '/plans/${story.slug}/itineraries/${plan.slug}'
                  : '/stories/${username.isEmpty ? story.creator.username : username}/${story.slug}/itineraries/${plan.slug}',
            ),
            onEdit: viewing ? null : () => context.push('$_home/${story.slug}/plans/${plan.slug}'),
            onArchive: viewing ? null : () => _archive(story, 'itineraries', plan.slug, 'plan', plan.archived),
          ),
      if (tab == _Tab.blogs)
        for (final blog in story.blogs)
          _PieceCard(
            image: blog.coverUrl,
            title: blog.title,
            detail: blog.body.replaceAll(RegExp(r'\s+'), ' '),
            archived: blog.archived,
            locked: blog.purchaseOnly,
            onTap: () => context.push(
              '/stories/${username.isEmpty ? story.creator.username : username}/${story.slug}/blogs/${blog.slug}',
            ),
            onEdit: () => context.push('$_home/${story.slug}/blogs/${blog.slug}'),
            onArchive: () => _archive(story, 'blogs', blog.slug, 'blog', blog.archived),
          ),
    ];

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: 230,
          leading: Padding(
            padding: const EdgeInsets.all(6),
            child: _GlassIcon(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Back',
              onTap: () => context.canPop() ? context.pop() : context.go(_home),
            ),
          ),
          actions: [
            if (!viewing)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _GlassIcon(
                  icon: Icons.edit_outlined,
                  tooltip: 'Edit',
                  onTap: () => context.push('$_home/${story.slug}/edit'),
                ),
              ),
            if (story.isOwner)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: _GlassIcon(
                  icon: story.archived ? Icons.unarchive_outlined : Icons.archive_outlined,
                  tooltip: story.archived ? 'Restore' : 'Archive',
                  onTap: () => _archive(story, 'story', story.slug, widget.trip ? 'trip' : 'story', story.archived),
                ),
              ),
          ],
          flexibleSpace: FlexibleSpaceBar(
            background: Stack(
              fit: StackFit.expand,
              children: [
                CachedNetworkImage(
                  imageUrl: mediaUrl(story.coverUrl),
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => Container(color: ThColors.border),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x66000000), Colors.transparent, Color(0x99000000)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
            child: FadeSlideIn(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (story.archived)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: ThColors.foreground,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: const Text('Archived',
                          style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                  Text(
                    story.title,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${story.destination.name} · ${story.destination.country}',
                    style: const TextStyle(color: ThColors.muted),
                  ),
                  const SizedBox(height: 10),
                  Text(story.summary, style: const TextStyle(height: 1.5)),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      _Count(story.spots.length, story.spots.length == 1 ? 'find' : 'finds'),
                      const SizedBox(width: 28),
                      _Count(
                        story.itineraries.length,
                        widget.trip
                            ? (story.itineraries.length == 1 ? 'itinerary' : 'itineraries')
                            : (story.itineraries.length == 1 ? 'plan' : 'plans'),
                      ),
                      if (!widget.trip) ...[
                        const SizedBox(width: 28),
                        _Count(story.blogs.length, story.blogs.length == 1 ? 'blog' : 'blogs'),
                      ],
                    ],
                  ),
                  if (!widget.trip && story.isOwner) ...[
                    const SizedBox(height: 18),
                    StoryHighlightCard(storySlug: story.slug),
                  ],
                  if (widget.trip) ...[
                    const SizedBox(height: 20),
                    TripHub(story: story),
                  ],
                ],
              ),
            ),
          ),
        ),
        SliverPersistentHeader(
          pinned: true,
          delegate: _TabsHeader(
            child: _TabSwitcher(
              tabs: [for (final t in _tabs) _label(t)],
              index: _tabs.indexOf(tab),
              onChanged: (i) => setState(() {
                _tab = _tabs[i];
                _filter = 'all';
              }),
            ),
          ),
        ),
        if (tab == _Tab.finds && categories.length > 1)
          SliverToBoxAdapter(
            child: SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
                children: [
                  for (final c in ['all', ...categories])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(c == 'all' ? 'All' : '${c[0].toUpperCase()}${c.substring(1)}'),
                        selected: _filter == c,
                        onSelected: (_) => setState(() => _filter = c),
                      ),
                    ),
                ],
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 120),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.82,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, i) => FadeSlideIn.index(
                i,
                key: ValueKey('${tab.name}-$_filter-$i'),
                child: cards[i],
              ),
              childCount: cards.length,
            ),
          ),
        ),
      ],
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.value, this.label);

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$value', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        Text(label, style: const TextStyle(color: ThColors.muted, fontSize: 13)),
      ],
    );
  }
}

class _GlassIcon extends StatelessWidget {
  const _GlassIcon({required this.icon, required this.onTap, required this.tooltip});

  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Pressable(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.38), shape: BoxShape.circle),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

class _TabsHeader extends SliverPersistentHeaderDelegate {
  const _TabsHeader({required this.child});

  final Widget child;

  @override
  double get minExtent => 62;

  @override
  double get maxExtent => 62;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: ThColors.background,
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
      child: child,
    );
  }

  @override
  bool shouldRebuild(covariant _TabsHeader oldDelegate) => true;
}

/// Sliding pill selector.
class _TabSwitcher extends StatelessWidget {
  const _TabSwitcher({required this.tabs, required this.index, required this.onChanged});

  final List<String> tabs;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth / tabs.length;
        return Container(
          decoration: BoxDecoration(
            color: ThColors.border.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Stack(
            children: [
              AnimatedPositioned(
                duration: ThMotion.medium,
                curve: ThMotion.outExpo,
                left: width * index,
                top: 0,
                bottom: 0,
                width: width,
                child: Container(
                  decoration: BoxDecoration(
                    color: ThColors.card,
                    borderRadius: BorderRadius.circular(99),
                    boxShadow: ThShadows.soft,
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < tabs.length; i++)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onChanged(i);
                        },
                        child: SizedBox(
                          height: 42,
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: ThMotion.fast,
                              style: TextStyle(
                                fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
                                fontWeight: FontWeight.w600,
                                color: i == index ? ThColors.foreground : ThColors.muted,
                              ),
                              child: Text(tabs[i]),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AddCard extends StatelessWidget {
  const _AddCard({required this.label, required this.hint, required this.onTap});

  final String label;
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: ThColors.foreground.withValues(alpha: 0.2), width: 1.4),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: ThColors.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.add_rounded, color: ThColors.primary),
            ),
            const SizedBox(height: 10),
            Text(label, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(hint,
                textAlign: TextAlign.center,
                style: const TextStyle(color: ThColors.muted, fontSize: 12, height: 1.35)),
          ],
        ),
      ),
    );
  }
}

class _PieceCard extends StatelessWidget {
  const _PieceCard({
    required this.image,
    required this.title,
    required this.detail,
    required this.archived,
    required this.locked,
    required this.onTap,
    required this.onEdit,
    required this.onArchive,
  });

  final String image;
  final String title;
  final String detail;
  final bool archived;
  final bool locked;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onArchive;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Opacity(
        opacity: archived ? 0.6 : 1,
        child: Container(
          decoration: BoxDecoration(
            color: ThColors.card,
            borderRadius: BorderRadius.circular(22),
            boxShadow: ThShadows.soft,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    image.isEmpty
                        ? Container(
                            color: ThColors.border,
                            child: const Icon(Icons.image_outlined, color: ThColors.muted),
                          )
                        : CachedNetworkImage(
                            imageUrl: mediaUrl(image),
                            fit: BoxFit.cover,
                            errorWidget: (_, _, _) => Container(color: ThColors.border),
                          ),
                    if (archived)
                      Positioned(
                        top: 8,
                        left: 8,
                        child: _Badge(label: 'Archived', dark: true),
                      ),
                    if (onEdit != null && onArchive != null)
                      Positioned(
                      top: 4,
                      right: 4,
                      child: PopupMenuButton<String>(
                        tooltip: 'More',
                        icon: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.45),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.more_horiz_rounded, size: 18, color: Colors.white),
                        ),
                        onSelected: (v) => v == 'edit' ? onEdit!() : onArchive!(),
                        itemBuilder: (_) => [
                          const PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(value: 'archive', child: Text(archived ? 'Restore' : 'Archive')),
                        ],
                      ),
                    ),
                    if (locked)
                      const Positioned(
                        bottom: 8,
                        right: 8,
                        child: _Badge(label: 'Paid', icon: Icons.lock_rounded),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(detail,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: ThColors.muted, fontSize: 12.5, height: 1.35)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, this.icon, this.dark = false});

  final String label;
  final IconData? icon;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: dark ? ThColors.foreground : Colors.white,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: ThColors.foreground),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: dark ? Colors.white : ThColors.foreground,
            ),
          ),
        ],
      ),
    );
  }
}
