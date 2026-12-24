import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../shared/hue/hue_kit.dart';
import 'journal_screen.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'trip_mode.dart';
import 'trip_photos.dart';

/// Apps take about ten pictures at a time.
const maxRecapDays = 8;

/// One picture of the recap.
class RecapCard {
  const RecapCard({
    required this.id,
    required this.title,
    this.small = '',
    this.text = '',
    this.places = const [],
    this.photos = const [],
  });
  final String id;
  final String title;
  final String small;

  /// What they wrote: left out when the words are off.
  final String text;
  final List<String> places;

  /// The ones it can show; a tap goes to the next.
  final List<TripPhoto> photos;
}

/// The cover, a picture for each day that has something, and what they saw.
/// Only photos that may be shared.
List<RecapCard> recapOf(PlanView plan, Journal journal) {
  final photos = [
    for (final p in journal.photos)
      if (p.shared) p,
  ];
  final days = [
    for (final d in plan.days)
      if (photos.any((p) => p.day == d.n) || d.line.isNotEmpty) d,
  ];
  // Too many: the days with photos go first, still in order.
  final kept = days.length <= maxRecapDays
      ? days
      : ([
          ...days.where((d) => photos.any((p) => p.day == d.n)),
          ...days.where((d) => !photos.any((p) => p.day == d.n)),
        ].take(maxRecapDays).toList()..sort((a, b) => a.n - b.n));
  final seen = [for (final d in plan.days) ...seenOn(d)];
  return [
    RecapCard(
      id: 'cover',
      title: plan.summary.title,
      small: plan.summary.dateRange,
      text: tripFacts(plan, 0),
      photos: photos,
    ),
    for (final d in kept)
      RecapCard(
        id: 'day ${d.n}',
        title: 'Day ${d.n}',
        small: d.where,
        text: d.line,
        // Not the cover's again, when the day has another.
        photos: [
          for (final p in photos)
            if (p.day == d.n && p != photos.first) p,
          for (final p in photos)
            if (p.day == d.n && p == photos.first) p,
        ],
      ),
    if (seen.isNotEmpty)
      RecapCard(id: 'seen', title: 'What we saw', places: seen),
  ];
}

/// Pictures of the trip to send or post, made on the phone.
class RecapScreen extends ConsumerStatefulWidget {
  const RecapScreen({super.key, required this.planId});
  final String planId;

  @override
  ConsumerState<RecapScreen> createState() => _RecapScreenState();
}

class _RecapScreenState extends ConsumerState<RecapScreen> {
  static const _shapes = {'Story': Size(360, 640), 'Post': Size(360, 450)};
  String _shape = 'Story';
  bool _words = true;
  bool _busy = false;
  final _out = <String>{};
  final _photo = <String, int>{};
  final _keys = <String, GlobalKey>{};

  TripPhoto? _of(RecapCard card) => card.photos.isEmpty
      ? null
      : card.photos[(_photo[card.id] ?? 0) % card.photos.length];

  ImageProvider _image(TripPhoto photo) => ResizeImage(
    ref.read(photoImageProvider)(photo),
    width: 1920,
    height: 1920,
    policy: ResizeImagePolicy.fit,
  );

