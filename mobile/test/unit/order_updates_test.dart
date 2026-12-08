import 'package:flutter_test/flutter_test.dart';
import 'package:quickbite/core/storage/token_store.dart';
import 'package:quickbite/features/orders/data/order_updates.dart';

void main() {
  test('does not open a socket when disposed while the token is still being read', () async {
    final updates = OrderUpdates(MemoryTokenStore(const AuthTokens(accessToken: 'a', refreshToken: 'r')));
    final connecting = updates.connect();
    updates.dispose();
    await connecting;
    expect(updates.hasSocket, isFalse);
  });

  test('stays offline without a session', () async {
    final updates = OrderUpdates(MemoryTokenStore());
    await updates.connect();
    expect(updates.hasSocket, isFalse);
    updates.dispose();
  });
}
