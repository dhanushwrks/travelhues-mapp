import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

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
      color: const Color(0xFFEFECE6),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF5C6570))),
        ),
      ),
    );
  }
}
