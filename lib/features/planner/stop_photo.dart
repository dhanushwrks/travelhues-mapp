import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import 'plan_extras.dart' show openExternal;
import 'planner_models.dart';
import 'planner_repository.dart';

/// What to ask for a picture of [item], or null when there is nothing to show:
/// a flight, a ride, a note, or a stay that is only a gap to fill.
PlaceAsk? photoAsk(
  PlanItem item, {
  required String town,
  required String destination,
}) {
  final id = item.place?.placeId ?? '';
  final shows = switch (item.kind) {
    'Sight' || 'Activity' || 'Food' => true,
    'Stay' => id.isNotEmpty || item.done || item.photos.isNotEmpty,
    _ => false,
  };
  if (!shows || item.title.trim().isEmpty) return null;
  return PlaceAsk(
    placeId: id,
    name: item.title,
    place: town,
    destination: destination,
    kind: item.kind,
    own: item.photos.firstOrNull ?? '',
    by: item.by,
  );
}

/// The picture on top of a stop's card, with who took it. Takes no room when
/// Google has none.
class StopPhoto extends ConsumerWidget {
  const StopPhoto(this.ask, {super.key, this.height = 150, this.onTap});
  final PlaceAsk ask;
  final double height;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(placePhotoProvider(ask));
    final photo = async.asData?.value;
    // A place we know nearly always has one: keep its room, so the list below
    // does not jump.
    final waiting =
        async.isLoading && (ask.placeId.isNotEmpty || ask.own.isNotEmpty);
    return AnimatedSize(
      duration: HueMotion.of(context, HueMotion.soft),
      curve: HueMotion.curve,
      alignment: Alignment.topCenter,
      child: photo == null && !waiting
          ? const SizedBox(width: double.infinity)
          : SizedBox(
              height: height,
              width: double.infinity,
              child: ColoredBox(
                color: Hue.sand,
                child: photo == null
                    ? null
                    : Stack(
                        fit: StackFit.expand,
                        children: [
                          Semantics(
                            image: true,
                            label: ask.name,
                            child: StockArt(
                              photo.url(800),
                              fallback: ColoredBox(color: Hue.sand),
                            ),
                          ),
                          if (onTap != null)
                            Material(
                              type: MaterialType.transparency,
                              child: InkWell(onTap: onTap),
                            ),
                          if (photo.credit.isNotEmpty) Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: Align(
                              alignment: Alignment.bottomLeft,
                              child: PhotoCredit(photo),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
    );
  }
}

/// Google asks for the photographer's name next to every photo.
class PhotoCredit extends StatelessWidget {
  const PhotoCredit(this.photo, {super.key});
  final PlacePhoto photo;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: photo.byUrl.isEmpty
        ? null
        : () => openExternal(context, photo.byUrl),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(8, 16, 24, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xB312232A),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          photo.credit,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Hue.body(11, color: Colors.white),
        ),
      ),
    ),
  );
}

/// The small picture of a day in the overview: its first place with a photo,
/// or our own drawing of the town.
class DayPhoto extends ConsumerWidget {
  const DayPhoto(this.asks, {super.key, required this.art});
  final List<PlaceAsk> asks;

  /// A [StockArt] source.
  final String art;

  /// The first of [asks] that has a photo, looked up one after the other.
  static PlacePhoto? of(WidgetRef ref, List<PlaceAsk> asks) {
    for (final ask in asks.take(3)) {
      final async = ref.watch(placePhotoProvider(ask));
      if (async.isLoading) return null;
      final photo = async.asData?.value;
      if (photo != null) return photo;
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photo = of(ref, asks);
    final drawing = StockArt(art);
    return HueSwap(
      id: photo?.name ?? '',
      child: photo == null
          ? SizedBox.expand(child: drawing)
          : SizedBox.expand(child: StockArt(photo.url(400), fallback: drawing)),
    );
  }
}

/// Who took the small pictures of the overview, all in one line.
class PhotoCredits extends ConsumerWidget {
  const PhotoCredits(this.days, {super.key});
  final List<List<PlaceAsk>> days;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final by = <String, PlacePhoto>{};

    /// "Photo by Nila", for the creator's own.
    final own = <String>{};
    for (final asks in days) {
      final photo = DayPhoto.of(ref, asks);
      if (photo == null) continue;
      photo.from.isEmpty
          ? own.add(photo.by)
          : by.putIfAbsent(photo.by, () => photo);
    }
    own.remove('');
    if (by.isEmpty && own.isEmpty) return const SizedBox.shrink();
    final style = Hue.body(12, color: Hue.muted, height: 1.5);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        children: [
          for (final o in own)
            Text('$o${by.isEmpty ? '' : '. '}', style: style),
          if (by.isNotEmpty) Text('Photos on Google Maps by ', style: style),
          for (final (i, p) in by.values.indexed)
            InkWell(
              onTap: p.byUrl.isEmpty
                  ? null
                  : () => openExternal(context, p.byUrl),
              child: Text(
                '${p.by.isEmpty ? 'others' : p.by}${i == by.length - 1 ? '' : ', '}',
                style: style.copyWith(
                  decoration: p.byUrl.isEmpty ? null : TextDecoration.underline,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
