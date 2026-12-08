import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/networking/api_client.dart';
import '../../../core/networking/api_exception.dart';
import '../../../core/providers.dart';
import '../data/auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(
    ref.watch(apiClientProvider),
    ref.watch(tokenStoreProvider),
  ),
);

sealed class AuthState {
  const AuthState();
}

/// Restoring a saved session at launch.
class AuthRestoring extends AuthState {
  const AuthRestoring();
}

class SignedIn extends AuthState {
  const SignedIn(this.user);
  final AppUser user;
}

class SignedOut extends AuthState {
  const SignedOut({this.notice});

  /// Why the customer was signed out, when it was not their choice (e.g. session expired).
  final String? notice;
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

class AuthController extends Notifier<AuthState> {
  static const _cachedUserKey = 'qb.user';

  AuthRepository get _repo => ref.read(authRepositoryProvider);

  @override
  AuthState build() {
    ref.read(apiClientProvider).onSessionEnded = () {
      if (state is SignedIn) {
        _forgetUser();
        state = const SignedOut(
          notice: 'Your session has ended. Please sign in again.',
        );
      }
    };
    unawaited(_restore());
    return const AuthRestoring();
  }

  Future<void> _restore() async {
    if (!await _repo.hasSession()) {
      state = const SignedOut();
      return;
    }
    try {
      final user = await _repo.me();
      _rememberUser(user);
      state = SignedIn(user);
    } on ApiException catch (e) {
      // Offline at launch: keep the customer signed in with the last known profile.
      final cached = _cachedUser();
      state = e.isNetwork && cached != null ? SignedIn(cached) : const SignedOut();
    }
  }

  Future<AppUser> signIn(String email, String password) async {
    final user = await _repo.signIn(email: email, password: password);
    _rememberUser(user);
    state = SignedIn(user);
    return user;
  }

  Future<AppUser> register(String name, String email, String password) async {
    final user = await _repo.register(
      name: name,
      email: email,
      password: password,
    );
    _rememberUser(user);
    state = SignedIn(user);
    return user;
  }

  Future<void> updateProfile({String? name, String? phone}) async {
    final user = await _repo.updateProfile(name: name, phone: phone);
    _rememberUser(user);
    state = SignedIn(user);
  }

  Future<void> signOut() async {
    await _repo.signOut();
    _forgetUser();
    state = const SignedOut();
  }

  void _rememberUser(AppUser user) => unawaited(
    ref.read(sharedPreferencesProvider).setString(_cachedUserKey, jsonEncode(user.toJson())),
  );

  void _forgetUser() => unawaited(ref.read(sharedPreferencesProvider).remove(_cachedUserKey));

  AppUser? _cachedUser() {
    final raw = ref.read(sharedPreferencesProvider).getString(_cachedUserKey);
    if (raw == null) return null;
    try {
      return AppUser.fromJson(jsonDecode(raw) as Json);
    } on Object {
      return null;
    }
  }
}

/// The signed-in user, or null.
final currentUserProvider = Provider<AppUser?>((ref) {
  final auth = ref.watch(authControllerProvider);
  return auth is SignedIn ? auth.user : null;
});
