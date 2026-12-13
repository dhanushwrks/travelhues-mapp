import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../shared/maps_repository.dart';

/// "Estimate from Maps" for the leg between two stops.
class CommuteEstimateButton extends ConsumerStatefulWidget {
  const CommuteEstimateButton({
    super.key,
    required this.from,
    required this.to,
    required this.mode,
    required this.onEstimate,
  });

  final LatLng from;
  final LatLng to;

  /// A commute mode other than flight.
  final String mode;
  final void Function(int minutes, int distanceM) onEstimate;

  @override
  ConsumerState<CommuteEstimateButton> createState() => _CommuteEstimateButtonState();
}

class _CommuteEstimateButtonState extends ConsumerState<CommuteEstimateButton> {
  var _busy = false;
  var _error = '';

  @override
  void didUpdateWidget(covariant CommuteEstimateButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode) _error = '';
  }

  Future<void> _estimate() async {
    final mode = widget.mode;
    setState(() {
      _busy = true;
      _error = '';
    });
    var error = '';
    try {
      final result = await ref.read(mapsRepositoryProvider).route([widget.from, widget.to], mode: mode);
      // The mode may have changed while Maps was answering.
      if (!mounted || widget.mode != mode) return;
      if (result.path.isEmpty) {
        error = mode == 'public'
            ? 'No public route found. Enter time yourself.'
            : 'Could not estimate. Enter time yourself.';
      } else {
        widget.onEstimate(math.max(1, (result.durationSeconds / 60).round()), result.distanceM);
      }
    } catch (e) {
      error = apiErrorMessage(e, 'Could not estimate. Enter time yourself.');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          onPressed: _busy ? null : _estimate,
          icon: _busy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.near_me_outlined, size: 18),
          label: const Text('Estimate from Maps'),
        ),
        if (_error.isNotEmpty)
          Text(_error, style: const TextStyle(color: ThColors.primary, fontSize: 12)),
      ],
    );
  }
}
