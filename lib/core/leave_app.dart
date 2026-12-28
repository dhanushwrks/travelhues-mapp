import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../shared/hue/hue_kit.dart';
import 'session.dart';

/// The phone's Back, by button or by gesture. Pages and sheets close first.
/// With nothing left to close, any other page goes to Home, and Home asks
/// before the app closes.
class AskBeforeLeaving extends RootBackButtonDispatcher {
  AskBeforeLeaving({required this.router, required this.session});
  final GoRouter Function() router;
  final Session? Function() session;

  @override
  Future<bool> didPopRoute() async {
    if (await super.didPopRoute()) return true;
    final go = router();
    final who = session();
    final here = go.routerDelegate.currentConfiguration.uri.path;
    // Signed out there is only the page they are on.
    if (who != null && here != homeForRole(who.role)) {
      go.go(homeForRole(who.role));
      return true;
    }
    final context = go.routerDelegate.navigatorKey.currentContext;
    // Nothing is drawn yet: the phone closes it as it always did.
    if (context == null || !context.mounted) return false;
    // The phone gets its answer now, not when the question is closed.
    unawaited(
      askToLeave(context, signedIn: who != null).then((leave) {
        if (leave) SystemNavigator.pop();
      }),
    );
    return true;
  }
}

Future<bool> askToLeave(BuildContext context, {bool signedIn = true}) async =>
    await showHueSheet<bool>(
      context,
      title: 'Leaving already?',
      sub: signedIn
          ? 'Everything is saved. We will keep your window seat.'
          : 'We will keep your window seat.',
      builder: (sheet, _) => Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 50,
              child: HueButton(
                'Leave',
                secondary: true,
                onPressed: () => Navigator.of(sheet).pop(true),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: 50,
              child: HueButton(
                'Stay',
                onPressed: () => Navigator.of(sheet).pop(false),
              ),
            ),
          ),
        ],
      ),
    ) ??
    false;
