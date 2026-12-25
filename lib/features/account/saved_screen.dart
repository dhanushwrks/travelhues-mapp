import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/models/people.dart';
import '../../shared/people_repository.dart';
import '../planner/saved_for_trip.dart';
import '../reels/reel_screen.dart';
import '../reels/reels_repository.dart';
import '../reels/wishlist.dart';

final savedMarksProvider = FutureProvider.autoDispose<List<ContentMark>>((
  ref,
) async {
  final session = ref.watch(sessionProvider).value;
  if (session == null) return const [];
  final marks = await ref.watch(peopleRepositoryProvider).loadMarks();
  return marks.where((m) => m.action == 'save').toList();
});

/// What a person kept for later: places by kind and by town, reels from other
/// apps, and itineraries.
class SavedScreen extends ConsumerStatefulWidget {
  const SavedScreen({super.key});

  @override
  ConsumerState<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends ConsumerState<SavedScreen> {
  int _tab = 0;

  /// Which kind of place, and which country. Empty: all.
  String _group = '';
  String _country = '';
  final _link = TextEditingController();

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  void _addLink() {
    final link = reelLink(_link.text);
    if (link.isEmpty) {
      hueToast(context, 'Paste an Instagram, YouTube, TikTok or X video link');
      return;
    }
    FocusScope.of(context).unfocus();
    _link.clear();
    context.push('/account/reels/add?url=${Uri.encodeQueryComponent(link)}');
  }

  /// By town, so a trip's places are together.
  List<Widget> _kept(List<KeptPlace> all) {
    if (all.isEmpty) return const [];
    final countries = {
      for (final k in all)
        if (k.country.isNotEmpty) k.country,
    };
    // What was picked may be gone after a removal.
    final country = countries.contains(_country) ? _country : '';
    final here = [
      for (final k in all)
        if (country.isEmpty || k.country == country) k,
    ];
    final group = here.any((k) => keptGroup(k) == _group) ? _group : '';
    final towns = <String, List<KeptPlace>>{};
    for (final k in here) {
      if (group.isNotEmpty && keptGroup(k) != group) continue;
      final town = {k.city, k.country}.where((e) => e.isNotEmpty).join(', ');
      (towns[town.isEmpty ? 'Other places' : town] ??= []).add(k);
    }
    return [
      KeptChips(
        places: here,
        value: group,
        onChanged: (g) => setState(() => _group = g),
      ),
      if (countries.length > 1)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (final c in ['', ...countries]) ...[
                HueChip(
                  c.isEmpty ? 'Everywhere' : c,
                  selected: c == country,
                  onTap: () => setState(() => _country = c),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
      for (final MapEntry(key: town, value: list) in towns.entries)
        Column(
          key: ValueKey(town),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(town, style: Hue.display(20)),
            const SizedBox(height: 10),
            HueCard(
              padding: EdgeInsets.zero,
              child: HueRows(
                children: [
                  for (final (i, k) in list.indexed)
                    Column(
                      key: ValueKey(k.id),
                      children: [
                        if (i > 0) Divider(height: 1, color: Hue.hair),
                        _row(k),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
    ];
  }

  Widget _row(KeptPlace k) {
    void add() => showAddToTrip(context, [
      (category: k.category, place: k.place),
    ], kept: k);
    return KeptRow(
      key: ValueKey(k.id),
      kept: k,
      onTap: () => showKept(
        context,
        k,
        action: 'Add to a trip',
        onAction: add,
        onReel: k.reelId.isEmpty
            ? null
            : () => context.push('/account/reels/${k.reelId}'),
      ),
      trailing: [
        SaveHeart(Wish.kept(k)),
        IconButton(
          tooltip: 'Add ${k.place.name} to a trip',
          icon: Icon(Icons.add_circle_outline_rounded, color: Hue.link),
          onPressed: add,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final reels = ref.watch(myReelsProvider);
    final places = ref.watch(keptPlacesProvider);
    final marks = ref.watch(savedMarksProvider);
    final finds = marks.asData?.value.where((m) => m.isSpot).toList();
    final plans = marks.asData?.value.where((m) => !m.isSpot).toList();
    String count(String name, int? n) =>
        n == null || n == 0 ? name : '$name ($n)';
    final options = [
      count('Places', (places.value?.length ?? 0) + (finds?.length ?? 0)),
      count('Reels', reels.asData?.value.length),
      count('Itineraries', plans?.length),
    ];
    void again() {
      ref.invalidate(myReelsProvider);
      ref.invalidate(keptPlacesProvider);
      ref.invalidate(savedMarksProvider);
    }

    List<Widget> part<T>(AsyncValue<T> value, List<Widget> Function(T) data) =>
        value.when(
          skipLoadingOnReload: true,
          loading: () => const [HueLoading(height: 90), HueLoading(height: 90)],
          error: (e, _) => [HueError(error: e, onRetry: again)],
          data: data,
        );

    return HuePage(
      back: true,
      onBack: () => context.canPop() ? context.pop() : context.go('/me'),
      title: 'Saved',
      tab: '$_tab',
      onRefresh: () async => again(),
      children: [
        HueSegment(
          options: options,
          value: options[_tab],
          onChanged: (v) => setState(() => _tab = options.indexOf(v)),
        ),
        ...switch (_tab) {
          0 => [
            ...part(places, _kept),
            ...part(
              marks,
              (_) => [
                if (finds!.isNotEmpty)
                  Text('From stories', style: Hue.display(20)),
                for (final m in finds) _Mark(mark: m),
                if (finds.isEmpty && (places.value?.isEmpty ?? false))
                  const _Empty(
                    title: 'No places yet',
                    art: 'lagoon',
                    sub: 'Tap the heart on any stay, food, activity or sight. It waits here, and in the Add button of your trips.',
                    look: true,
                  ),
              ],
            ),
          ],
          1 => [
            _PasteReel(controller: _link, onAdd: _addLink),
            ...part(
              reels,
              (list) => [
                if (list.isEmpty)
                  const _Empty(
                    title: 'No reels yet',
                    art: 'lanterns',
                    sub: 'In Instagram or YouTube, tap Share on a travel video and pick Travelhues. It lands here with the places in it.',
                  ),
                for (final r in list) _ReelRow(key: ValueKey(r.id), reel: r),
              ],
            ),
          ],
          _ => part(
            marks,
            (_) => [
              for (final m in plans!) _Mark(mark: m),
              if (plans.isEmpty)
                const _Empty(
                  title: 'No saved itineraries yet',
                  art: 'tea',
                  sub: 'Save an itinerary from a story and it lands here.',
                  look: true,
                ),
            ],
          ),
        },
      ],
    );
  }
}

class _PasteReel extends StatelessWidget {
  const _PasteReel({required this.controller, required this.onAdd});
  final TextEditingController controller;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    keyboardType: TextInputType.url,
    textInputAction: TextInputAction.done,
    autocorrect: false,
    style: Hue.body(14),
    onSubmitted: (_) => onAdd(),
    decoration: InputDecoration(
      hintText: 'Paste a reel link',
      hintStyle: Hue.body(14, color: Hue.muted),
      prefixIcon: Icon(Icons.link_rounded, color: Hue.muted),
      suffixIcon: IconButton(
        tooltip: 'Save this reel',
        icon: Icon(Icons.add_circle_rounded, color: Hue.link),
        onPressed: onAdd,
      ),
      filled: true,
      fillColor: Hue.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Hue.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: Hue.line),
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({
    required this.title,
    required this.sub,
    required this.art,
    this.look = false,
  });
  final String title;
  final String sub;
  final String art;
  final bool look;

  @override
  Widget build(BuildContext context) => HueEmpty(
    title: title,
    sub: sub,
    art: art,
    action: 'Look around',
    onAction: look ? () => context.go('/discover') : null,
  );
}

class _ReelRow extends StatelessWidget {
  const _ReelRow({super.key, required this.reel});
  final Reel reel;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.all(12),
    onTap: () => context.push('/account/reels/${reel.id}'),
    child: Row(
      children: [
        ReelThumb(reel: reel),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                reel.destination.isNotEmpty
                    ? reel.destination
                    : reel.caption.isNotEmpty
                    ? reel.caption.replaceAll(RegExp(r'\s+'), ' ')
                    : '${reel.where} reel',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(15, weight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                [
                  reel.author.isEmpty
                      ? reel.where
                      : '@${reel.author.replaceFirst('@', '')}',
                  switch (reel.status) {
                    'processing' => 'Finding the places',
                    'failed' => 'Places not found',
                    _ when reel.kept > 0 =>
                      '${reel.kept} of ${reel.found} places saved',
                    _ when reel.found > 0 =>
                      '${reel.found} ${reel.found == 1 ? 'place' : 'places'} to look at',
                    _ => 'Saved',
                  },
                ].join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(13, color: Hue.muted),
              ),
            ],
          ),
        ),
        Icon(Icons.chevron_right_rounded, color: Hue.muted),
      ],
    ),
  );
}

class _Mark extends StatelessWidget {
  const _Mark({required this.mark});
  final ContentMark mark;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.all(14),
    onTap: () => context.push(
      mark.isSpot
          ? '/stories/_/${mark.storySlug}'
          : '/stories/_/${mark.storySlug}/itineraries/${mark.itinerarySlug}',
    ),
    child: Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Hue.mint,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            mark.isSpot ? Icons.place_outlined : Icons.route_outlined,
            color: Hue.green,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mark.title.isEmpty ? mark.storyTitle : mark.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(15, weight: FontWeight.w700),
              ),
              if (mark.storyTitle.isNotEmpty && mark.title.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  mark.storyTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.body(13, color: Hue.muted),
                ),
              ],
            ],
          ),
        ),
        Icon(Icons.chevron_right_rounded, color: Hue.muted),
      ],
    ),
  );
}
