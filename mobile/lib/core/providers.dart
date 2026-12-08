import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'networking/api_client.dart';
import 'storage/preferences.dart';
import 'storage/token_store.dart';

/// Overridden in main() (and in tests) with an initialised instance.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider must be overridden'),
);

final preferencesProvider = Provider<AppPreferences>(
  (ref) => AppPreferences(ref.watch(sharedPreferencesProvider)),
);

final tokenStoreProvider = Provider<TokenStore>((ref) => SecureTokenStore());

final apiClientProvider = Provider<ApiClient>(
  (ref) => ApiClient(tokens: ref.watch(tokenStoreProvider)),
);

/// The user's in-app "Reduce motion" preference (the OS setting is honoured separately).
final reduceMotionProvider = NotifierProvider<ReduceMotionController, bool>(
  ReduceMotionController.new,
);

class ReduceMotionController extends Notifier<bool> {
  @override
  bool build() => ref.watch(preferencesProvider).reduceMotion;

  Future<void> set(bool value) async {
    state = value;
    await ref.read(preferencesProvider).setReduceMotion(value);
  }
}
