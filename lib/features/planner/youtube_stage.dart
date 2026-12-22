import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../../core/env.dart';

/// YouTube's own player. Their terms: play only in it, lay nothing over it,
/// and keep it at least 200 points wide and high.
class YoutubeStage extends StatefulWidget {
  const YoutubeStage({
    super.key,
    required this.videoId,
    required this.live,
    required this.play,
    required this.sound,
    required this.onPlayed,
    required this.onDone,
    required this.onBroken,
  });
  final String videoId;

  /// Whether the player is in sight at all.
  final ValueListenable<bool> live;
  final bool play;
  final bool sound;
  final VoidCallback onPlayed;
  final VoidCallback onDone;
  final VoidCallback onBroken;

  @override
  State<YoutubeStage> createState() => _YoutubeStageState();
}

class _YoutubeStageState extends State<YoutubeStage> {
  late final WebViewController _web;
  late final AppLifecycleListener _app;
  bool _ready = false;
  bool _front = true;

  @override
  void initState() {
    super.initState();
    _web =
        WebViewController.fromPlatformCreationParams(
            WebViewPlatform.instance is WebKitWebViewPlatform
                ? WebKitWebViewControllerCreationParams(
                    allowsInlineMediaPlayback: true,
                    mediaTypesRequiringUserAction: const {},
                  )
                : const PlatformWebViewControllerCreationParams(),
          )
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setBackgroundColor(Colors.black)
          ..addJavaScriptChannel('App', onMessageReceived: _heard)
          ..setNavigationDelegate(
            NavigationDelegate(
              // Their logo and title lead to YouTube: outside, not in the card.
              onNavigationRequest: (request) {
                if (!request.isMainFrame ||
                    request.url.startsWith(AppEnv.webBaseUrl) ||
                    request.url.startsWith('about:')) {
                  return NavigationDecision.navigate;
                }
                final uri = Uri.tryParse(request.url);
                if (uri != null && uri.scheme == 'https') {
                  unawaited(
                    launchUrl(uri, mode: LaunchMode.externalApplication),
                  );
                }
                return NavigationDecision.prevent;
              },
            ),
          );
    final platform = _web.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
    }
    widget.live.addListener(_apply);
    _app = AppLifecycleListener(
      onHide: () {
        _front = false;
        _apply();
      },
      onShow: () {
        _front = true;
        _apply();
      },
    );
    _web.loadHtmlString(_page, baseUrl: AppEnv.webBaseUrl);
  }

  @override
  void dispose() {
    widget.live.removeListener(_apply);
    _app.dispose();
    super.dispose();
  }

  String get _page =>
      '''
<!doctype html><html><head>
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>html,body,#p{margin:0;width:100%;height:100%;background:#000;overflow:hidden}</style>
</head><body><div id="p"></div><script>
var p;
function onYouTubeIframeAPIReady(){
  p=new YT.Player('p',{width:'100%',height:'100%',videoId:'${widget.videoId}',
    playerVars:{playsinline:1,mute:1,rel:0,origin:'${AppEnv.webBaseUrl}'},
    events:{
      onReady:function(){App.postMessage('ready')},
      onStateChange:function(e){App.postMessage('state'+e.data)},
      onError:function(){App.postMessage('error')}}});
}
</script><script src="https://www.youtube.com/iframe_api" onerror="App.postMessage('error')"></script></body></html>''';

  void _heard(JavaScriptMessage message) {
    if (!mounted) return;
    switch (message.message) {
      case 'ready':
        _ready = true;
        _apply();
      case 'state1':
        widget.onPlayed();
      case 'state0':
        widget.onDone();
      case 'error':
        widget.onBroken();
    }
  }

  void _apply() {
    if (!_ready) return;
    _web.runJavaScript(
      '${widget.sound ? 'p.unMute()' : 'p.mute()'};${widget.play && widget.live.value && _front ? 'p.playVideo()' : 'p.pauseVideo()'}',
    );
  }

  @override
  void didUpdateWidget(YoutubeStage old) {
    super.didUpdateWidget(old);
    if (old.play != widget.play || old.sound != widget.sound) _apply();
  }

  /// Taps are the player's; swiping still moves the row and the page.
  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _web);
}
