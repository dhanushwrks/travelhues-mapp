import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../planner/month_guide_models.dart';
import '../planner/planner_models.dart';
import 'reels_repository.dart';

/// Any place someone can save for later: a stay, food, an activity or a sight.
class Wish {
  const Wish({
    required this.name,
    required this.category,
    required this.town,
    required this.country,
    this.placeId = '',
    this.lat,
    this.lng,
    this.address = '',
    this.mapsUrl = '',
  });
  final String name;

  /// stay, food, activity or sightseeing.
  final String category;
  final String town;
  final String country;
  final String placeId;
  final double? lat;
  final double? lng;
  final String address;
  final String mapsUrl;

  factory Wish.nearby(NearbyPlace p, NearbyAsk ask) => Wish(
    name: p.name,
    category: ask.stays
        ? 'stay'
        : ask.food
        ? 'food'
        : 'activity',
    town: ask.place,
    country: ask.destination,
    placeId: p.placeId,
    lat: p.lat,
    lng: p.lng,
    address: p.address,
    mapsUrl: p.mapsUrl,
  );

  factory Wish.point(GuidePoint p, MonthGuideCard card) => Wish(
    name: p.name,
    category: categoryOf(p.itemKind),
    town: card.place,
    country: card.country,
    lat: p.lat,
    lng: p.lng,
  );

  /// [ask] may name several towns when it is not known which one it is in.
  factory Wish.ask(PlaceAsk ask) => Wish(
    name: ask.name,
    category: categoryOf(ask.kind),
    town: ask.place.contains(',') ? '' : ask.place,
    country: ask.destination,
    placeId: ask.placeId,
  );

  factory Wish.found(
    PlaceResult p, {
    required String town,
    required String country,
  }) => Wish(
    name: p.name,
    category: categoryOf(p.kind),
    town: town,
    country: country,
    placeId: p.fromGoogle ? p.placeId : '',
    lat: p.lat,
    lng: p.lng,
    address: p.address,
    mapsUrl: p.mapsUrl,
  );

  factory Wish.kept(KeptPlace k) => Wish(
    name: k.place.name,
    category: k.category,
    town: k.city,
    country: k.country,
    placeId: k.place.placeId,
    lat: k.place.lat,
    lng: k.place.lng,
    address: k.place.address,
    mapsUrl: k.place.mapsUrl,
  );

  static String categoryOf(String kind) => switch (kind) {
    'Stay' => 'stay',
    'Food' => 'food',
    'Activity' => 'activity',
    _ => 'sightseeing',
  };

  bool isThis(KeptPlace k) {
    if (placeId.isNotEmpty && k.place.placeId.isNotEmpty) {
      return placeId == k.place.placeId;
    }
    String low(String s) => s.trim().toLowerCase();
    return low(k.place.name) == low(name) &&
        (town.isEmpty || k.city.isEmpty || low(k.city) == low(town));
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'category': category,
    'place': town,
    'destination': country,
    if (placeId.isNotEmpty) 'placeId': placeId,
    if (lat != null && lng != null) ...{'lat': lat, 'lng': lng},
    if (address.isNotEmpty) 'address': address,
    if (mapsUrl.isNotEmpty) 'mapsUrl': mapsUrl,
  };

  /// How it looks in the list until the server has answered.
  KeptPlace get draft => KeptPlace(
    id: '',
    category: category,
    city: town,
    country: country,
    place: ReelMatch(
      placeId: placeId,
      name: name,
      address: address,
      lat: lat,
      lng: lng,
      mapsUrl: mapsUrl,
    ),
  );
}

/// Every place this person kept, newest first. Hearts everywhere read it.
final keptPlacesProvider = AsyncNotifierProvider<KeptPlaces, List<KeptPlace>>(
  KeptPlaces.new,
);

