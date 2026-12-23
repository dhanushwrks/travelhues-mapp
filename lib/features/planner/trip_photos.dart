import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/api_client.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/hue/hue_pickers.dart';
import 'planner_models.dart';
import 'planner_repository.dart';
import 'travel_booking.dart' show planDayOptions;
import 'trip_mode.dart';

/// Photos of a trip, by day: adding them, looking at them, keeping some out of
/// what is shared. The journal and the recap are made of these.

class TripPhoto {
  const TripPhoto({
    required this.id,
    required this.day,
    required this.url,
    this.caption = '',
    this.shared = true,
    this.mine = true,
    this.by = '',
    this.canRemove = true,
  });
  final String id;
  final int day;
  final String url;
  final String caption;

  /// Whether the shared page and the recap may show it.
  final bool shared;
  final bool mine;
  final String by;
  final bool canRemove;

  factory TripPhoto.fromJson(Map<String, dynamic> m) => TripPhoto(
    id: '${m['id']}',
    day: (m['day'] as num?)?.toInt() ?? 1,
    url: '${m['url'] ?? ''}',
    caption: '${m['caption'] ?? ''}',
    shared: m['shared'] != false,
    mine: m['mine'] == true,
    by: '${m['by'] ?? ''}',
    canRemove: m['canRemove'] == true,
  );
}

class Journal {
  const Journal({
    this.photos = const [],
    this.canShare = false,
    this.shared = false,
    this.code = '',
    this.withLines = true,
  });
  final List<TripPhoto> photos;
  final bool canShare;
  final bool shared;
  final String code;
  final bool withLines;

  List<TripPhoto> on(int day) => [
    for (final p in photos)
      if (p.day == day) p,
  ];

  factory Journal.fromJson(Map<String, dynamic> m) => Journal(
    photos: [
      for (final p in (m['photos'] as List? ?? const []))
        TripPhoto.fromJson(Map<String, dynamic>.from(p as Map)),
    ],
    canShare: m['canShare'] == true,
    shared: m['shared'] == true,
    code: '${m['code'] ?? ''}',
    withLines: m['withLines'] != false,
  );
}

final journalProvider = AsyncNotifierProvider.autoDispose
    .family<JournalController, Journal, String>(JournalController.new);

class JournalController extends AsyncNotifier<Journal> {
  JournalController(this.id);
  final String id;

  PlannerRepository get _repo => ref.read(plannerRepositoryProvider);

  @override
  Future<Journal> build() => _repo.journal(id);

  void show(Journal journal) => state = AsyncData(journal);

  Future<void> _apply(Future<Journal> Function() call) async {
    final next = await call();
    if (ref.mounted) state = AsyncData(next);
  }

  /// New links to the pictures, and what others added.
  Future<void> refreshQuietly() async {
    try {
      await _apply(() => _repo.journal(id));
    } catch (_) {
      // The next one tries again.
    }
  }

  Future<void> change(String photoId, Map<String, dynamic> body) =>
      _apply(() => _repo.patchPhoto(id, photoId, body));
  Future<void> remove(String photoId) =>
      _apply(() => _repo.removePhoto(id, photoId));
  Future<void> share({bool on = true, bool? withLines, bool fresh = false}) =>
      _apply(
        () => _repo.shareJournal(id, {
          'on': on,
          'withLines': ?withLines,
          if (fresh) 'fresh': true,
        }),
      );
}

/// The picture, kept on the phone under the photo's id: its link changes.
/// Tests put their own here.
final photoImageProvider = Provider<ImageProvider Function(TripPhoto)>(
  (_) =>
      (p) => CachedNetworkImageProvider(
        mediaUrl(p.url),
        cacheKey: 'trip-photo-${p.id}',
      ),
);

/// Small enough for memory, large enough for [side] points on this screen.
ImageProvider _sized(BuildContext context, ImageProvider image, double side) {
  final px = (side * MediaQuery.devicePixelRatioOf(context)).round();
  // Twice, for a wide picture cut to a square.
  return ResizeImage(
    image,
    width: px * 2,
    height: px * 2,
    policy: ResizeImagePolicy.fit,
  );
}