  Future<void> _share(List<RecapCard> cards) async {
    setState(() => _busy = true);
    try {
      // A card is only drawn whole once its photo is there.
      for (final card in cards) {
        final photo = _of(card);
        if (photo == null) continue;
        Object? failed;
        await precacheImage(
          _image(photo),
          context,
          onError: (e, _) => failed = e,
        );
        if (failed != null) {
          if (mounted) hueToast(context, 'A photo could not load. Try again.');
          return;
        }
        if (!mounted) return;
      }
      await WidgetsBinding.instance.endOfFrame;
      final files = <XFile>[];
      for (final card in cards) {
        final box = _keys[card.id]!.currentContext!.findRenderObject()!;
        files.add(
          XFile.fromData(
            await cardPng(box as RenderRepaintBoundary),
            mimeType: 'image/png',
          ),
        );
      }
      if (!mounted) return;
      final box = context.findRenderObject()! as RenderBox;
      await SharePlus.instance.share(
        ShareParams(
          files: files,
          // Not XFile's own name: on phones it is dropped, and nothing is saved.
          fileNameOverrides: [
            for (var i = 1; i <= files.length; i++) 'trip-$i.png',
          ],
          sharePositionOrigin: Rect.fromLTWH(
            0,
            box.size.height - 90,
            box.size.width,
            80,
          ),
        ),
      );
    } catch (_) {
      if (mounted) hueToast(context, 'The pictures could not be made');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    void back() => context.canPop()
        ? context.pop()
        : context.go('/trips/plan/${widget.planId}/journal');
    final planAsync = ref.watch(planProvider(widget.planId));
    final journalAsync = ref.watch(journalProvider(widget.planId));
    final plan = planAsync.asData?.value;
    final journal = journalAsync.asData?.value;
    if (plan == null || journal == null) {
      final error = planAsync.error ?? journalAsync.error;
      return HuePage(
        back: true,
        onBack: back,
        title: 'Pictures to share',
        children: [
          if (error != null)
            HueError(
              error: error,
              onRetry: () {
                ref.invalidate(planProvider(widget.planId));
                ref.invalidate(journalProvider(widget.planId));
              },
            )
          else
            const HueLoading(height: 420),
        ],
      );
    }
    final cards = recapOf(plan, journal);
    final chosen = [
      for (final c in cards)
        if (!_out.contains(c.id)) c,
    ];
    final size = _shapes[_shape]!;
    final height = (MediaQuery.sizeOf(context).height * 0.52).clamp(300, 520);
    final width = size.width * height / size.height;
    return HuePage(
      back: true,
      onBack: back,
      title: 'Pictures to share',
      sub: 'Tap one to change its photo',
      footer: HueButton(
        chosen.length == 1
            ? 'Share 1 picture'
            : 'Share ${chosen.length} pictures',
        icon: Icons.ios_share_rounded,
        busy: _busy,
        onPressed: chosen.isEmpty ? null : () => _share(chosen),
      ),
      children: [
        HueSegment(
          options: _shapes.keys.toList(),
          value: _shape,
          onChanged: (v) => setState(() => _shape = v),
        ),
        // Not a lazy list: every card has to be drawn to become a picture.
        SingleChildScrollView(
          key: const ValueKey('cards'),
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              for (final card in cards)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Column(
                    children: [
                      Opacity(
                        opacity: _out.contains(card.id) ? 0.35 : 1,
                        child: GestureDetector(
                          onTap: card.photos.length < 2 || _busy
                              ? null
                              : () => setState(
                                  () => _photo[card.id] =
                                      (_photo[card.id] ?? 0) + 1,
                                ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: SizedBox(
                              width: width,
                              height: height.toDouble(),
                              child: FittedBox(
                                child: RepaintBoundary(
                                  key: _keys[card.id] ??= GlobalKey(),
                                  child: RecapPicture(
                                    card: card,
                                    size: size,
                                    words: _words,
                                    image: switch (_of(card)) {
                                      final p? => _image(p),
                                      null => null,
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Checkbox(
                        value: !_out.contains(card.id),
                        activeColor: Hue.link,
                        semanticLabel: 'Share ${card.title}',
                        onChanged: _busy
                            ? null
                            : (on) => setState(
                                () => on!
                                    ? _out.remove(card.id)
                                    : _out.add(card.id),
                              ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        HueSwitchRow(
          title: 'Show what we wrote',
          value: _words,
          onChanged: (v) => setState(() => _words = v),
        ),
        if (plan.summary.isLive(ref.watch(clockProvider)()))
          Text(
            'You are still travelling: these show where you are.',
            style: Hue.body(14, color: Hue.warn, height: 1.45),
          ),
      ],
    );
  }
}

/// A card as a PNG, 1080 pixels wide.
Future<Uint8List> cardPng(RenderRepaintBoundary box) async {
  final image = await box.toImage(pixelRatio: 1080 / box.size.width);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// How one picture looks. Always the same size, whatever the phone's text size:
/// it is a picture, not a page.
class RecapPicture extends StatelessWidget {
  const RecapPicture({
    super.key,
    required this.card,
    required this.size,
    required this.words,
    this.image,
  });
  final RecapCard card;
  final Size size;
  final bool words;
  final ImageProvider? image;

  @override
  Widget build(BuildContext context) {
    final cover = card.id == 'cover';
    final text = words || cover ? card.text : '';
    final tall = size.height > 500;
    final inside = Padding(
      // Stories cover the edges with their own buttons.
      padding: EdgeInsets.fromLTRB(26, tall ? 64 : 26, 26, tall ? 64 : 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Spacer(),
          if (card.small.isNotEmpty)
            Text(
              card.small,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Hue.body(15, color: Colors.white),
            ),
          Text(
            card.title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: Hue.display(cover ? 44 : 34, color: Colors.white),
          ),
          if (text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                text,
                maxLines: tall ? 7 : 4,
                overflow: TextOverflow.ellipsis,
                style: Hue.body(17, color: Colors.white, height: 1.45),
              ),
            ),
          if (card.places.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: _Places(card.places, tall ? 10 : 6),
            ),
          const SizedBox(height: 16),
          Text(
            'Made with TravelHues',
            style: Hue.body(11, color: Colors.white),
          ),
        ],
      ),
    );
    return MediaQuery.withNoTextScaling(
      child: SizedBox.fromSize(
        size: size,
        child: DecoratedBox(
          decoration: const BoxDecoration(color: Hue.green),
          child: image == null
              ? inside
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    Image(
                      image: image!,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    ),
                    // White words stay readable on a bright photo.
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [0.3, 0.62, 1],
                          colors: [
                            Color(0x0012232A),
                            Color(0x9912232A),
                            Color(0xE612232A),
                          ],
                        ),
                      ),
                    ),
                    inside,
                  ],
                ),
        ),
      ),
    );
  }
}

class _Places extends StatelessWidget {
  const _Places(this.names, this.most);
  final List<String> names;
  final int most;

  @override
  Widget build(BuildContext context) {
    final shown = names.length > most ? names.take(most - 1) : names;
    final more = names.length - shown.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final name in [...shown, if (more > 0) 'and $more more'])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Hue.body(18, weight: FontWeight.w600, color: Colors.white),
            ),
          ),
      ],
    );
  }
}
