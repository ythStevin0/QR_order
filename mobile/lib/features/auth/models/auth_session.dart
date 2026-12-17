class StaffRoleInfo {
  final int outletId;
  final String role;

  const StaffRoleInfo({required this.outletId, required this.role});

  factory StaffRoleInfo.fromJson(Map<String, dynamic> json) {
    final outlet = json['outletId'];
    final value = json['role'];
    if (outlet is! int ||
        outlet < 1 ||
        value is! String ||
        !const ['ADMIN', 'KITCHEN', 'CASHIER'].contains(value)) {
      throw const FormatException('Hak akses staf tidak valid.');
    }
    return StaffRoleInfo(outletId: outlet, role: value);
  }
}

class AuthSession {
  final bool isAuthenticated;
  final bool isGuest;
  final DateTime? expiresAt;
  final String username;
  final String displayName;
  final List<StaffRoleInfo> roles;

  const AuthSession({
    this.isAuthenticated = false,
    this.isGuest = true,
    this.expiresAt,
    this.username = 'tamu',
    this.displayName = 'Pelanggan Tamu',
    this.roles = const [],
  });

  factory AuthSession.guest() => const AuthSession(
    isAuthenticated: false,
    isGuest: true,

    username: 'tamu',
    displayName: 'Pelanggan Tamu',
    roles: [],
  );

  factory AuthSession.fromLoginResponse(Map<String, dynamic> json) {
    final rawRoles = json['roles'] as List<dynamic>? ?? [];
    final expiry = DateTime.tryParse(json['expiresAt'] as String? ?? '');
    if (rawRoles.isEmpty || expiry == null || !expiry.isAfter(DateTime.now())) {
      throw const FormatException('Sesi tidak valid atau telah berakhir.');
    }
    return AuthSession(
      isAuthenticated: true,
      isGuest: false,
      expiresAt: expiry,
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