class PhotoTile extends ConsumerWidget {
  const PhotoTile({
    super.key,
    required this.photo,
    required this.size,
    this.radius = 16,
    this.onTap,
  });
  final TripPhoto photo;

  /// About how large it is drawn; the parent decides exactly.
  final double size;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Semantics(
    button: onTap != null,
    image: true,
    label: photo.caption.isEmpty
        ? 'Photo from day ${photo.day}'
        : photo.caption,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Material(
        color: Hue.sand,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image(
              image: _sized(
                context,
                ref.watch(photoImageProvider)(photo),
                size,
              ),
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const Icon(
                Icons.image_not_supported_outlined,
                color: Hue.muted,
              ),
            ),
            if (!photo.shared)
              const Positioned(
                right: 6,
                bottom: 6,
                child: CircleAvatar(
                  radius: 12,
                  backgroundColor: Hue.ink,
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: 14,
                    color: Colors.white,
                    semanticLabel: 'Only for your trip',
                  ),
                ),
              ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(onTap: onTap),
            ),
          ],
        ),
      ),
    ),
  );
}

// ───────────────────────────── adding ─────────────────────────────

/// Up to this many at a time.
const maxPick = 30;

/// A picture as a `data:` URL, or null when it is not a JPEG or PNG.
String? photoDataUrl(Uint8List bytes) {
  final type = bytes.length > 3 && bytes[0] == 0xff && bytes[1] == 0xd8
      ? 'image/jpeg'
      : bytes.length > 3 && bytes[1] == 0x50 && bytes[2] == 0x4e
      ? 'image/png'
      : null;
  return type == null ? null : 'data:$type;base64,${base64Encode(bytes)}';
}

/// Opens the phone's own picker. Large enough to print, small enough to send.
/// Tests put their own here.
final photoPickerProvider =
    Provider<Future<List<XFile>> Function({bool camera})>(
      (_) => ({camera = false}) async {
        const side = 2400.0;
        if (camera) {
          final one = await ImagePicker().pickImage(
            source: ImageSource.camera,
            maxWidth: side,
            maxHeight: side,
            imageQuality: 85,
          );
          return [?one];
        }
        return ImagePicker().pickMultiImage(
          maxWidth: side,
          maxHeight: side,
          imageQuality: 85,
          limit: maxPick,
        );
      },
    );

typedef PhotoToAdd = ({String planId, int day, XFile file});

class PhotoQueue {
  const PhotoQueue({
    this.waiting = const [],
    this.failed = const [],
    this.done = 0,
    this.error = '',
  });
  final List<PhotoToAdd> waiting;
  final List<PhotoToAdd> failed;

  /// Of the ones being added now.
  final int done;
  final String error;

  bool busy(String planId, int day) =>
      waiting.any((p) => p.planId == planId && p.day == day);
  List<PhotoToAdd> failedOn(String planId, int day) => [
    for (final p in failed)
      if (p.planId == planId && p.day == day) p,
  ];
}

/// Photos on their way up, one by one. Goes on while people look at other
/// pages, and keeps what did not get through so it can be tried again.
final photoQueueProvider = NotifierProvider<PhotoQueueController, PhotoQueue>(
  PhotoQueueController.new,
);

class PhotoQueueController extends Notifier<PhotoQueue> {
  bool _running = false;

  @override
  PhotoQueue build() => const PhotoQueue();

  void add(List<PhotoToAdd> photos) {
    if (photos.isEmpty) return;
    state = PhotoQueue(
      waiting: [...state.waiting, ...photos],
      failed: state.failed,
      done: state.done,
    );
    if (!_running) unawaited(_run());
  }

  void retry(String planId, int day) {
    final again = state.failedOn(planId, day);
    forget(planId, day);
    add(again);
  }

  void forget(String planId, int day) {
    final gone = state.failedOn(planId, day).toSet();
    state = PhotoQueue(
      waiting: state.waiting,
      failed: [
        for (final p in state.failed)
          if (!gone.contains(p)) p,
      ],
      done: state.done,
    );
  }

