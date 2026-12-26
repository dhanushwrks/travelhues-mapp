import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_compress/video_compress.dart';

import '../../shared/hue/hue_kit.dart';
import 'service_forms.dart';
import 'studio_api.dart';

/// Picks and shrinks a video. Replaced in tests, where no phone answers.
final videoPrepProvider = Provider<VideoPrep>((_) => const VideoPrep());

typedef ReadyVideo = ({XFile file, Uint8List? poster});

class VideoPrep {
  const VideoPrep();

  /// The server takes 40 MB.
  static const biggest = 40 * 1000 * 1000;
  static const _longest = Duration(seconds: 60);

  Future<XFile?> pick() => ImagePicker().pickVideo(source: ImageSource.gallery);

  /// Phones film at sizes nobody should wait for on mobile data: this makes
  /// it about 540 by 960 and at most a minute long.
  Future<ReadyVideo> prepare(
    XFile picked,
    void Function(double done) onProgress,
  ) async {
    if (kIsWeb) return (file: picked, poster: null);
    Uint8List? poster;
    try {
      poster = await VideoCompress.getByteThumbnail(
        picked.path,
        quality: 70,
        position: -1,
      );
    } catch (_) {
      // The trip's own picture stands in.
    }
    final watch = VideoCompress.compressProgress$.subscribe(
      (percent) => onProgress((percent / 100).clamp(0, 1).toDouble()),
    );
    try {
      final info = await VideoCompress.getMediaInfo(picked.path);
      final length = ((info.duration ?? 0) / 1000).ceil();
      final long = length > _longest.inSeconds;
      final android = defaultTargetPlatform == TargetPlatform.android;
      final small = await VideoCompress.compressVideo(
        picked.path,
        quality: VideoQuality.Res960x540Quality,
        startTime: long ? 0 : null,
        // The package means different things by this: on Android the seconds
        // to cut off the end, on iPhone the seconds to keep.
        duration: !long
            ? null
            : android
            ? length - _longest.inSeconds
            : _longest.inSeconds,
        includeAudio: true,
      );
      final path = small?.path;
      if (path != null && small?.isCancel != true) {
        final file = XFile(path);
        if (await file.length() > 0) return (file: file, poster: poster);
      }
    } catch (_) {
      // Some phones cannot: the video goes as it is, when it is small enough.
    } finally {
      watch.unsubscribe();
    }
    return (file: picked, poster: poster);
  }

  Future<void> tidy() async {
    if (kIsWeb) return;
    try {
      await VideoCompress.deleteAllCache();
    } catch (_) {}
  }
}

/// Adds a video, or changes one. [fixed]: for this trip and no other.
Future<void> showVideoForm(
  BuildContext context, {
  Json? video,
  String tripId = '',
  bool fixed = false,
}) => showHueSheet<void>(
  context,
  title: video == null ? 'Add a video' : 'Change this video',
  sub: video != null
      ? ''
      : fixed
      ? 'A tap on it opens this trip.'
      : 'A tap on it opens the trip you pick.',
  builder: (_, _) => _VideoForm(video: video, tripId: tripId, fixed: fixed),
);

Future<void> removeVideo(
  BuildContext context,
  WidgetRef ref,
  Json video,
) async {
  final sure = await showHueSheet<bool>(
    context,
    title: 'Remove this video?',
    sub: 'It stops playing on Home and Discover. The trip stays.',
    builder: (context, _) => HueButton(
      'Remove it',
      onPressed: () => Navigator.of(context).pop(true),
    ),
  );
  if (sure != true || !context.mounted) return;
  try {
    await ref.read(studioApiProvider).removeVideo(video.s('id'));
    ref.invalidate(studioVideosProvider);
    if (context.mounted) hueToast(context, 'Removed');
  } catch (e) {
    if (context.mounted) hueToast(context, hueError(e));
  }
}

