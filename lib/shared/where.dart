import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../core/session_controller.dart' show secureStorageProvider;
import 'hue/hue_kit.dart';

/// Roughly where the phone is. Kept in memory only: it is compared with places
/// on the phone itself and never sent to our server. Only the name of their town
/// is, once they save it as their home.
class Where {
  const Where(this.lat, this.lng);
  final double lat;
  final double lng;

  /// In a straight line.
  double kmTo(double toLat, double toLng) {
    double rad(double d) => d * math.pi / 180;
    final a =
        math.pow(math.sin(rad(toLat - lat) / 2), 2) +
        math.cos(rad(lat)) *
            math.cos(rad(toLat)) *
            math.pow(math.sin(rad(toLng - lng) / 2), 2);
    return 12742 * math.asin(math.min(1, math.sqrt(a)));
  }
}

enum WhereAnswer {
  yes,

  /// Not now; it can be asked again.
  no,

  /// Only the phone's settings can change it.
  never,

  /// Location is off for the whole phone.
  off,

  /// Allowed, but the phone does not know.
  unknown,
}

/// The phone's own location, apart so that tests need no phone.
class Locator {
  const Locator();

  Future<bool> allowed() async => _ok(await Geolocator.checkPermission());

  Future<WhereAnswer> ask() async {
    if (!await Geolocator.isLocationServiceEnabled()) return WhereAnswer.off;
    var now = await Geolocator.checkPermission();
    if (now == LocationPermission.denied) {
      now = await Geolocator.requestPermission();
    }
    return _ok(now)
        ? WhereAnswer.yes
        : now == LocationPermission.deniedForever
        ? WhereAnswer.never
        : WhereAnswer.no;
  }

  /// The town is enough, so the last known spot will do.
  Future<Where?> at() async {
    final last = await Geolocator.getLastKnownPosition();
    final fresh =
        last != null &&
        DateTime.now().difference(last.timestamp) < const Duration(hours: 1);
    final spot = fresh
        ? last
        : await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.low,
              timeLimit: Duration(seconds: 15),
            ),
          ).then<Position?>((p) => p, onError: (Object _) => last);
    return spot == null ? null : Where(spot.latitude, spot.longitude);
  }

  Future<void> settings({required bool app}) async => app
      ? await Geolocator.openAppSettings()
      : await Geolocator.openLocationSettings();

  static bool _ok(LocationPermission p) =>
      p == LocationPermission.whileInUse || p == LocationPermission.always;
}

final locatorProvider = Provider<Locator>((ref) => const Locator());

/// Where they are, or null: not asked yet, not allowed, or turned off here.
final whereProvider = NotifierProvider<WhereNotifier, Where?>(
  WhereNotifier.new,
);

class WhereNotifier extends Notifier<Where?> {
  static const _off = 'travelhues.where.off';

  @override
  Where? build() {
    _look();
    return null;
  }

  /// Once they have said yes, without asking again.
  Future<void> _look() async {
    try {
      final store = ref.read(secureStorageProvider);
      final locator = ref.read(locatorProvider);
      if (await store.read(key: _off) == '1' || !await locator.allowed()) {
        return;
      }
      final at = await locator.at();
      if (ref.mounted) state = at;
    } catch (_) {
      // Everything works without it.
    }
  }

  Future<WhereAnswer> ask() async {
    try {
      final locator = ref.read(locatorProvider);
      final answer = await locator.ask();
      if (answer != WhereAnswer.yes) return answer;
      await ref.read(secureStorageProvider).delete(key: _off);
      final at = await locator.at();
      if (!ref.mounted || at == null) return WhereAnswer.unknown;
      state = at;
      return WhereAnswer.yes;
    } catch (_) {
      return WhereAnswer.unknown;
    }
  }

  Future<void> turnOff() async {
    state = null;
    try {
      await ref.read(secureStorageProvider).write(key: _off, value: '1');
    } catch (_) {
      // Off until the app starts again.
    }
  }
}

/// Asks, and says what to do when the phone says no. True: we know where.
Future<bool> askWhere(BuildContext context, WidgetRef ref) async {
  final answer = await ref.read(whereProvider.notifier).ask();
  if (!context.mounted) return answer == WhereAnswer.yes;
  void open({required bool app}) =>
      ref.read(locatorProvider).settings(app: app).ignore();
  switch (answer) {
    case WhereAnswer.yes:
      return true;
    case WhereAnswer.no:
      hueToast(context, 'No problem. Everything works without it.');
    case WhereAnswer.never:
      hueToast(
        context,
        'Your phone does not let Travelhues see your location.',
        action: 'Settings',
        onAction: () => open(app: true),
      );
    case WhereAnswer.off:
      hueToast(
        context,
        'Location is off on your phone.',
        action: 'Turn on',
        onAction: () => open(app: false),
      );
    case WhereAnswer.unknown:
      hueToast(context, 'Your phone does not know where it is yet. Try again.');
  }
  return false;
}
