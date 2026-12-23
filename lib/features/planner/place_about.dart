import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import 'plan_extras.dart' show openExternal;
import 'planner_models.dart';
import 'planner_repository.dart';

/// What to know before going: photos, rating, hours and reviews live from
/// Google, and our own guide to what it is like and how busy it gets.
class PlaceAbout extends ConsumerWidget {
  const PlaceAbout({
    super.key,
    required this.ask,
    this.guide,
    this.guideLoading,
    this.date,
    this.mapsUrl = '',
  });
  final PlaceAsk ask;

  /// The way to the map when Google's details do not load.
  final String mapsUrl;

  /// Saved with the trip already. Null: asked for here.
  final PlaceGuide? guide;

  /// Given when someone else fetches [guide].
  final bool? guideLoading;

  /// The day they go, to say whether it is open then.
  final DateTime? date;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final google = ref.watch(placeGoogleProvider(ask));
    final fetched = guide == null && guideLoading == null && ask.hasGuide
        ? ref.watch(placeGuideProvider(ask))
        : null;
    final ours = guide ?? fetched?.asData?.value;
    final writing = guideLoading ?? fetched?.isLoading ?? false;
    final place = google.asData?.value;
    final hasGuide = ours != null && !ours.isEmpty;
    if (!google.isLoading && place == null && !writing && !hasGuide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'We could not load more about this place.',
            style: Hue.body(14, color: Hue.muted),
          ),
          if (mapsUrl.isNotEmpty) ...[
            const SizedBox(height: 10),
            _LinkChip('Google Maps', Icons.map_outlined, mapsUrl),
          ],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (google.isLoading)
          const HueLoading(height: 170)
        else if (place != null) ...[
          if (place.photos.isNotEmpty) _Photos(place.photos),
          _Rating(place, food: ask.kind == 'Food'),
          if (place.hours.isNotEmpty) _Hours(place.hours, date: date),
        ],
        if (writing) ...[
          const SizedBox(height: 14),
          const HueLoading(height: 120),
          const SizedBox(height: 6),
          Text(
            'Writing what to expect there',
            style: Hue.body(13, color: Hue.muted),
          ),
        ] else if (hasGuide) ...[
          const SizedBox(height: 14),
          GuideView(ours),
        ],
        if (place == null && mapsUrl.isNotEmpty && !google.isLoading) ...[
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: _LinkChip('Google Maps', Icons.map_outlined, mapsUrl),
          ),
        ],
        if (place != null) ...[
          if (place.reviews.isNotEmpty) ...[
            const SizedBox(height: 22),
            _Reviews(place),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (place.mapsUrl.isNotEmpty)
                _LinkChip('Google Maps', Icons.map_outlined, place.mapsUrl),
              if (place.website.isNotEmpty)
                _LinkChip('Website', Icons.language_rounded, place.website),
              if (place.phone.isNotEmpty)
                _LinkChip(
                  'Call',
                  Icons.call_outlined,
                  'tel:${place.phone.replaceAll(RegExp(r'[^\d+]'), '')}',
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _LinkChip extends StatelessWidget {
  const _LinkChip(this.label, this.icon, this.url);
  final String label;
  final IconData icon;
  final String url;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () => openExternal(context, url),
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      backgroundColor: Hue.white,
      foregroundColor: Hue.ink,
      side: const BorderSide(color: Hue.line),
      textStyle: Hue.body(14, weight: FontWeight.w600),
    ),
    icon: Icon(icon, size: 18, color: Hue.link),
    label: Text(label),
  );
}

class _Photos extends StatefulWidget {
  const _Photos(this.photos);
  final List<PlacePhoto> photos;

  @override
  State<_Photos> createState() => _PhotosState();
}

class _PhotosState extends State<_Photos> {
  int _at = 0;

  @override
  Widget build(BuildContext context) {
    final p = widget.photos[_at.clamp(0, widget.photos.length - 1)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: 190,
            child: Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  itemCount: widget.photos.length,
                  onPageChanged: (i) => setState(() => _at = i),
                  itemBuilder: (_, i) => Semantics(
                    image: true,
                    label: 'Photo ${i + 1} of ${widget.photos.length}',
                    child: StockArt(widget.photos[i].url(900)),
                  ),
                ),
                if (widget.photos.length > 1)
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: IgnorePointer(
                      child: HueBadge(
                        '${_at + 1} of ${widget.photos.length}',
                        bg: const Color(0xB312232A),
                        fg: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        InkWell(
          onTap: p.byUrl.isEmpty ? null : () => openExternal(context, p.byUrl),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              p.by.isEmpty
                  ? 'Photo: Google Maps'
                  : 'Photo by ${p.by}, Google Maps',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Hue.body(12, color: Hue.muted),
            ),
          ),
        ),
      ],
    );
  }
}