  Future<void> _run() async {
    _running = true;
    try {
      while (ref.mounted && state.waiting.isNotEmpty) {
        final next = state.waiting.first;
        String? error;
        try {
          final url = photoDataUrl(await next.file.readAsBytes());
          if (url == null) throw const FormatException();
          final journal = await ref
              .read(plannerRepositoryProvider)
              .addPhoto(next.planId, next.day, url);
          if (!ref.mounted) return;
          if (ref.exists(journalProvider(next.planId))) {
            ref.read(journalProvider(next.planId).notifier).show(journal);
          }
        } on FormatException {
          error = 'That kind of picture does not work here';
        } catch (e) {
          error = hueError(e);
        }
        if (!ref.mounted) return;
        state = PhotoQueue(
          waiting: state.waiting.sublist(1),
          failed: [...state.failed, if (error != null) next],
          done: state.done + 1,
          error: error ?? state.error,
        );
      }
    } finally {
      _running = false;
      if (ref.mounted) {
        state = PhotoQueue(failed: state.failed, error: state.error);
      }
    }
  }
}

/// The photos of one day in a row, with adding first.
class DayPhotos extends ConsumerWidget {
  const DayPhotos({
    super.key,
    required this.planId,
    required this.day,
    this.title = 'Photos',
    this.action,
    this.onAction,
    this.wall = false,
    this.cover,
  });

  /// To look back at: the photos large, and adding small under them.
  final bool wall;

  /// Already shown on top of the page: it comes last on the wall.
  final String? cover;
  final String planId;
  final int day;
  final String title;
  final String? action;
  final VoidCallback? onAction;

