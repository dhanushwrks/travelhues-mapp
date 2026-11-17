import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router.dart';
import 'core/theme.dart';

class TravelhuesApp extends ConsumerWidget {
  const TravelhuesApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'Travelhues',
      debugShowCheckedModeBanner: false,
      theme: buildTravelhuesTheme(),
      routerConfig: router,
    );
  }
}