class KeptPlaces extends AsyncNotifier<List<KeptPlace>> {
  /// What a signed-out person tapped, saved once they are in.
  Wish? _waiting;
  final _busy = <Wish>[];

  @override
  Future<List<KeptPlace>> build() async {
    if (ref.watch(sessionProvider).value == null) return const [];
    final repo = ref.watch(reelsRepositoryProvider);
    final wish = _waiting;
    _waiting = null;
    if (wish != null) {
      try {
        await repo.savePlace(wish.toJson());
      } catch (_) {
        // They see an empty heart and can tap it again.
      }
    }
    return repo.places();
  }

  void afterSignIn(Wish wish) => _waiting = wish;

  /// Fills the heart at once, and empties it again if saving fails.
  Future<void> save(Wish wish) async {
    if (_busy.any((w) => w.isThis(wish.draft))) return;
    _busy.add(wish);
    final draft = wish.draft;
    if (state.hasValue) state = AsyncData([draft, ...state.requireValue]);
    try {
      final kept = await ref
          .read(reelsRepositoryProvider)
          .savePlace(wish.toJson());
      if (!ref.mounted) return;
      if (state.hasValue) {
        state = AsyncData([
          kept,
          for (final k in state.requireValue)
            if (k != draft && k.id != kept.id) k,
        ]);
      } else {
        ref.invalidateSelf();
      }
    } catch (_) {
      if (ref.mounted && state.hasValue) {
        state = AsyncData([
          for (final k in state.requireValue)
            if (k != draft) k,
        ]);
      }
      rethrow;
    } finally {
      _busy.remove(wish);
    }
  }

  Future<void> drop(KeptPlace kept) async {
    // Still being saved.
    if (kept.id.isEmpty) return;
    final before = state.value ?? const <KeptPlace>[];
    state = AsyncData([
      for (final k in before)
        if (k.id != kept.id) k,
    ]);
    try {
      await ref.read(reelsRepositoryProvider).removePlace(kept.id);
    } catch (_) {
      if (ref.mounted) {
        state = AsyncData([kept, ...?state.value]);
      }
      rethrow;
    }
  }
}

/// Saves a place for later, or takes it out again. The same everywhere.
class SaveHeart extends ConsumerStatefulWidget {
  const SaveHeart(this.wish, {super.key, this.onPhoto = false});
  final Wish wish;

  /// White behind it, to be seen on any picture.
  final bool onPhoto;

  @override
  ConsumerState<SaveHeart> createState() => _SaveHeartState();
}

class _SaveHeartState extends ConsumerState<SaveHeart> {
  Future<void> _tap(KeptPlace? kept) async {
    final router = GoRouter.maybeOf(context);
    // Taking it out may take this heart away too, so what is said outlives it.
    final page = Navigator.of(context).context;
    final inSheet = ModalRoute.of(context) is PopupRoute;
    final list = ref.read(keptPlacesProvider.notifier);
    if (ref.read(sessionProvider).value == null) {
      list.afterSignIn(widget.wish);
      final here = router?.routerDelegate.currentConfiguration.uri.toString();
      router?.push('/login/user?next=${Uri.encodeComponent(here ?? '/')}');
      return;
    }
    try {
      if (kept == null) {
        await list.save(widget.wish);
        if (!page.mounted) return;
        hueToast(
          page,
          'Saved for later. Find it under Add in any trip',
          action: router == null ? null : 'See saved',
          onAction: () => router?.push('/account/saved'),
        );
      } else {
        await list.drop(kept);
        if (!page.mounted) return;
        hueToast(
          page,
          'Removed from Saved',
          action: 'Undo',
          onAction: () => list.save(Wish.kept(kept)).ignore(),
        );
      }
    } catch (e) {
      if (page.mounted) sayFailed(page, hueError(e), inSheet: inSheet);
    }
  }

