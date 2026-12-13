import '../../../core/session.dart';
import 'onboarding_models.dart';

/// Where a traveler lands once a session exists.
///
/// New accounts (email signup, Google started from Create account, or an auth
/// payload that looks brand new) go to the quiz. A draft that is waiting to be
/// saved goes back to that draft. Returning sign-ins keep their original path.
String postAuthDestination({
  required SessionRole role,
  required bool signupRoute,
  required AuthPurpose purpose,
  required OnboardingStatus? status,
  required bool freshAccount,
  required bool reachedDraft,
  required String? returnPath,
}) {
  if (role == SessionRole.admin || role == SessionRole.tcc) {
    return returnPath ?? homeForRole(role);
  }
  if (purpose == AuthPurpose.saveTrip ||
      (returnPath != null && returnPath.startsWith('/onboarding/plan'))) {
    return '/onboarding/plan';
  }
  final done = status?.finished ?? false;
  final sendToQuiz = !done && (signupRoute || purpose == AuthPurpose.newTraveler || freshAccount);
  if (sendToQuiz) {
    return reachedDraft ? '/onboarding/plan' : '/onboarding';
  }
  return returnPath ?? homeForRole(role);
}

/// The share screen keeps the trip list when this install already has trips.
/// A reel or YouTube link with nowhere to put it asks who and budget instead.
enum ShareTargetMode { pickTrip, fastPath }

ShareTargetMode shareTargetMode({
  required String text,
  required int tripCount,
}) {
  if (tripCount > 0) return ShareTargetMode.pickTrip;
  if (isVideoShare(text)) return ShareTargetMode.fastPath;
  return ShareTargetMode.pickTrip;
}

/// True when the auth payload belongs to an account created moments ago.
///
/// Email signup always takes the signup route, so this mainly catches Google
/// from the sign-in screen, which creates an account without visiting /signup.
bool looksLikeNewAccount(Map<String, dynamic>? data, {DateTime? now}) {
  if (data == null) return false;
  if (_flag(data['isNew']) || _flag(data['created'])) return true;
  final user = data['user'];
  if (user is! Map) return false;
  if (_flag(user['isNew']) || _flag(user['created'])) return true;
  final raw = user['createdAt'] ?? user['created_at'];
  final created = DateTime.tryParse('${raw ?? ''}');
  if (created == null) return false;
  final clock = (now ?? DateTime.now()).toUtc();
  return clock.difference(created.toUtc()).abs() <= const Duration(minutes: 3);
}

bool _flag(Object? value) => value == true || value == 'true';
