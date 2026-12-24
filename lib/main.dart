import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/env.dart';
import 'core/private_box.dart';
import 'features/planner/trip_reminders.dart';
import 'shared/hue/hue_looks.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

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

  runApp(
    ProviderScope(
      overrides: [
        savedLooksProvider.overrideWithValue(looks),
        if (box != null) privateBoxProvider.overrideWithValue(box),
        if (phone) reminderPhoneProvider.overrideWithValue(LocalReminders()),
      ],
      child: const TravelhuesApp(),
    ),
  );
}