class _Rating extends StatelessWidget {
  const _Rating(this.place, {required this.food});
  final GooglePlace place;
  final bool food;

  @override
  Widget build(BuildContext context) {
    final price = food
        ? const ['', 'Cheap', 'Mid-range', 'Expensive', 'Very expensive'][place
              .price
              .clamp(0, 4)]
        : '';
    if (place.rating == null && price.isEmpty) return const SizedBox.shrink();
    return InkWell(
      onTap: place.reviewsUrl.isEmpty
          ? null
          : () => openExternal(context, place.reviewsUrl),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            const Icon(Icons.star_rounded, size: 20, color: Hue.orange),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                [
                  if (place.rating != null)
                    '${ratingWords(place.rating!, place.ratingCount)} on Google Maps',
                  price,
                ].where((e) => e.isNotEmpty).join(' · '),
                style: Hue.body(14, weight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The hours for the day they go; the whole week on a tap.
class _Hours extends StatefulWidget {
  const _Hours(this.hours, {this.date});
  final List<String> hours;
  final DateTime? date;

  @override
  State<_Hours> createState() => _HoursState();
}

class _HoursState extends State<_Hours> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    // Google lists Monday first.
    final day = widget.date;
    final row = widget.hours.length == 7 && day != null
        ? widget.hours[day.weekday - 1]
        : null;
    final cut = row?.indexOf(': ') ?? -1;
    final name = cut > 0 ? row!.substring(0, cut) : '';
    final when = cut > 0 ? row!.substring(cut + 2) : '';
    final closed = when.toLowerCase() == 'closed';
    return Semantics(
      expanded: _open,
      child: InkWell(
        onTap: () => setState(() => _open = !_open),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.schedule_rounded,
                size: 20,
                color: closed ? Hue.warn : Hue.muted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AnimatedSize(
                  duration: HueMotion.of(context, HueMotion.soft),
                  curve: HueMotion.curve,
                  alignment: Alignment.topLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        when.isEmpty
                            ? 'Opening hours'
                            : closed
                            ? 'Closed on the $name you go'
                            : '$when on the $name you go',
                        style: Hue.body(
                          14,
                          weight: FontWeight.w600,
                          color: closed ? Hue.warn : Hue.ink,
                        ),
                      ),
                      if (_open) ...[
                        const SizedBox(height: 4),
                        for (final h in widget.hours)
                          Text(
                            h,
                            style: Hue.body(13, color: Hue.ink2, height: 1.6),
                          ),
                        Text(
                          'From Google Maps. Holidays can differ.',
                          style: Hue.body(12, color: Hue.muted, height: 1.6),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Icon(
                _open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                color: Hue.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Our guide: what it is, how busy, when to go and what to bring.
class GuideView extends StatelessWidget {
  const GuideView(this.guide, {super.key});
  final PlaceGuide guide;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(guide.about, style: Hue.body(15, height: 1.5)),
      const SizedBox(height: 14),
      HueCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (guide.crowd.isNotEmpty)
              _fact(
                Icons.groups_rounded,
                'Crowds',
                guide.crowdWords,
                note: guide.crowdNote,
                extra: _CrowdBars(guide.crowdLevel),
              ),
            if (guide.best.isNotEmpty)
              _fact(Icons.wb_twilight_rounded, 'Best time', guide.best),
            if (guide.takes.isNotEmpty)
              _fact(Icons.timelapse_rounded, 'Time needed', guide.takes),
          ],
        ),
      ),
      if (guide.expect.isNotEmpty)
        _list('What to expect', guide.expect, Icons.circle, 6),
      if (guide.tips.isNotEmpty)
        _list('Good to know', guide.tips, Icons.check_rounded, 16),
      const SizedBox(height: 10),
      Text(
        'Our guide, written with AI. Crowds are what is usual, not live.',
        style: Hue.body(12, color: Hue.muted),
      ),
    ],
  );

  Widget _fact(
    IconData icon,
    String label,
    String value, {
    String note = '',
    Widget? extra,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: Hue.link),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: Hue.body(14, color: Hue.muted)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      value,
                      textAlign: TextAlign.end,
                      style: Hue.body(14, weight: FontWeight.w700),
                    ),
                  ),
                  if (extra != null) ...[const SizedBox(width: 10), extra],
                ],
              ),
              if (note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    note,
                    style: Hue.body(13, color: Hue.ink2, height: 1.4),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _list(String title, List<String> rows, IconData icon, double size) =>
      Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Hue.body(15, weight: FontWeight.w700)),
            const SizedBox(height: 6),
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 22,
                      height: 21,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Icon(icon, size: size, color: Hue.link),
                      ),
                    ),
                    Expanded(
                      child: Text(row, style: Hue.body(14, height: 1.45)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
}

/// One to four bars, the words beside it say the same.
class _CrowdBars extends StatelessWidget {
  const _CrowdBars(this.level);
  final int level;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 20,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 1; i <= 4; i++)
            Container(
              width: 5,
              height: 4.0 + i * 3,
              margin: const EdgeInsets.only(left: 3, bottom: 2),
              decoration: BoxDecoration(
                color: i <= level ? Hue.brand : Hue.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
        ],
      ),
    ),
  );
}

