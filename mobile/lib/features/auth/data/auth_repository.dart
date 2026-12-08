import '../../../core/networking/api_client.dart';
import '../../../core/storage/token_store.dart';

class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    this.phone,
  });

  factory AppUser.fromJson(Json j) => AppUser(
    id: j['id'] as String,
    name: j['name'] as String,
    email: j['email'] as String,
    phone: j['phone'] as String?,
  );

  final String id;
  final String name;
  final String email;
  final String? phone;

  String get firstName => name.trim().split(RegExp(r'\s+')).first;

  Json toJson() => {'id': id, 'name': name, 'email': email, 'phone': phone};
}

class AuthRepository {
  const AuthRepository(this._api, this._tokens);

  final ApiClient _api;
  final TokenStore _tokens;

  Future<AppUser> _storeSession(ApiResponse r) async {
    final data = r.json;
    await _tokens.write(
      AuthTokens(
        accessToken: data['accessToken'] as String,
        refreshToken: data['refreshToken'] as String,
      ),
    );
    return AppUser.fromJson(data['user'] as Json);
  }

  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async => _storeSession(
    await _api.post(
      '/auth/login',
      body: {'email': email, 'password': password},
      auth: false,
    ),
  );

  Future<AppUser> register({
    required String name,
    required String email,
    required String password,
  }) async => _storeSession(
    await _api.post(
      '/auth/register',
      body: {'name': name, 'email': email, 'password': password},
      auth: false,
    ),
  );

  Future<bool> hasSession() async => await _tokens.read() != null;

  Future<AppUser> me() async => AppUser.fromJson((await _api.get('/auth/me')).json);

  Future<AppUser> updateProfile({String? name, String? phone}) async => AppUser.fromJson(
    (await _api.patch(
      '/auth/me',
      body: {'name': ?name, 'phone': ?phone},
    )).json,
  );

  /// Revokes the session on the server when reachable; local tokens are cleared regardless.
  Future<void> signOut() async {
    try {
      if (await _tokens.read() != null) await _api.post('/auth/logout');
    } on Exception {
      // Offline sign-out still forgets the tokens on this device.
    } finally {
      await _tokens.clear();
    }
  }
}