/// The videos of one trip, on its own page and where it is published.
class TripVideos extends ConsumerWidget {
  const TripVideos({super.key, required this.tripId});
  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = [
      for (final v
          in ref.watch(studioVideosProvider).asData?.value ?? const <Json>[])
        if (v.s('templateId') == tripId) v,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('TRIP VIDEO (OPTIONAL)', style: Hue.label()),
        const SizedBox(height: 8),
        for (final v in list)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _VideoRow(
              v,
              onEdit: () => showVideoForm(
                context,
                video: v,
                tripId: tripId,
                fixed: true,
              ),
              onRemove: () => removeVideo(context, ref, v),
            ),
          ),
        HueCard(
          onTap: () => showVideoForm(context, tripId: tripId, fixed: true),
          child: Row(
            children: [
              Icon(Icons.smart_display_outlined, color: Hue.link),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      list.isEmpty ? 'Add your reel' : 'Add another video',
                      style: Hue.body(14, weight: FontWeight.w700),
                    ),
                    Text(
                      'Upload it, or paste an Instagram reel or YouTube Short. '
                      'It shows on Home and Discover, and opens this trip.',
                      style: Hue.body(12, color: Hue.muted, height: 1.4),
                    ),
                  ],
                ),
              ),
              Icon(Icons.add_rounded, color: Hue.link),
            ],
          ),
        ),
      ],
    );
  }
}

/// Videos that play on Home and Discover, each opening one of the creator's
/// trips.
class StudioVideosScreen extends ConsumerStatefulWidget {
  const StudioVideosScreen({super.key, this.tripId = '', this.add = false});

  /// The trip already picked for the next video.
  final String tripId;

  /// Open the form at once.
  final bool add;

  @override
  ConsumerState<StudioVideosScreen> createState() => _StudioVideosScreenState();
}

