enum SessionRole { traveler, tcc, admin }

SessionRole sessionRoleFromString(String? value) {
  switch (value) {
    case 'admin':
      return SessionRole.admin;
    case 'tcc':
      return SessionRole.tcc;
    default:
      return SessionRole.traveler;
  }
}

String sessionRoleToString(SessionRole role) {
  switch (role) {
    case SessionRole.admin:
      return 'admin';
    case SessionRole.tcc:
      return 'tcc';
    case SessionRole.traveler:
      return 'traveler';
  }
}

/// In-app path to open after sign-in. Anything else is ignored.
String? safeReturnPath(String? raw) {
  if (raw == null) return null;
  final path = raw.trim();
  if (path.length > 180 || !path.startsWith('/') || path.startsWith('//')) {
    return null;
  }
  if (path.contains('://') || path.contains('\\')) return null;
  return path;
}

String homeForRole(SessionRole role) {
  switch (role) {
    case SessionRole.admin:
      return '/admin';
    case SessionRole.tcc:
      return '/storefront';
    case SessionRole.traveler:
      return '/';
  }
}

class Session {
  const Session({
    required this.token,
    required this.role,
    required this.username,
    required this.displayName,
    this.refreshToken = '',
    this.creator = false,
  });

  final String token;
  final String refreshToken;

  /// The side of the app that is open. A creator can be on either.
  final SessionRole role;

  /// Set for a creator who is on the traveller side. Ask [isCreator].
  final bool creator;
  final String username;
  final String displayName;

  /// The account has a creator side, whichever side is open now.
  bool get isCreator => creator || role == SessionRole.tcc;

  String get firstName {
    final parts = displayName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'there';
    return parts.first;
  }

  Session copyWith({
    String? token,
    String? refreshToken,
    SessionRole? role,
    String? username,
    String? displayName,
    bool? creator,
  }) {
    return Session(
      token: token ?? this.token,
      refreshToken: refreshToken ?? this.refreshToken,
      role: role ?? this.role,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      creator: creator ?? isCreator,
    );
  }
}
