import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/networking/api_exception.dart';
import '../../../core/providers.dart';
import '../../auth/application/auth_controller.dart';
import '../data/favourites_repository.dart';

final favouritesRepositoryProvider = Provider<FavouritesRepository>(
  (ref) => FavouritesRepository(ref.watch(apiClientProvider)),
);

/// The saved restaurants and dishes, for the Favourites tab.
final favouritesListProvider = FutureProvider.autoDispose<Favourites>((ref) {
  ref.watch(favouriteIdsProvider); // refresh when hearts change elsewhere
  return ref.watch(favouritesRepositoryProvider).list();
});

final favouriteIdsProvider = NotifierProvider<FavouriteIdsController, Set<FavouriteKey>>(
  FavouriteIdsController.new,
);

/// Heart state across the app. Toggles are optimistic and roll back if the server refuses.
class FavouriteIdsController extends Notifier<Set<FavouriteKey>> {
  @override
  Set<FavouriteKey> build() {
    final user = ref.watch(currentUserProvider);
    if (user != null) unawaited(_load());
    return const {};
  }

  Future<void> _load() async {
    try {
      state = await ref.read(favouritesRepositoryProvider).ids();
    } on ApiException {
      // Hearts simply show as unsaved until the next refresh.
    }
  }

  bool contains(FavouriteKey key) => state.contains(key);

  /// Returns null on success, or a message to show when the change could not be saved.
  Future<String?> toggle(FavouriteKey key) async {
    final saved = state.contains(key);
    state = saved ? ({...state}..remove(key)) : {...state, key};
    try {
      final repo = ref.read(favouritesRepositoryProvider);
      saved ? await repo.remove(key) : await repo.add(key);
      return null;
    } on ApiException catch (e) {
      state = saved ? {...state, key} : ({...state}..remove(key));
      return e.message;
    }
  }
}
