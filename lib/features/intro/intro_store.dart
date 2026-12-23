import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session.dart';
import '../../core/session_controller.dart';
import 'intro_content.dart';

const _kIntroSeen = 'th_intro_seen';

/// Whether this device has already been through the intro tour.
///
/// If storage cannot be read we say "seen": better to skip the tour than to
/// show it on every launch.
final introSeenProvider = AsyncNotifierProvider<IntroSeenController, bool>(
  IntroSeenController.new,
);

class IntroSeenController extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    try {
      final value = await ref
          .read(secureStorageProvider)
          .read(key: _kIntroSeen);
      return value == '1';
    } catch (_) {
      return true;
    }
  }

  Future<void> markSeen() async {
    // Flip the in-memory flag first so the router and UI move on at once.
    state = const AsyncData(true);
    try {
      await ref.read(secureStorageProvider).write(key: _kIntroSeen, value: '1');
    } catch (_) {
      // Not persisting only means the tour may show once more.
    }
  }
}

/// Where a sign-in leads: back to the page that asked for it, or on. A traveler
/// goes past the first questions, which let known ones through to Home.
String landingAfterLogin(SessionRole role, String? back) =>
    back ??
    (role == SessionRole.traveler ? '/welcome?new=1' : homeForRole(role));

/// Where to send someone who has just signed in, or null to send them
/// straight to [destination].
///
/// The tour comes first and then continues on to [destination]. Admins skip
/// it. Normally only a first login sees it; [IntroFlags.showAfterEveryLogin]
/// shows it on every login.
String? introRouteAfterLogin({
  required bool? seen,
  required SessionRole role,
  required String destination,
}) {
  if (role == SessionRole.admin) return null;
  final due = IntroFlags.showAfterEveryLogin || seen == false;
  if (!due) return null;
  return '/intro?next=${Uri.encodeComponent(destination)}';
}

/// The tour greets signed-out first-timers who open the app on Home.
///
/// Deep links (creator invites, itinerary links, sign-in) land on their own
/// paths, so they are never interrupted.
bool shouldShowIntro({
  required bool? seen,
  required bool signedIn,
  required String path,
}) {
  return seen == false && !signedIn && path == '/';
}
