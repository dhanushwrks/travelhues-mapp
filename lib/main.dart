import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/env.dart';
import 'core/private_box.dart';
import 'core/session_controller.dart';
import 'features/intro/intro_store.dart';
import 'features/planner/trip_reminders.dart';
import 'features/splash/splash.dart';
import 'shared/hue/hue_looks.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(SplashGate(load: _start));
}

/// Everything the first page needs, while the splash is up.
Future<Widget> _start() async {
  if (AppEnv.supabaseReady) {
    await Supabase.initialize(
      url: AppEnv.supabaseUrl,
      publishableKey: AppEnv.supabasePublishableKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.implicit,
      ),
    );
  }

  final phone =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  final box = phone ? await SealedBox.open(const FlutterSecureStorage()) : null;
  final looks = await const PhoneLooksStore().read();

  final app = ProviderContainer(
    overrides: [
      savedLooksProvider.overrideWithValue(looks),
      if (box != null) privateBoxProvider.overrideWithValue(box),
      if (phone) reminderPhoneProvider.overrideWithValue(LocalReminders()),
    ],
  );
  // The first page depends on whether someone is signed in. Known before it is
  // drawn, Home never shows for a moment to someone who has to sign in.
  try {
    await Future.wait([
      app.read(sessionProvider.future),
      app.read(introSeenProvider.future),
    ]).timeout(const Duration(seconds: 3));
  } catch (_) {
    // The router waits for them instead.
  }

  return UncontrolledProviderScope(
    container: app,
    child: const TravelhuesApp(),
  );
}
