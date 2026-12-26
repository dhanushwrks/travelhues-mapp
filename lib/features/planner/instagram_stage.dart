import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../../core/env.dart';

/// Replaced in tests, which have no web view.
final instagramStageProvider =
    Provider<Widget Function(String url, VoidCallback onBroken)>(
      (_) =>
          (url, onBroken) => InstagramStage(url: url, onBroken: onBroken),
    );

/// Instagram's own embed code for a public reel. Their rules: only their
/// player, as they draw it, and nothing read out of it, not even a play.
@visibleForTesting
String instagramPage(String url) {
  final link = const HtmlEscape().convert(url);
  // Never narrower than 326, so on most phones it is made smaller as a whole:
  // their name bar and buttons have to stay in sight.
  return '''
<!doctype html><html><head>
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>html,body{margin:0;height:100%;background:#000;overflow:hidden}
body{display:flex;justify-content:center;align-items:center}
main{flex:none;width:100%;max-width:max(326px,calc((100vh - 185px)*.8))}
.instagram-media{margin:0!important;width:100%!important}</style>
</head><body><main><blockquote class="instagram-media" data-instgrm-permalink="$link" data-instgrm-version="14"></blockquote></main>
<script>
var box=document.querySelector('main');
function fit(){box.style.transform='scale('+Math.min(1,innerHeight/box.offsetHeight)+')'}
new ResizeObserver(fit).observe(box);addEventListener('resize',fit);
var tries=0,wait=setInterval(function(){
  if(document.querySelector('iframe.instagram-media-rendered')){clearInterval(wait);App.postMessage('ready')}
  else if(++tries>60){clearInterval(wait);App.postMessage('error')}
},250);
</script><script async src="https://www.instagram.com/embed.js" onerror="App.postMessage('error')"></script></body></html>''';
}

/// A reel in Instagram's own player. It starts with a tap, and stops when this
/// widget goes: there is no other way to stop it from outside.
class InstagramStage extends StatefulWidget {
  const InstagramStage({super.key, required this.url, required this.onBroken});
  final String url;
  final VoidCallback onBroken;

  @override
  State<InstagramStage> createState() => _InstagramStageState();
}

class _InstagramStageState extends State<InstagramStage> {
  late final WebViewController _web;
  late final AppLifecycleListener _app;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _web =
        WebViewController.fromPlatformCreationParams(
            WebViewPlatform.instance is WebKitWebViewPlatform
                ? WebKitWebViewControllerCreationParams(
                    allowsInlineMediaPlayback: true,
                  )
                : const PlatformWebViewControllerCreationParams(),
          )
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setBackgroundColor(Colors.black)
          ..addJavaScriptChannel('App', onMessageReceived: _heard)
          ..setNavigationDelegate(
            NavigationDelegate(
              // The name, the heart and "View more" open Instagram.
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
    _app = AppLifecycleListener(onHide: _stop, onShow: _load);
    _load();
  }

  void _load() {
    if (mounted) setState(() => _ready = false);
    unawaited(
      _web.loadHtmlString(
        instagramPage(widget.url),
        baseUrl: AppEnv.webBaseUrl,
      ),
    );
  }

  /// An empty page, or the sound goes on behind another app or video.
  void _stop() => unawaited(_web.loadRequest(Uri.parse('about:blank')));

  void _heard(JavaScriptMessage message) {
    if (!mounted) return;
    if (message.message == 'ready') setState(() => _ready = true);
    if (message.message == 'error') widget.onBroken();
  }

  @override
  void dispose() {
    _app.dispose();
    _stop();
    super.dispose();
  }

  /// Taps are the player's; swiping still moves to the next video.
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      WebViewWidget(controller: _web),
      if (!_ready)
        const ColoredBox(
          color: Colors.black,
          child: Center(child: CircularProgressIndicator(color: Colors.white)),
        ),
    ],
  );
}
