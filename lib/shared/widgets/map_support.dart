import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../hue/hue_kit.dart' show Hue;

/// Google Maps has no desktop build.
bool get mapsSupported =>
    kIsWeb ||
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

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
