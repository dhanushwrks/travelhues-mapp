import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/models/people.dart';
import '../../shared/people_repository.dart';
import '../reels/reel_screen.dart';
import '../reels/reels_repository.dart';

final savedMarksProvider = FutureProvider.autoDispose<List<ContentMark>>((
  ref,
) async {
  final session = ref.watch(sessionProvider).value;
  if (session == null) return const [];
  final marks = await ref.watch(peopleRepositoryProvider).loadMarks();
  return marks.where((m) => m.action == 'save').toList();
});

/// What a person kept: reels from other apps, places, and itineraries.
class SavedScreen extends ConsumerStatefulWidget {
  const SavedScreen({super.key});

  @override
  ConsumerState<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends ConsumerState<SavedScreen> {
  int _tab = 0;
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
      count('Reels', reels.asData?.value.length),
      count(
        'Places',
        (places.asData?.value.length ?? 0) + (finds?.length ?? 0),
      ),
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
            _PasteReel(controller: _link, onAdd: _addLink),
            ...part(
              reels,
              (list) => [
                if (list.isEmpty)
                  const _Empty(
                    title: 'No reels yet',
                    sub: 'In Instagram or YouTube, tap Share on a travel video and pick Travelhues. It lands here with the places in it.',
                  ),
                for (final r in list) _ReelRow(key: ValueKey(r.id), reel: r),
              ],
            ),
          ],
          1 => [
            ...part(
              places,
              (list) => [
                for (final p in list) _PlaceRow(key: ValueKey(p.id), kept: p),
              ],
            ),
            ...part(
              marks,
              (_) => [
                for (final m in finds!) _Mark(mark: m),
                if (finds.isEmpty && (places.asData?.value.isEmpty ?? false))
                  const _Empty(
                    title: 'No places yet',
                    sub: 'Save places from a reel or a story and they land here.',
                    look: true,
                  ),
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
      prefixIcon: const Icon(Icons.link_rounded, color: Hue.muted),
      suffixIcon: IconButton(
        tooltip: 'Save this reel',
        icon: const Icon(Icons.add_circle_rounded, color: Hue.link),
        onPressed: onAdd,
      ),
      filled: true,
      fillColor: Hue.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Hue.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Hue.line),
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.title, required this.sub, this.look = false});
  final String title;
  final String sub;
  final bool look;

  @override
  Widget build(BuildContext context) => HueCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Hue.display(20)),
        const SizedBox(height: 4),
        Text(sub, style: Hue.body(14, color: Hue.muted, height: 1.4)),
        if (look) ...[
          const SizedBox(height: 14),
          HueButton('Look around', onPressed: () => context.go('/discover')),
        ],
      ],
    ),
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
        const Icon(Icons.chevron_right_rounded, color: Hue.muted),
      ],
    ),
  );
}

class _PlaceRow extends StatelessWidget {
  const _PlaceRow({super.key, required this.kept});
  final KeptPlace kept;

  @override
  Widget build(BuildContext context) => HueCard(
    padding: const EdgeInsets.all(12),
    onTap: kept.reelId.isEmpty
        ? null
        : () => context.push('/account/reels/${kept.reelId}'),
    child: Row(
      children: [
        KindMark(reelItemKind(kept.category), size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                kept.place.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(15, weight: FontWeight.w700),
              ),
              Text(
                kept.city.isEmpty
                    ? 'From a reel'
                    : '${kept.city} · from a reel',
                style: Hue.body(13, color: Hue.muted),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Add ${kept.place.name} to a trip',
          icon: const Icon(Icons.add_rounded, color: Hue.link),
          onPressed: () => showAddToTrip(context, [
            (category: kept.category, place: kept.place),
          ]),
        ),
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
              if (mark.storyTitle.isNotEmpty && mark.title.isNotEmpty)
                Text(
                  mark.storyTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.body(13, color: Hue.muted),
                ),
            ],
          ),
        ),
        const Icon(Icons.chevron_right_rounded, color: Hue.muted),
      ],
    ),
  );
}
