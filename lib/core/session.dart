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
  });

  final String token;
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
    SessionRole? role,
    String? username,
    String? displayName,
  }) {
    return Session(
      token: token ?? this.token,
      role: role ?? this.role,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
    );
  }
}