  Future<void> _add(BuildContext context, WidgetRef ref, bool camera) async {
    final queue = ref.read(photoQueueProvider.notifier);
    try {
      final files = await ref.read(photoPickerProvider)(camera: camera);
      queue.add([
        // Some phones let people choose more than they were asked for.
        for (final f in files.take(maxPick))
          (planId: planId, day: day, file: f),
      ]);
      if (files.length > maxPick && context.mounted) {
        hueToast(context, 'Adding the first $maxPick');
      }
    } catch (_) {
      if (context.mounted) {
        hueToast(
          context,
          camera
              ? 'The camera could not be opened'
              : 'Your photos could not be opened',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(journalProvider(planId));
    final all = async.asData?.value ?? const Journal();
    final photos = all.on(day);
    final queue = ref.watch(photoQueueProvider);
    final busy = queue.busy(planId, day);
    final failed = queue.failedOn(planId, day);
    const size = 104.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (wall) ...[
          if (photos.isNotEmpty) ...[
            _Wall(
              planId: planId,
              photos: [
                for (final p in photos)
                  if (p.id != cover) p,
                for (final p in photos)
                  if (p.id == cover) p,
              ],
            ),
            const SizedBox(height: 10),
          ],
          HueButton(
            busy
                ? 'Adding ${queue.done + 1} of ${queue.done + queue.waiting.length}'
                : 'Add photos',
            icon: Icons.add_photo_alternate_outlined,
            secondary: true,
            onPressed: busy ? null : () => _add(context, ref, false),
          ),
        ] else ...[
          HueSectionHeader(title, action: action, onAction: onAction),
          const SizedBox(height: 8),
          SizedBox(
            height: size,
            child: ListView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              children: [
                SizedBox(
                  width: size,
                  child: _AddTile(
                    icon: Icons.add_photo_alternate_outlined,
                    label: busy
                        ? '${queue.done + 1} of ${queue.done + queue.waiting.length}'
                        : 'Add',
                    semantics: busy ? 'Adding photos' : 'Add photos',
                    busy: busy,
                    onTap: busy ? null : () => _add(context, ref, false),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: size,
                  child: _AddTile(
                    icon: Icons.photo_camera_outlined,
                    label: 'Camera',
                    semantics: 'Take a photo',
                    onTap: () => _add(context, ref, true),
                  ),
                ),
                // The newest first: it is the one they look for.
                for (final p in photos.reversed) ...[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: size,
                    child: PhotoTile(
                      key: ValueKey(p.id),
                      photo: p,
                      size: size,
                      onTap: () => openPhoto(context, planId, p),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (failed.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${failed.length} not added. ${queue.error}',
                  style: Hue.body(13, color: Hue.warn, height: 1.4),
                ),
                _small(
                  'Try again',
                  () =>
                      ref.read(photoQueueProvider.notifier).retry(planId, day),
                ),
                _small(
                  'Leave out',
                  () =>
                      ref.read(photoQueueProvider.notifier).forget(planId, day),
                ),
              ],
            ),
          )
        else if (async.hasError)
          Align(
            alignment: Alignment.centerLeft,
            child: _small(
              'Photos could not load. Try again',
              () => ref.invalidate(journalProvider(planId)),
            ),
          ),
      ],
    );
  }

  Widget _small(String text, VoidCallback onTap) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      minimumSize: const Size(44, 44),
      foregroundColor: Hue.link,
    ),
    child: Text(
      text,
      style: Hue.body(13, weight: FontWeight.w700, color: Hue.link),
    ),
  );
}

/// One large photo and the next ones under it. All of them open from here.
class _Wall extends StatelessWidget {
  const _Wall({required this.planId, required this.photos});
  final String planId;
  final List<TripPhoto> photos;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final small = photos.skip(1).take(3).toList();
    final more = photos.length - 1 - small.length;
    Widget tile(TripPhoto p, double size) => PhotoTile(
      key: ValueKey(p.id),
      photo: p,
      size: size,
      onTap: () => openPhoto(context, planId, p),
    );
    return Column(
      children: [
        AspectRatio(aspectRatio: 4 / 3, child: tile(photos.first, width / 1.6)),
        if (small.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                for (final (i, p) in small.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: AspectRatio(
                      // Two share the row as wide pictures, three as squares.
                      aspectRatio: small.length == 3 ? 1 : 4 / 3,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          tile(p, width / small.length),
                          if (more > 0 && i == 2)
                            IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Hue.ink.withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Center(
                                  child: Text(
                                    '+$more',
                                    style: Hue.display(24, color: Colors.white),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({
    required this.icon,
    required this.label,
    required this.semantics,
    required this.onTap,
    this.busy = false,
  });
  final IconData icon;
  final String label;
  final String semantics;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: semantics,
    excludeSemantics: true,
    child: Material(
      color: Hue.sand,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (busy)
              const SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Hue.link,
                ),
              )
            else
              Icon(icon, size: 26, color: Hue.ink),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: Hue.body(13, weight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// ───────────────────────────── looking ─────────────────────────────

/// One photo on the whole screen; swiping goes through all of the trip.
Future<void> openPhoto(BuildContext context, String planId, TripPhoto photo) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => PhotoViewer(planId: planId, first: photo.id),
      ),
    );

class PhotoViewer extends ConsumerStatefulWidget {
  const PhotoViewer({super.key, required this.planId, required this.first});
  final String planId;
  final String first;

  @override
  ConsumerState<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends ConsumerState<PhotoViewer> {
  PageController? _pages;
  int _at = 0;

  JournalController get _journal =>
      ref.read(journalProvider(widget.planId).notifier);

  @override
  void dispose() {
    _pages?.dispose();
    super.dispose();
  }

  Future<void> _try(Future<void> Function() call, [String done = '']) async {
    try {
      await call();
      if (mounted && done.isNotEmpty) hueToast(context, done);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    }
  }

  Future<void> _caption(TripPhoto photo) async {
    final text = await showHueSheet<String>(
      context,
      title: 'Caption',
      builder: (_, _) => _CaptionForm(photo.caption),
    );
    if (text == null || text == photo.caption) return;
    await _try(() => _journal.change(photo.id, {'caption': text}));
  }

  Future<void> _move(TripPhoto photo) async {
    final plan = ref.read(planProvider(widget.planId)).asData?.value;
    if (plan == null) return;
    final today = ymd(ref.read(clockProvider)());
    final to = await showHueSheet<int>(
      context,
      title: 'Which day is it from?',
      builder: (c, _) => HueDayPicker(
        days: planDayOptions([
          for (final d in plan.days)
            if (d.date.compareTo(today) <= 0) d,
        ]),
        value: photo.day,
        onChanged: (n) => Navigator.of(c).pop(n),
      ),
    );
    if (to == null || to == photo.day) return;
    await _try(
      () => _journal.change(photo.id, {'day': to}),
      'Moved to day $to',
    );
  }

  Future<void> _remove(TripPhoto photo) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this photo?'),
        content: const Text(
          'It is deleted from the trip for everyone. The one on your phone stays.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _try(() => _journal.remove(photo.id));
  }

  @override
  Widget build(BuildContext context) {
    // The day it is on can be changed here, so the plan stays loaded.
    ref.watch(planProvider(widget.planId));
    final async = ref.watch(journalProvider(widget.planId));
    final photos = async.asData?.value.photos ?? const <TripPhoto>[];
    if (photos.isEmpty) {
      // The last one was deleted.
      if (async.hasValue) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.of(context).maybePop();
        });
      }
      return const Scaffold(backgroundColor: Colors.black);
    }
    if (_pages == null) {
      final i = photos.indexWhere((p) => p.id == widget.first);
      _at = i < 0 ? 0 : i;
      _pages = PageController(initialPage: _at);
    }
    final photo = photos[_at.clamp(0, photos.length - 1)];
    final image = ref.watch(photoImageProvider);
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
                Expanded(
                  child: Text(
                    'Day ${photo.day}',
                    textAlign: TextAlign.center,
                    style: Hue.body(
                      15,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                if (photo.canRemove)
                  PopupMenuButton<String>(
                    tooltip: 'Photo options',
                    icon: const Icon(
                      Icons.more_horiz_rounded,
                      color: Colors.white,
                    ),
                    onSelected: (v) => switch (v) {
                      'caption' => _caption(photo),
                      'day' => _move(photo),
                      'share' => _try(
                        () => _journal.change(photo.id, {
                          'shared': !photo.shared,
                        }),
                        photo.shared
                            ? 'Only people on the trip see it now'
                            : 'It can be shared again',
                      ),
                      _ => _remove(photo),
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'caption',
                        child: Text(
                          photo.caption.isEmpty
                              ? 'Add a caption'
                              : 'Change the caption',
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'day',
                        child: Text('Move to another day'),
                      ),
                      if (photo.shared || photo.mine)
                        PopupMenuItem(
                          value: 'share',
                          child: Text(
                            photo.shared
                                ? 'Keep it out of sharing'
                                : 'Let it be shared',
                          ),
                        ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete'),
                      ),
                    ],
                  )
                else
                  const SizedBox(width: 48),
              ],
            ),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: photos.length,
                onPageChanged: (i) => setState(() => _at = i),
                itemBuilder: (_, i) => InteractiveViewer(
                  maxScale: 4,
                  child: Center(
                    child: Image(
                      image: image(photos[i]),
                      fit: BoxFit.contain,
                      semanticLabel: photos[i].caption.isEmpty
                          ? 'Photo from day ${photos[i].day}'
                          : photos[i].caption,
                      errorBuilder: (_, _, _) => Text(
                        'This photo could not load',
                        style: Hue.body(14, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
              child: Column(
                children: [
                  if (photo.caption.isNotEmpty)
                    Text(
                      photo.caption,
                      textAlign: TextAlign.center,
                      style: Hue.body(15, color: Colors.white, height: 1.45),
                    )
                  else if (photo.canRemove)
                    TextButton(
                      onPressed: () => _caption(photo),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                      child: Text(
                        'Add a caption',
                        style: Hue.body(
                          15,
                          weight: FontWeight.w700,
                          color: Hue.peach,
                        ),
                      ),
                    ),
                  if (!photo.mine && photo.by.isNotEmpty || !photo.shared)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        [
                          if (!photo.mine && photo.by.isNotEmpty)
                            'By ${photo.by}',
                          if (!photo.shared) 'Only for your trip',
                        ].join(', '),
                        style: Hue.body(13, color: Hue.line),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CaptionForm extends StatefulWidget {
  const _CaptionForm(this.text);
  final String text;

  @override
  State<_CaptionForm> createState() => _CaptionFormState();
}

class _CaptionFormState extends State<_CaptionForm> {
  late final _text = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _text,
        autofocus: true,
        maxLength: 200,
        minLines: 1,
        maxLines: 3,
        textCapitalization: TextCapitalization.sentences,
        style: Hue.body(15),
        decoration: const InputDecoration(hintText: 'What is this?'),
      ),
      const SizedBox(height: 10),
      HueButton(
        'Save',
        onPressed: () => Navigator.of(context).pop(_text.text.trim()),
      ),
    ],
  );
}
