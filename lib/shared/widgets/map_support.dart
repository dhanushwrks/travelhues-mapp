import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../hue/hue_kit.dart' show Hue;

/// Google Maps has no desktop build.
bool get mapsSupported =>
    kIsWeb ||
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

const _maps = MethodChannel('travelhues/maps');

/// Tells Google's maps on screen which look they have, for the tiles that are
/// still loading. Only on Android; see `MainActivity.kt`.
Future<void> paintMaps({required bool dark}) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  try {
    await _maps.invokeMethod<void>('looks', dark);
  } catch (_) {
    // Then those tiles are white for a moment.
  }
}

class MapMessage extends StatelessWidget {
  const MapMessage(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Hue.sand,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: Hue.muted)),
        ),
      ),
    );
  }
}