class _Reviews extends StatelessWidget {
  const _Reviews(this.place);
  final GooglePlace place;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Google Maps reviews', style: Hue.body(15, weight: FontWeight.w700)),
      Text(
        'In the order Google finds most relevant.',
        style: Hue.body(12, color: Hue.muted),
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: 60 + MediaQuery.textScalerOf(context).scale(118),
        child: ListView.separated(
          clipBehavior: Clip.none,
          scrollDirection: Axis.horizontal,
          itemCount: place.reviews.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (_, i) => _card(context, place.reviews[i]),
        ),
      ),
      if (place.reviewsUrl.isNotEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: () => openExternal(context, place.reviewsUrl),
            child: Text(
              'All reviews on Google Maps',
              style: Hue.body(14, weight: FontWeight.w700, color: Hue.link),
            ),
          ),
        ),
    ],
  );

  Widget _card(BuildContext context, PlaceReview r) => SizedBox(
    width: 280,
    child: HueCard(
      padding: const EdgeInsets.all(14),
      onTap: () => _open(context, r),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ReviewBy(r),
          const SizedBox(height: 8),
          Expanded(
            child: Text(
              r.text.replaceAll(RegExp(r'\s+'), ' '),
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: Hue.body(13, height: 1.45),
            ),
          ),
        ],
      ),
    ),
  );

  void _open(BuildContext context, PlaceReview r) => showHueSheet<void>(
    context,
    title: 'Review on Google Maps',
    builder: (sheetContext, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: r.byUrl.isEmpty
              ? null
              : () => openExternal(sheetContext, r.byUrl),
          child: _ReviewBy(r),
        ),
        const SizedBox(height: 12),
        Text(r.text, style: Hue.body(14, height: 1.5)),
        if (r.url.isNotEmpty) ...[
          const SizedBox(height: 16),
          HueButton(
            'See it on Google Maps',
            icon: Icons.map_outlined,
            secondary: true,
            onPressed: () => openExternal(sheetContext, r.url),
          ),
        ],
      ],
    ),
  );
}

class _ReviewBy extends StatelessWidget {
  const _ReviewBy(this.review);
  final PlaceReview review;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      HueAvatar(name: review.by, image: review.byPhoto, size: 32),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              review.by,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Hue.body(13, weight: FontWeight.w700),
            ),
            Semantics(
              label: '${review.rating} of 5 stars, ${review.when}',
              excludeSemantics: true,
              child: Row(
                children: [
                  for (var i = 1; i <= 5; i++)
                    Icon(
                      Icons.star_rounded,
                      size: 14,
                      color: i <= review.rating ? Hue.orange : Hue.line,
                    ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      review.when,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Hue.body(12, color: Hue.muted),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
