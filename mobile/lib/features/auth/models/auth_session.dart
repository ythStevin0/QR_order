class StaffRoleInfo {
  final int outletId;
  final String role;

  const StaffRoleInfo({
    required this.outletId,
    required this.role,
  });

  factory StaffRoleInfo.fromJson(Map<String, dynamic> json) {
    return StaffRoleInfo(
      outletId: (json['outletId'] as num?)?.toInt() ?? 1,
      role: json['role'] as String? ?? 'KITCHEN',
    );
  }
}

class AuthSession {
  final bool isAuthenticated;
  final bool isGuest;
  final String? token;
  final String username;
  final String displayName;
  final List<StaffRoleInfo> roles;

  const AuthSession({
    this.isAuthenticated = false,
    this.isGuest = true,
    this.token,
    this.username = 'tamu',
    this.displayName = 'Pelanggan Tamu',
    this.roles = const [],
  });

  factory AuthSession.guest() => const AuthSession(
        isAuthenticated: false,
        isGuest: true,
        token: null,
        username: 'tamu',
        displayName: 'Pelanggan Tamu',
        roles: [],
      );

  factory AuthSession.fromLoginResponse(Map<String, dynamic> json) {
    final rawRoles = json['roles'] as List<dynamic>? ?? [];
    return AuthSession(
      isAuthenticated: true,
      isGuest: false,
      token: json['token'] as String?,
      username: json['username'] as String? ?? 'staff',
      displayName: json['displayName'] as String? ?? 'Staf Outlet',
      roles: rawRoles
          .map((e) => StaffRoleInfo.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  bool get isStaff => roles.any(
        (r) => r.role == 'KITCHEN' || r.role == 'ADMIN' || r.role == 'CASHIER',
      );

  String get primaryRoleLabel {
    if (!isAuthenticated) return 'Mode Tamu (Tanpa Login)';
    if (roles.isEmpty) return 'Pelanggan Terdaftar';
    return roles.map((r) => r.role).toSet().join(' • ');
  }
}