class _StudioVideosScreenState extends ConsumerState<StudioVideosScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.add) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _form();
      });
    }
  }

  Future<void> _form([Json? video]) =>
      showVideoForm(context, video: video, tripId: widget.tripId);

  Future<void> _remove(Json video) => removeVideo(context, ref, video);

  @override
  Widget build(BuildContext context) {
    final videos = ref.watch(studioVideosProvider);
    return HuePage(
      back: true,
      title: 'Trip videos',
      sub: 'They play on Home and Discover. A tap opens your trip.',
      onRefresh: () async {
        ref.invalidate(studioVideosProvider);
        await ref
            .read(studioVideosProvider.future)
            .then((_) {}, onError: (_) {});
      },
      footer: HueButton('Add a video', onPressed: _form),
      children: [
        videos.when(
          loading: () => const HueLoading(height: 220),
          error: (e, _) => HueError(
            error: e,
            onRetry: () => ref.invalidate(studioVideosProvider),
          ),
          data: (list) => list.isEmpty
              ? HueCard(
                  child: Text(
                    'No videos yet. Show 10 to 30 seconds of a trip you '
                    'planned, and let travellers tap through to it.',
                    style: Hue.body(14, color: Hue.muted),
                  ),
                )
              : Column(
                  children: [
                    for (final v in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _VideoRow(
                          v,
                          onEdit: () => _form(v),
                          onRemove: () => _remove(v),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _VideoRow extends StatelessWidget {
  const _VideoRow(this.video, {required this.onEdit, required this.onRemove});
  final Json video;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final trip = video.m('trip');
    final cover = StockArt(trip.s('cover').isEmpty ? 'p1' : trip.s('cover'));
    final (badge, why) = video.b('hidden')
        ? ('Hidden', 'TravelHues took this one off Home.')
        : video.b('showing')
        ? ('On Home', '')
        : ('Not showing', 'Publish the trip to show it.');
    return HueCard(
      padding: const EdgeInsets.all(12),
      onTap: onEdit,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: 72,
              height: 104,
              child: video.s('poster').isEmpty
                  ? cover
                  : StockArt(video.s('poster'), fallback: cover),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HueBadge(
                  badge,
                  bg: badge == 'On Home' ? Hue.mint : Hue.hair,
                  fg: badge == 'On Home' ? Hue.green : Hue.ink,
                ),
                const SizedBox(height: 6),
                Text(
                  video.s('caption').isEmpty
                      ? trip.s('title')
                      : video.s('caption'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Hue.body(15, weight: FontWeight.w700, height: 1.3),
                ),
                if (video.s('caption').isNotEmpty)
                  Text(
                    'Opens ${trip.s('title')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Hue.body(12, color: Hue.muted),
                  ),
                const SizedBox(height: 4),
                Text(
                  '${_times(video.i('plays'), 'play')}, '
                  '${_times(video.i('opens'), 'trip open')}',
                  style: Hue.body(13),
                ),
                if (why.isNotEmpty)
                  Text(why, style: Hue.body(12, color: Hue.rust)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove',
            onPressed: onRemove,
            icon: Icon(Icons.delete_outline_rounded, color: Hue.muted),
          ),
        ],
      ),
    );
  }
}

String _times(int n, String what) => '$n $what${n == 1 ? '' : 's'}';

class _VideoForm extends ConsumerStatefulWidget {
  const _VideoForm({this.video, this.tripId = '', this.fixed = false});
  final bool fixed;
  final Json? video;
  final String tripId;

  @override
  ConsumerState<_VideoForm> createState() => _VideoFormState();
}

class _VideoFormState extends ConsumerState<_VideoForm> {
  late final _caption = TextEditingController(
    text: widget.video?.s('caption') ?? '',
  );
  final _link = TextEditingController();

  /// Where an uploaded video is on Instagram.
  late final _instagram = TextEditingController(
    text: widget.video?.s('instagramUrl') ?? '',
  );
  late String _trip = widget.video?.s('templateId') ?? widget.tripId;
  XFile? _file;

  /// What is happening and how far along, while it saves.
  String _step = '';
  double? _done;

  bool get _busy => _step.isNotEmpty;

  @override
  void dispose() {
    _caption.dispose();
    _link.dispose();
    _instagram.dispose();
    super.dispose();
  }

  void _say(String step, [double? done]) {
    if (mounted) {
      setState(() {
        _step = step;
        _done = done;
      });
    }
  }

  Future<void> _pick() async {
    try {
      final file = await ref.read(videoPrepProvider).pick();
      if (file == null || !mounted) return;
      setState(() {
        _file = file;
        _link.clear();
      });
    } catch (_) {
      if (mounted) hueToast(context, 'Could not open your videos.');
    }
  }

  Future<void> _save() async {
    final api = ref.read(studioApiProvider);
    final prep = ref.read(videoPrepProvider);
    final caption = _caption.text.trim();
    final instagram = _instagram.text.trim();
    _say('Saving');
    try {
      final old = widget.video;
      if (old != null) {
        await api.patchVideo(old.s('id'), {
          'tripId': _trip,
          'caption': caption,
          if (old.s('source') == 'upload') 'instagram': instagram,
        });
      } else {
        var url = _link.text.trim();
        var poster = '';
        final picked = _file;
        if (picked != null) {
          _say('Making it smaller', 0);
          final ready = await prep.prepare(
            picked,
            (p) => _say('Making it smaller', p),
          );
          if (await ready.file.length() > VideoPrep.biggest) {
            throw const _TooBig();
          }
          _say('Uploading', 0);
          url = await api.sendVideo(
            ready.file,
            onProgress: (p) => _say('Uploading', p),
          );
          final picture = ready.poster;
          if (picture != null) {
            // Without it the trip's own picture shows.
            poster = await api.sendPoster(picture).catchError((_) => '');
          }
          unawaited(prep.tidy());
          _say('Saving');
        }
        await api.addVideo({
          'tripId': _trip,
          'url': url,
          'caption': caption,
          if (poster.isNotEmpty) 'poster': poster,
          if (picked != null && instagram.isNotEmpty) 'instagram': instagram,
        });
      }
      ref.invalidate(studioVideosProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      hueToast(context, old == null ? 'Your video is added' : 'Saved');
    } catch (e) {
      if (!mounted) return;
      _say('');
      hueToast(
        context,
        e is _TooBig
            ? 'That video is too big. Pick a shorter one.'
            : hueError(e),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final adding = widget.video == null;
    final trips = ref.watch(studioTripsProvider);
    final list = (trips.asData?.value ?? const <Json>[])
        .where((t) => t.s('status') != 'archived')
        .toList();
    final chosen = list.where((t) => t.s('id') == _trip).firstOrNull;
    final link = _link.text.trim();
    final ready =
        chosen != null && (!adding || _file != null || link.isNotEmpty);
    return AbsorbPointer(
      absorbing: _busy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (adding) ...[
            HueCard(
              onTap: _pick,
              child: Row(
                children: [
                  Icon(
                    _file == null
                        ? Icons.video_library_outlined
                        : Icons.check_circle_rounded,
                    color: _file == null ? Hue.link : Hue.green,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _file == null ? 'Upload a video' : 'Video chosen',
                          style: Hue.body(15, weight: FontWeight.w700),
                        ),
                        Text(
                          _file == null
                              ? 'Upright works best. We keep the first minute.'
                              : 'Tap to pick another.',
                          style: Hue.body(12, color: Hue.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (_file == null) ...[
              const SizedBox(height: 14),
              Text('OR PASTE A PUBLIC LINK', style: Hue.label()),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('video-link'),
                controller: _link,
                keyboardType: TextInputType.url,
                autocorrect: false,
                onChanged: (_) => setState(() {}),
                style: Hue.body(14),
                decoration: hueInput(
                  'Instagram reel or YouTube Short',
                  label: 'Link',
                ),
              ),
              if (link.contains('instagram.')) ...[
                const SizedBox(height: 8),
                Text(
                  'It plays in Instagram\'s own player after a tap. Upload the '
                  'video instead if you want it to start by itself; you can '
                  'add the Instagram link too.',
                  style: Hue.body(13, color: Hue.muted),
                ),
              ],
            ],
            const SizedBox(height: 18),
          ],
          if (_file != null || widget.video?.s('source') == 'upload') ...[
            TextField(
              key: const ValueKey('video-instagram'),
              controller: _instagram,
              keyboardType: TextInputType.url,
              autocorrect: false,
              style: Hue.body(14),
              decoration: hueInput(
                'instagram.com/reel/…',
                label: 'The same reel on Instagram (optional)',
              ),
            ),
            const SizedBox(height: 18),
          ],
          if (!widget.fixed) ...[
          Text('WHICH TRIP DOES IT OPEN?', style: Hue.label()),
          const SizedBox(height: 8),
          if (trips.isLoading)
            const HueLoading(height: 44)
          else if (trips.hasError)
            HueError(
              error: trips.error!,
              onRetry: () => ref.invalidate(studioTripsProvider),
            )
          else if (list.isEmpty)
            Text(
              'Build a trip first. The video needs one to open.',
              style: Hue.body(13, color: Hue.muted),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in list)
                  HueChip(
                    t.s('title'),
                    selected: t.s('id') == _trip,
                    onTap: () => setState(() => _trip = t.s('id')),
                  ),
              ],
            ),
          ],
          if (chosen != null && chosen.s('status') != 'live') ...[
            const SizedBox(height: 8),
            Text(
              'This trip is a draft. The video shows once you publish it.',
              style: Hue.body(13, color: Hue.rust),
            ),
          ],
          const SizedBox(height: 18),
          TextField(
            key: const ValueKey('video-caption'),
            controller: _caption,
            maxLength: 100,
            textCapitalization: TextCapitalization.sentences,
            style: Hue.body(14),
            decoration: hueInput(
              'Low tide at Railay, no crowds',
              label: 'Caption (optional)',
            ),
          ),
          if (adding)
            Text(
              'Only add videos you made, with music you may use.',
              style: Hue.body(12, color: Hue.muted),
            ),
          const SizedBox(height: 14),
          if (_busy) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                _done == null
                    ? '$_step…'
                    : '$_step, ${(_done! * 100).round()}%',
                style: Hue.body(13, weight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: _done,
              color: Hue.brand,
              backgroundColor: Hue.hair,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 14),
          ],
          HueButton(
            adding ? 'Add video' : 'Save',
            busy: _busy,
            onPressed: ready && !_busy ? _save : null,
          ),
        ],
      ),
    );
  }
}

class _TooBig implements Exception {
  const _TooBig();
}
