import '../api/api_client.dart';
import '../models/models.dart';

class AuthRepository {
  AuthRepository(this._client);

  final ApiClient _client;

  Future<AuthSession> login({required String email, required String password}) =>
      _client.post(
        '/auth/login',
        body: {'email': email, 'password': password},
        parse: (data) => AuthSession.fromJson(asMap(data)),
      );

  Future<AuthSession> register({
    required String orgName,
    required String fullName,
    required String email,
    required String password,
    String phone = '',
  }) =>
      _client.post(
        '/auth/register',
        body: {
          'org_name': orgName,
          'full_name': fullName,
          'email': email,
          'password': password,
          'phone': phone,
        },
        parse: (data) => AuthSession.fromJson(asMap(data)),
      );

  Future<AppUser> me() => _client.get(
        '/auth/me',
        parse: (data) => AppUser.fromJson(asMap(data)),
      );
}
