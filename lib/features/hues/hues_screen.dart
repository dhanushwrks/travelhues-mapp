import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../core/api_client.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/content_repository.dart';
import '../../shared/models/glimpse.dart';
import '../../shared/widgets/motion.dart';

const guestShortsLimit = 3;

final huesProvider = FutureProvider<List<Glimpse>>((ref) {
  return ref.watch(contentRepositoryProvider).loadGlimpses(limit: 40);
});

class HuesScreen extends ConsumerWidget {
  const HuesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final guest = session == null;
    final async = ref.watch(huesProvider);

    return Scaffold(
      backgroundColor: Colors.black,
      body: async.when(
        loading: () => const ThLoading(),
        error: (e, _) => Center(
          child: Text(apiErrorMessage(e), style: const TextStyle(color: Colors.white)),
        ),
        data: (all) {
          final items = guest ? all.take(guestShortsLimit).toList() : all;
          if (items.isEmpty) {
            return const Center(
              child: Text('No hues yet', style: TextStyle(color: Colors.white70)),
            );
          }
          return PageView.builder(
            scrollDirection: Axis.vertical,
            itemCount: items.length + (guest && all.length > guestShortsLimit ? 1 : 0),
            itemBuilder: (context, index) {
              if (guest && index >= items.length) {
                return _LoginGate(onLogin: () => context.push('/login'));
              }
              return _HuePage(glimpse: items[index]);
            },
          );
        },
      ),
    );
  }
}

class _LoginGate extends StatelessWidget {
  const _LoginGate({required this.onLogin});

  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Sign in to keep watching Hues',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onLogin, child: const Text('Sign in')),
          ],
        ),
      ),
    );
  }
}

class _HuePage extends StatefulWidget {
  const _HuePage({required this.glimpse});

  final Glimpse glimpse;

  @override
  State<_HuePage> createState() => _HuePageState();
}

class _HuePageState extends State<_HuePage> {
  VideoPlayerController? _controller;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final url = mediaUrl(widget.glimpse.playUrl);
    if (url.isEmpty) {
      setState(() => _failed = true);
      return;
    }
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    try {
      await controller.initialize();
      controller
        ..setLooping(true)
        ..play();
      if (!mounted) {
        await controller.dispose();
        return;
      }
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
    final g = widget.glimpse;
    final controller = _controller;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (controller != null && controller.value.isInitialized)
          FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: controller.value.size.width,
              height: controller.value.size.height,
              child: VideoPlayer(controller),
            ),
          )
        else if (!_failed)
          CachedNetworkImage(
            imageUrl: mediaUrl(g.posterUrl),
            fit: BoxFit.cover,
            errorWidget: (_, _, _) => Container(color: Colors.black),
          )
        else
          Container(
            color: Colors.black,
            alignment: Alignment.center,
            child: CachedNetworkImage(
              imageUrl: mediaUrl(g.posterUrl),
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              errorWidget: (_, _, _) => const Icon(Icons.videocam_off, color: Colors.white54, size: 48),
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Colors.black54],
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 32,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '@${g.username}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                g.caption,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white),
              ),
              if (g.link != null) ...[
                const SizedBox(height: 8),
                Text(
                  g.link!.label,
                  style: const TextStyle(color: ThColors.primary, fontWeight: FontWeight.w600),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
