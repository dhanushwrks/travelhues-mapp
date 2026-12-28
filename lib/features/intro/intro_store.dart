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

/// Where a sign-in leads: back to the page that asked for it, or Home. A traveler
/// goes past the first questions, which let known ones through at once.
///
/// Someone who came for a friend's trip or to keep a booking gets that first.
/// The card on Home asks them later.
/// A creator has told us who they are already, and lands on Home too.
String landingAfterLogin(SessionRole role, String? back, {bool creator = false}) {
  if (role != SessionRole.traveler) return back ?? homeForRole(role);
  if (creator) return back ?? '/';
  if (back == null || back == '/') return '/welcome?new=1';
  const first = ['/trips/join', '/trip-invite', '/trips/add', '/welcome'];
  if (first.any(back.startsWith)) return back;
  return '/welcome?new=1&next=${Uri.encodeComponent(back)}';
}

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
