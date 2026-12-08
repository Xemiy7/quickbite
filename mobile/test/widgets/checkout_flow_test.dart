import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quickbite/features/auth/application/auth_controller.dart';
import 'package:quickbite/features/auth/presentation/auth_screens.dart';
import 'package:quickbite/features/cart/application/cart_controller.dart';
import 'package:quickbite/features/cart/presentation/cart_screen.dart';

import '../support/harness.dart';

void main() {
  // Regression: sign-in pushed over the cart used to leave the customer on the sign-in form.
  testWidgets('a signed-out customer signs in from the cart and lands on checkout', (tester) async {
    final router = GoRouter(
      initialLocation: '/cart',
      routes: [
        GoRoute(path: '/cart', builder: (_, _) => const CartScreen()),
        GoRoute(
          path: '/sign-in',
          builder: (_, s) => SignInScreen(from: s.uri.queryParameters['from']),
        ),
        GoRoute(
          path: '/checkout',
          builder: (_, _) => const Scaffold(body: Text('Checkout page')),
        ),
      ],
    );
    addTearDown(router.dispose);
    final app = TestApp();
    await app.pump(tester, null, router: router);
    await tester.pumpAndSettle();
    expect(app.container.read(authControllerProvider), isA<SignedOut>());

    app.container
        .read(cartControllerProvider.notifier)
        .add(
          const NewCartLine(
            restaurantId: 'r1',
            restaurantName: "Mama Tolu's Kitchen",
            menuItemId: 'm1',
            name: 'Jollof Rice',
            imageUrl: '',
            quantity: 1,
            choiceIds: [],
            optionsLabel: '',
            unitPrice: 450000,
          ),
        );
    await tester.pumpAndSettle(const Duration(milliseconds: 400));

    await tester.tap(find.text('Go to checkout'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'demo@quickbite.test');
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'Correct-horse-1');
    await tester.tap(find.text('Sign in').last);
    await tester.pumpAndSettle();

    expect(find.text('Checkout page'), findsOneWidget);
    expect(app.container.read(authControllerProvider), isA<SignedIn>());

    // Back from checkout returns to the cart, not to the sign-in form.
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('Your cart'), findsOneWidget);
  });
}
