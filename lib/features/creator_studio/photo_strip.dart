import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/hue/hue_kit.dart';
import '../planner/trip_photos.dart' show photoDataUrl;
import 'promo_group_screen.dart' show maxPromoPhotos, promoPhotoPickerProvider;
import 'studio_api.dart';

/// The creator's pictures of a place or in a note. Each is sent as soon as it
/// is picked; [onChanged] gets the list as it should be saved.
class PhotoStrip extends ConsumerStatefulWidget {
  const PhotoStrip({super.key, required this.photos, required this.onChanged});
  final List<String> photos;
  final Future<void> Function(List<String> photos) onChanged;

  @override
  ConsumerState<PhotoStrip> createState() => _PhotoStripState();
}

class _PhotoStripState extends ConsumerState<PhotoStrip> {
  String _busy = '';

  Future<void> _change(
    String busy,
    Future<List<String>?> Function() next,
  ) async {
    if (_busy.isNotEmpty) return;
    setState(() => _busy = busy);
    try {
      final photos = await next();
      if (photos != null && mounted) await widget.onChanged(photos);
    } catch (e) {
      if (mounted) hueToast(context, hueError(e));
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _add() => _change('Sending', () async {
    final api = ref.read(studioApiProvider);
    final left = maxPromoPhotos - widget.photos.length;
    final files = await ref.read(promoPhotoPickerProvider)(left);
    final read = [for (final f in files.take(left)) await f.readAsBytes()];
    final good = [for (final b in read) ?photoDataUrl(b)];
    if (!mounted || read.isEmpty) return null;
    if (good.length < read.length) {
      hueToast(context, 'Only JPEG and PNG photos can be added');
    }
    final sent = <String>[];
    for (final (i, data) in good.indexed) {
      if (mounted) setState(() => _busy = '${i + 1} of ${good.length}');
      sent.add(await api.sendPhoto(data));
    }
    return sent.isEmpty ? null : [...widget.photos, ...sent];
  });

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 92,
    child: ListView(
      scrollDirection: Axis.horizontal,
      children: [
        for (final (i, url) in widget.photos.indexed)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox.square(dimension: 92, child: StockArt(url)),
                ),
                Positioned(
                  right: 0,
                  top: 0,
                  child: IconButton(
                    tooltip: 'Remove photo ${i + 1}',
                    visualDensity: VisualDensity.compact,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black54,
                      minimumSize: const Size(28, 28),
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: _busy.isNotEmpty
                        ? null
                        : () => _change(
                            'Saving',
                            () async => [
                              for (final p in widget.photos)
                                if (p != url) p,
                            ],
                          ),
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_busy.isNotEmpty || widget.photos.length < maxPromoPhotos)
          Semantics(
            button: true,
            label: 'Add photos',
            child: Material(
              color: Hue.hair,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                onTap: _busy.isEmpty ? _add : null,
                borderRadius: BorderRadius.circular(16),
                child: SizedBox.square(
                  dimension: 92,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_busy.isNotEmpty)
                        SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Hue.link,
                          ),
                        )
                      else
                        Icon(Icons.add_a_photo_outlined, color: Hue.link),
                      const SizedBox(height: 6),
                      Text(
                        _busy.isNotEmpty
                            ? _busy
                            : widget.photos.isEmpty
                            ? 'Add photos'
                            : '${widget.photos.length} of $maxPromoPhotos',
                        style: Hue.body(12, color: Hue.muted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
