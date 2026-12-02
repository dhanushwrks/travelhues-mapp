import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../core/theme.dart';

class RouteMapPoint {
  const RouteMapPoint({
    required this.id,
    required this.lat,
    required this.lng,
    required this.label,
    this.type = 'activity',
  });

  final String id;
  final double lat;
  final double lng;
  final String label;
  final String type;

  LatLng get latLng => LatLng(lat, lng);

  bool get hasCoords => lat.abs() > 0.0001 || lng.abs() > 0.0001;
}

/// Flutter stand-in for web `RouteMap`: markers always, polyline when [connected].
class RouteMap extends StatefulWidget {
  const RouteMap({
    super.key,
    required this.points,
    required this.onSelect,
    this.connected = true,
  });

  final List<RouteMapPoint> points;
  final ValueChanged<String> onSelect;
  final bool connected;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  GoogleMapController? _controller;
  String? _selectedId;

  List<RouteMapPoint> get _valid =>
      widget.points.where((p) => p.hasCoords).toList(growable: false);

  @override
  void didUpdateWidget(covariant RouteMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_samePoints(oldWidget.points, widget.points) ||
        oldWidget.connected != widget.connected) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitBounds());
    }
  }

  bool _samePoints(List<RouteMapPoint> a, List<RouteMapPoint> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id || a[i].lat != b[i].lat || a[i].lng != b[i].lng) {
        return false;
      }
    }
    return true;
  }

  Future<void> _fitBounds() async {
    final controller = _controller;
    final points = _valid;
    if (controller == null || points.isEmpty) return;
    if (points.length == 1) {
      await controller.animateCamera(
        CameraUpdate.newLatLngZoom(points.first.latLng, 14),
      );
      return;
    }
    var minLat = points.first.lat;
    var maxLat = points.first.lat;
    var minLng = points.first.lng;
    var maxLng = points.first.lng;
    for (final p in points.skip(1)) {
      minLat = math.min(minLat, p.lat);
      maxLat = math.max(maxLat, p.lat);
      minLng = math.min(minLng, p.lng);
      maxLng = math.max(maxLng, p.lng);
    }
    await controller.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(minLat, minLng),
          northeast: LatLng(maxLat, maxLng),
        ),
        56,
      ),
    );
  }

  Set<Marker> _markers() {
    final points = _valid;
    return {
      for (var i = 0; i < points.length; i++)
        Marker(
          markerId: MarkerId(points[i].id),
          position: points[i].latLng,
          infoWindow: InfoWindow(
            title: '${i + 1}. ${points[i].label}',
            snippet: points[i].type,
          ),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            points[i].id == _selectedId
                ? BitmapDescriptor.hueRose
                : BitmapDescriptor.hueAzure,
          ),
          onTap: () {
            setState(() => _selectedId = points[i].id);
            widget.onSelect(points[i].id);
          },
        ),
    };
  }

  Set<Polyline> _polylines() {
    if (!widget.connected) return const {};
    final points = _valid;
    if (points.length < 2) return const {};
    return {
      Polyline(
        polylineId: const PolylineId('route'),
        color: ThColors.primary,
        width: 4,
        points: points.map((p) => p.latLng).toList(growable: false),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final points = _valid;
    if (points.isEmpty) {
      return Container(
        color: ThColors.border.withValues(alpha: 0.35),
        alignment: Alignment.center,
        child: const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No mapped stops for this view yet.',
            textAlign: TextAlign.center,
            style: TextStyle(color: ThColors.muted),
          ),
        ),
      );
    }

    final center = points.first.latLng;
    return GoogleMap(
      initialCameraPosition: CameraPosition(target: center, zoom: 12),
      markers: _markers(),
      polylines: _polylines(),
      myLocationButtonEnabled: false,
      compassEnabled: false,
      mapToolbarEnabled: false,
      zoomControlsEnabled: false,
      onMapCreated: (controller) {
        _controller = controller;
        _fitBounds();
      },
    );
  }

  @override
  void dispose() {
    _controller = null;
    super.dispose();
  }
}
