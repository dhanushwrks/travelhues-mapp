import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../shared/models/glimpse.dart';
import '../hues/hues_screen.dart' show huesProvider;
import 'studio_kit.dart';
import 'studio_providers.dart';
import 'studio_repository.dart';

/// The story's highlight video on the creator desk.
///
/// A story has no video field of its own: travelhues-api shows the newest
/// hue linked to the story as its highlight. Adding or replacing one posts
/// a short tied to this story.
class StoryHighlightCard extends ConsumerWidget {
  const StoryHighlightCard({super.key, required this.storySlug});

  final String storySlug;

  void _add(BuildContext context) =>
      context.push('/studio/short?story=${Uri.encodeComponent(storySlug)}');

  Future<void> _remove(BuildContext context, WidgetRef ref, Glimpse hue) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this highlight?'),
        content: const Text(
          'The short is removed from Hues too. If the story has an older short, that one becomes the highlight.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(110, 44)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(studioRepositoryProvider).deleteGlimpse(hue.id);
      ref.invalidate(storyHighlightProvider(storySlug));
      ref.invalidate(huesProvider);
      if (context.mounted) showNote(context, 'Highlight removed');
    } catch (e) {
      if (context.mounted) {
        showNote(context, apiErrorMessage(e, 'Could not remove the short'));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(storyHighlightProvider(storySlug));
    final hue = async.value;
    final poster = hue == null ? '' : mediaUrl(hue.posterUrl);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ThColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ThColors.border),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: hue == null
                ? () => _add(context)
                : () => showVideoPreview(context, hue.playUrl),
            child: Container(
              width: 56,
              height: 72,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: hue == null ? ThColors.background : Colors.black,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (poster.isNotEmpty)
                    CachedNetworkImage(imageUrl: poster, fit: BoxFit.cover),
                  Icon(
                    hue == null
                        ? Icons.video_call_outlined
                        : Icons.play_arrow_rounded,
                    color: hue == null ? ThColors.muted : Colors.white,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Highlight video',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  async.isLoading
                      ? 'Checking…'
                      : hue == null
                      ? 'Plays at the top of your story. Post a short to add one.'
                      : (hue.caption.isEmpty
                            ? 'Your newest short for this story'
                            : hue.caption),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: ThColors.muted,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          if (!async.isLoading)
            hue == null
                ? TextButton(
                    onPressed: () => _add(context),
                    child: const Text('Add'),
                  )
                : PopupMenuButton<String>(
                    tooltip: 'Highlight options',
                    onSelected: (v) => switch (v) {
                      'watch' => showVideoPreview(context, hue.playUrl),
                      'replace' => _add(context),
                      _ => _remove(context, ref, hue),
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'watch', child: Text('Watch')),
                      PopupMenuItem(
                        value: 'replace',
                        child: Text('Replace with a new short'),
                      ),
                      PopupMenuItem(value: 'remove', child: Text('Remove')),
                    ],
                  ),
        ],
      ),
    );
  }
}

/// Plays a video in a dialog (mp4, webm or HLS).
Future<void> showVideoPreview(BuildContext context, String url) {
  return showDialog<void>(
    context: context,
    builder: (_) => _VideoDialog(url: mediaUrl(url)),
  );
}

class _VideoDialog extends StatefulWidget {
  const _VideoDialog({required this.url});

  final String url;

  @override
  State<_VideoDialog> createState() => _VideoDialogState();
}

class _VideoDialogState extends State<_VideoDialog> {
  VideoPlayerController? _controller;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final uri = Uri.tryParse(widget.url);
    if (uri == null || widget.url.isEmpty) {
      setState(() => _failed = true);
      return;
    }
    final controller = VideoPlayerController.networkUrl(uri);
    try {
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      controller
        ..setLooping(true)
        ..play();
      setState(() => _controller = controller);
    } catch (_) {
      await controller.dispose();
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Dialog(
      backgroundColor: Colors.black,
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Stack(
        children: [
          AspectRatio(
            aspectRatio: controller?.value.aspectRatio ?? 9 / 16,
            child: _failed
                ? const Center(
                    child: Text(
                      'Could not play this video',
                      style: TextStyle(color: Colors.white),
                    ),
                  )
                : controller == null
                ? const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  )
                : GestureDetector(
                    onTap: () => setState(() {
                      controller.value.isPlaying
                          ? controller.pause()
                          : controller.play();
                    }),
                    child: VideoPlayer(controller),
                  ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}
