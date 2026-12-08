import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Small, non-sensitive local settings. Tokens never live here (see TokenStore).
class AppPreferences {
  AppPreferences(this._prefs);

  final SharedPreferences _prefs;

  static const _onboarding = 'qb.onboardingSeen';
  static const _recent = 'qb.recentSearches';
  static const _reduceMotion = 'qb.reduceMotion';
  static const _cart = 'qb.cart.v1';
  static const maxRecentSearches = 8;

  bool get onboardingSeen => _prefs.getBool(_onboarding) ?? false;
  Future<void> setOnboardingSeen() => _prefs.setBool(_onboarding, true);

  bool get reduceMotion => _prefs.getBool(_reduceMotion) ?? false;
  Future<void> setReduceMotion(bool value) => _prefs.setBool(_reduceMotion, value);

  List<String> get recentSearches => _prefs.getStringList(_recent) ?? const [];

  Future<List<String>> addRecentSearch(String query) async {
    final q = query.trim();
    if (q.isEmpty) return recentSearches;
    final next = [
      q,
      ...recentSearches.where((s) => s.toLowerCase() != q.toLowerCase()),
    ].take(maxRecentSearches).toList();
    await _prefs.setStringList(_recent, next);
    return next;
  }

  Future<void> clearRecentSearches() => _prefs.remove(_recent);

  /// The cart survives restarts for guests and signed-in customers alike.
  Map<String, dynamic>? readCart() {
    final raw = _prefs.getString(_cart);
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } on FormatException {
      return null;
    }
  }

  Future<void> writeCart(Map<String, dynamic>? cart) =>
      cart == null ? _prefs.remove(_cart) : _prefs.setString(_cart, jsonEncode(cart));
}
