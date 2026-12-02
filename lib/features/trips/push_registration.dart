import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/session_controller.dart';
import 'trip_repository.dart';

const _storage = FlutterSecureStorage();
const _installKey = 'travelhues.push.install';

/// Records this install so a Firebase token can replace it later.
/// Firebase is not bundled: there is no google-services config in the app,
/// and adding the SDK would fail the Android build. The API accepts `fcm`
/// tokens through the same call when a project is connected.
class PushRegistration extends ConsumerStatefulWidget {
  const PushRegistration({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<PushRegistration> createState() => _PushRegistrationState();
}

class _PushRegistrationState extends ConsumerState<PushRegistration> {
  var _sent = false;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider).value;
    if (session != null && !_sent) {
      _sent = true;
      Future.microtask(_register);
    }
    if (session == null) _sent = false;
    return widget.child;
  }

  Future<void> _register() async {
    try {
      var token = await _storage.read(key: _installKey);
      if (token == null || token.isEmpty) {
        token = 'install-${DateTime.now().microsecondsSinceEpoch}';
        await _storage.write(key: _installKey, value: token);
      }
      final platform = switch (defaultTargetPlatform) {
        TargetPlatform.iOS => 'ios',
        TargetPlatform.android => 'android',
        _ => 'other',
      };
      await ref.read(tripRepositoryProvider).registerDevice(
            token: token,
            platform: platform,
            provider: 'install',
          );
    } catch (_) {
      // Registration can wait until the next launch.
    }
  }
}

/// Sends a real Firebase Cloud Messaging token once the app has one.
Future<void> registerFcmToken(WidgetRef ref, String token, {required String platform}) {
  return ref.read(tripRepositoryProvider).registerDevice(
        token: token,
        platform: platform,
        provider: 'fcm',
      );
}
