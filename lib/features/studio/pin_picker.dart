import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/theme.dart';
import '../../shared/widgets/motion.dart';

/// Rough map centre per country, used to open the pin picker near the story.
const _centers = <String, LatLng>{
  'IN': LatLng(22.5, 79),
  'TH': LatLng(15.8, 100.9),
  'ID': LatLng(-2.5, 118),
  'VN': LatLng(16, 107.8),
  'LK': LatLng(7.8, 80.7),
  'NP': LatLng(28.4, 84.1),
  'BT': LatLng(27.5, 90.4),
  'MV': LatLng(3.2, 73.2),
  'MY': LatLng(4.2, 102),
  'SG': LatLng(1.35, 103.82),
  'AE': LatLng(24.3, 54.3),
  'JP': LatLng(36.2, 138.2),
  'KR': LatLng(36.5, 127.9),
  'PH': LatLng(12.9, 121.8),
  'TR': LatLng(39, 35),
  'FR': LatLng(46.6, 2.4),
  'IT': LatLng(42.8, 12.6),
  'ES': LatLng(40.2, -3.7),
  'GB': LatLng(54.4, -2.5),
  'US': LatLng(39.8, -98.6),
};

LatLng countryCenter(String code) => _centers[code.toUpperCase()] ?? const LatLng(22.5, 79);

/// Full-screen map: tap to drop a pin, then confirm. Pops with the [LatLng].
class PinPickerScreen extends StatefulWidget {
  const PinPickerScreen({super.key, required this.start, this.title = 'Drop a pin', this.zoom = 4.5, this.initial});

  final LatLng start;
  final LatLng? initial;
  final String title;
  final double zoom;

  /// [current] pre-places the pin (when editing); [zoomedIn] opens close up.
  static Future<LatLng?> open(
    BuildContext context, {
    required LatLng start,
    LatLng? current,
    String title = 'Drop a pin',
    bool zoomedIn = false,
  }) {
    return Navigator.of(context, rootNavigator: true).push<LatLng>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PinPickerScreen(
          start: current ?? start,
          initial: current,
          title: title,
          zoom: zoomedIn || current != null ? 13 : 4.5,
        ),
      ),
    );
  }

  @override
  State<PinPickerScreen> createState() => _PinPickerScreenState();
}

class _PinPickerScreenState extends State<PinPickerScreen> {
  late LatLng? _pin = widget.initial;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(
        children: [
          FlutterMap(
            options: MapOptions(
              initialCenter: widget.start,
              initialZoom: widget.zoom,
              onTap: (_, point) => setState(() => _pin = point),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.travelhues.travelhues_mapp',
              ),
              if (_pin != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _pin!,
                      width: 28,
                      height: 28,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          color: Color(0xFFE23D3D),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(color: Color(0x44000000), blurRadius: 4),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 24 + MediaQuery.paddingOf(context).bottom,
            child: AnimatedSwitcher(
              duration: ThMotion.medium,
              child: _pin == null
                  ? Container(
                      key: const ValueKey('hint'),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: ThColors.card,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: ThShadows.lifted,
                      ),
                      child: const Text(
                        'Tap the map where this is.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    )
                  : FilledButton(
                      key: const ValueKey('confirm'),
                      onPressed: () => Navigator.of(context).pop(_pin),
                      child: Text(
                        'Use this spot  (${_pin!.latitude.toStringAsFixed(4)}, ${_pin!.longitude.toStringAsFixed(4)})',
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
