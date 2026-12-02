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
  });

  final String token;
  final String refreshToken;
  final SessionRole role;
  final String username;
  final String displayName;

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
  }) {
    return Session(
      token: token ?? this.token,
      refreshToken: refreshToken ?? this.refreshToken,
      role: role ?? this.role,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
    );
  }
}