  @override
  Widget build(BuildContext context) {
    final kept = ref
        .watch(keptPlacesProvider)
        .value
        ?.where(widget.wish.isThis)
        .firstOrNull;
    return HeartButton(
      saved: kept != null,
      name: widget.wish.name,
      onPhoto: widget.onPhoto,
      onTap: () => _tap(kept),
    );
  }
}

/// The heart itself, for a place or a trip.
class HeartButton extends StatelessWidget {
  const HeartButton({
    super.key,
    required this.saved,
    required this.name,
    required this.onTap,
    this.onPhoto = false,
  });
  final bool saved;
  final String name;
  final VoidCallback onTap;
  final bool onPhoto;

  @override
  Widget build(BuildContext context) {
    final icon = AnimatedSwitcher(
      duration: HueMotion.of(context),
      transitionBuilder: (child, on) =>
          ScaleTransition(scale: on, child: child),
      child: Icon(
        saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        key: ValueKey(saved),
        size: onPhoto ? 20 : 24,
        color: saved ? Hue.brand : Hue.ink2,
      ),
    );
    return Semantics(
      selected: saved,
      child: IconButton(
        tooltip: saved ? 'Remove $name from Saved' : 'Save $name',
        onPressed: onTap,
        padding: EdgeInsets.zero,
        icon: onPhoto
            ? DecoratedBox(
                decoration: BoxDecoration(
                  color: Hue.white,
                  shape: BoxShape.circle,
                ),
                child: Padding(padding: const EdgeInsets.all(8), child: icon),
              )
            : icon,
      ),
    );
  }
}

/// A toast is behind an open sheet, so there a failure is said on top of it.
void sayFailed(BuildContext context, String text, {required bool inSheet}) {
  if (!inSheet) return hueToast(context, text);
  showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      content: Text(text),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK')),
      ],
    ),
  );
}

/// How saved places are sorted: the four things people look for.
const keptGroups = ['Stays', 'Food', 'Things to do', 'Sights'];

String keptGroup(KeptPlace k) => switch (k.category) {
  'stay' => 'Stays',
  'food' => 'Food',
  'activity' => 'Things to do',
  _ => 'Sights',
};

/// "All", then each group that has something in it, with how many.
class KeptChips extends StatelessWidget {
  const KeptChips({
    super.key,
    required this.places,
    required this.value,
    required this.onChanged,
  });
  final List<KeptPlace> places;

  /// Empty: all of them.
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    int count(String g) => places.where((k) => keptGroup(k) == g).length;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          HueChip(
            'All ${places.length}',
            selected: value.isEmpty,
            onTap: () => onChanged(''),
          ),
          for (final g in keptGroups)
            if (count(g) > 0) ...[
              const SizedBox(width: 8),
              HueChip(
                '$g ${count(g)}',
                selected: value == g,
                onTap: () => onChanged(value == g ? '' : g),
              ),
            ],
        ],
      ),
    );
  }
}

/// One saved place in a list.
class KeptRow extends StatelessWidget {
  const KeptRow({
    super.key,
    required this.kept,
    required this.trailing,
    this.onTap,
    this.sub = '',
  });
  final KeptPlace kept;
  final List<Widget> trailing;
  final VoidCallback? onTap;

  /// Empty: what kind of place it is.
  final String sub;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
      child: Row(
        children: [
          KindMark(reelItemKind(kept.category), size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  kept.place.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.body(15, weight: FontWeight.w700, height: 1.3),
                ),
                const SizedBox(height: 2),
                Text(
                  sub.isNotEmpty
                      ? sub
                      : [
                          switch (keptGroup(kept)) {
                            'Stays' => 'Stay',
                            'Food' => 'Food',
                            'Things to do' => 'Activity',
                            _ => 'Sight',
                          },
                          if (kept.reelId.isNotEmpty) 'from a reel',
                        ].join(', '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.body(13, color: Hue.muted),
                ),
              ],
            ),
          ),
          ...trailing,
        ],
      ),
    ),
  );
}
