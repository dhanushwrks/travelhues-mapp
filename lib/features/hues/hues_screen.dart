import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../core/api_client.dart';
import '../../core/session_controller.dart';
import '../../core/theme.dart';
import '../../shared/content_repository.dart';
import '../../shared/models/glimpse.dart';
import '../../shared/models/short_ad.dart';
import '../../shared/widgets/motion.dart';

const guestShortsLimit = 3;

final huesProvider = FutureProvider<List<Glimpse>>((ref) {
  return ref.watch(contentRepositoryProvider).loadGlimpses(limit: 40);
});

/// Never throws: falls back to the built-in ads if the API has none.
final huesAdsProvider = FutureProvider<List<ShortAd>>((ref) {
  return ref.watch(contentRepositoryProvider).loadHuesAds();
});

/// Marks the end of the guest preview.
class _LoginGateItem {
  const _LoginGateItem();
}

/// Glimpses with one ad inserted after every [huesAdInterval] videos.
List<Object> buildHuesFeed(List<Glimpse> glimpses, List<ShortAd> ads) {
  if (ads.isEmpty) return List<Object>.of(glimpses);
  final feed = <Object>[];
  var adCursor = 0;
  for (var i = 0; i < glimpses.length; i++) {
    feed.add(glimpses[i]);
    if ((i + 1) % huesAdInterval == 0) {
      feed.add(ads[adCursor % ads.length]);
      adCursor++;
    }
  }
  return feed;
}

class HuesScreen extends ConsumerWidget {
  const HuesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final guest = session == null;
    final async = ref.watch(huesProvider);
    final ads = ref.watch(huesAdsProvider);

    return Scaffold(
      backgroundColor: Colors.black,
      body: async.when(
        loading: () => const ThLoading(),
        error: (e, _) => Center(
          child: Text(apiErrorMessage(e), style: const TextStyle(color: Colors.white)),
        ),
        data: (all) {
          if (ads.isLoading) return const ThLoading();
          final glimpses = guest ? all.take(guestShortsLimit).toList() : all;
          if (glimpses.isEmpty) {
            return const Center(
              child: Text('No hues yet', style: TextStyle(color: Colors.white70)),
            );
          }
          final feed = buildHuesFeed(glimpses, ads.value ?? const []);
          if (guest && all.length > guestShortsLimit) {
            feed.add(const _LoginGateItem());
          }
          return PageView.builder(
            scrollDirection: Axis.vertical,
            itemCount: feed.length,
            itemBuilder: (context, index) {
              final item = feed[index];
              return switch (item) {
                Glimpse g => _HuePage(key: ValueKey('hue-${g.id}'), glimpse: g),
                ShortAd ad => _AdPage(key: ValueKey('ad-${ad.id}-$index'), ad: ad),
                _ => _LoginGate(onLogin: () => context.push('/login')),
              };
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

/// Full-bleed looping video with the poster shown until it is ready.
class _FeedVideo extends StatefulWidget {
  const _FeedVideo({required this.videoUrl, required this.posterUrl});

  final String videoUrl;
  final String posterUrl;

  @override
  State<_FeedVideo> createState() => _FeedVideoState();
}

class _FeedVideoState extends State<_FeedVideo> {
  VideoPlayerController? _controller;
  var _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final url = mediaUrl(widget.videoUrl);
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
    final controller = _controller;
    if (controller != null && controller.value.isInitialized) {
      return FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: controller.value.size.width,
          height: controller.value.size.height,
          child: VideoPlayer(controller),
        ),
      );
    }
    return _Poster(url: widget.posterUrl, showErrorIcon: _failed);
  }
}

class _Poster extends StatelessWidget {
  const _Poster({required this.url, this.showErrorIcon = false});

  final String url;
  final bool showErrorIcon;

  @override
  Widget build(BuildContext context) {
    return CachedNetworkImage(
      imageUrl: mediaUrl(url),
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorWidget: (_, _, _) => Container(
        color: Colors.black,
        alignment: Alignment.center,
        child: showErrorIcon
            ? const Icon(Icons.videocam_off, color: Colors.white54, size: 48)
            : null,
      ),
    );
  }
}

class _HuePage extends StatelessWidget {
  const _HuePage({super.key, required this.glimpse});

  final Glimpse glimpse;

  @override
  Widget build(BuildContext context) {
    final g = glimpse;

    return Stack(
      fit: StackFit.expand,
      children: [
        _FeedVideo(videoUrl: g.playUrl, posterUrl: g.posterUrl),
        const _BottomScrim(),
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

class _BottomScrim extends StatelessWidget {
  const _BottomScrim();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black87],
        ),
      ),
    );
  }
}

/// Sponsored hue-style slide: partner info, creative, and a CTA.
class _AdPage extends StatelessWidget {
  const _AdPage({super.key, required this.ad});

  final ShortAd ad;

  Future<void> _open(BuildContext context) async {
    if (ad.isInternal) {
      // Web ads link to `/login/...`; the app has a single `/login` route.
      context.push(ad.ctaUrl.startsWith('/login') ? '/login' : ad.ctaUrl);
      return;
    }
    final uri = Uri.tryParse(ad.ctaUrl);
    if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (ad.videoUrl.isNotEmpty)
          _FeedVideo(videoUrl: ad.videoUrl, posterUrl: ad.imageUrl)
        else if (ad.imageUrl.isNotEmpty)
          _Poster(url: ad.imageUrl)
        else
          const ColoredBox(color: Colors.black),
        const _BottomScrim(),
        Positioned(
          left: 16,
          right: 16,
          bottom: 32,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: Colors.white24,
                backgroundImage: ad.partnerAvatarUrl.isEmpty
                    ? null
                    : CachedNetworkImageProvider(mediaUrl(ad.partnerAvatarUrl)),
                child: ad.partnerAvatarUrl.isEmpty
                    ? Text(
                        ad.partnerName.substring(0, 1),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      ad.partnerName,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${ad.category} · Sponsored',
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    const SizedBox(height: 8),
                    Text(ad.headline, style: const TextStyle(color: Colors.white)),
                    if (ad.body.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        ad.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => _open(context),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(child: Text(ad.ctaLabel, overflow: TextOverflow.ellipsis)),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right, size: 18),
                        ],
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
}
