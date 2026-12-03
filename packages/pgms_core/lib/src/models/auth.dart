import 'json.dart';

class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    this.orgId,
    this.phone = '',
    this.isActive = true,
  });

  final String id;
  final String? orgId;
  final String email;
  final String phone;
  final String fullName;
  final String role;
  final bool isActive;

  bool get isTenant => role == 'tenant';
  bool get isAdmin => role == 'owner' || role == 'manager';

  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
  }

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: asString(json['id']),
        orgId: asStringOrNull(json['org_id']),
        email: asString(json['email']),
        phone: asString(json['phone']),
        fullName: asString(json['full_name']),
        role: asString(json['role']),
        isActive: asBool(json['is_active']),
      );
}

class TokenPair {
  const TokenPair({required this.accessToken, required this.refreshToken});

  final String accessToken;
  final String refreshToken;

  factory TokenPair.fromJson(Map<String, dynamic> json) => TokenPair(
        accessToken: asString(json['access_token']),
        refreshToken: asString(json['refresh_token']),
      );
}

class AuthSession {
  const AuthSession({required this.user, required this.tokens});

  final AppUser user;
  final TokenPair tokens;

  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
        user: AppUser.fromJson(asMap(json['user'])),
        tokens: TokenPair.fromJson(asMap(json['tokens'])),
      );
}
