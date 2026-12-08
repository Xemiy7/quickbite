import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quickbite/core/networking/api_exception.dart';
import 'package:quickbite/features/cart/application/cart_controller.dart';
import 'package:quickbite/features/cart/presentation/cart_screen.dart';
import 'package:quickbite/features/catalog/presentation/dish_screen.dart';

import '../support/fixtures.dart';
import '../support/harness.dart';

NewCartLine _jollofLine({int quantity = 1}) => NewCartLine(
  restaurantId: 'r1',
  restaurantName: "Mama Tolu's Kitchen",
  menuItemId: 'm1',
  name: 'Jollof Rice',
  imageUrl: '',
  quantity: quantity,
  choiceIds: const ['c-chicken'],
  optionsLabel: 'Chicken',
  unitPrice: 600000,
);

void main() {
  group('item customisation', () {
    testWidgets(
      'requires the protein choice, then adds the priced line to the cart',
      (tester) async {
        final catalog = FakeCatalogRepository()..items['m1'] = jollofDetail();
        final app = TestApp(catalog: catalog);
        await app.pump(tester, const DishScreen(id: 'm1', heroPrefix: 'test'));
        await tester.pumpAndSettle();

        expect(
          find.text('₦4,500'),
          findsWidgets,
        ); // base price on the Add button

        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();
        expect(find.text('Choose protein to continue.'), findsOneWidget);
        expect(app.container.read(cartControllerProvider).isEmpty, isTrue);

        await tester.tap(find.text('Chicken'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text('Dodo'), 200, scrollable: find.byType(Scrollable).first);
        await tester.tap(find.text('Dodo'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Increase quantity of Jollof Rice'));
        await tester.pumpAndSettle();

        // (4500 + 1500 + 800) × 2
        expect(find.text('₦13,600'), findsOneWidget);

        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();

        final cart = app.container.read(cartControllerProvider);
        expect(cart.itemCount, 2);
        expect(cart.local.lines.single.optionsLabel, 'Chicken, Dodo');
        expect(cart.local.lines.single.unitPrice, 680000);
      },
    );

    testWidgets(
      'unavailable extras cannot be chosen and sold-out dishes cannot be added',
      (tester) async {
        final catalog = FakeCatalogRepository()..items['m1'] = jollofDetail(orderable: false);
        final app = TestApp(catalog: catalog);
        await app.pump(tester, const DishScreen(id: 'm1', heroPrefix: 'test'));
        await tester.pumpAndSettle();

        expect(find.text('Unavailable'), findsWidgets);
        final add = tester.widget<FilledButton>(
          find.ancestor(
            of: find.text('Unavailable').last,
            matching: find.byType(FilledButton),
          ),
        );
        expect(add.onPressed, isNull);
      },
    );

    testWidgets('asks before replacing a cart from another restaurant', (
      tester,
    ) async {
      final catalog = FakeCatalogRepository()..items['m1'] = jollofDetail();
      final app = TestApp(catalog: catalog);
      await app.pump(tester, const DishScreen(id: 'm1', heroPrefix: 'test'));
      await tester.pumpAndSettle();
      app.container
          .read(cartControllerProvider.notifier)
          .add(
            const NewCartLine(
              restaurantId: 'r2',
              restaurantName: 'Ember & Salt',
              menuItemId: 'm9',
              name: 'Smash Burger',
              imageUrl: '',
              quantity: 1,
              choiceIds: [],
              optionsLabel: '',
              unitPrice: 650000,
            ),
          );

      await tester.tap(find.text('Chicken'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      expect(find.text('Start a new cart?'), findsOneWidget);
      await tester.tap(find.text('Keep current cart'));
      await tester.pumpAndSettle();
      expect(
        app.container.read(cartControllerProvider).local.restaurantName,
        'Ember & Salt',
      );
    });
  });

  group('cart', () {
    testWidgets('shows an empty state', (tester) async {
      final app = TestApp();
      await app.pump(tester, const CartScreen());
      expect(find.text('Your cart is empty'), findsOneWidget);
      expect(find.text('Browse restaurants'), findsOneWidget);
    });

    testWidgets(
      'quantity changes update the line and the server-priced total',
      (tester) async {
        final app = TestApp();
        await app.pump(tester, const CartScreen());
        app.container.read(cartControllerProvider.notifier).add(_jollofLine());
        await tester.pumpAndSettle(const Duration(milliseconds: 400));

        expect(find.text('Jollof Rice'), findsOneWidget);
        expect(find.text('₦6,000'), findsWidgets);

        await tester.tap(find.byTooltip('Increase quantity of Jollof Rice'));
        await tester.pumpAndSettle(const Duration(milliseconds: 400));

        expect(app.container.read(cartControllerProvider).itemCount, 2);
        expect(find.text('₦12,000'), findsWidgets);
        final checkout = tester.widget<FilledButton>(
          find.ancestor(
            of: find.text('Go to checkout'),
            matching: find.byType(FilledButton),
          ),
        );
        expect(checkout.onPressed, isNotNull);

        await tester.tap(find.byTooltip('Decrease quantity of Jollof Rice'));
        await tester.pumpAndSettle(const Duration(milliseconds: 400));
        await tester.tap(find.byTooltip('Remove Jollof Rice'));
        await tester.pumpAndSettle(const Duration(milliseconds: 400));
        expect(find.text('Your cart is empty'), findsOneWidget);
      },
    );

    testWidgets(
      'checkout is blocked and a retry is offered when pricing fails',
      (tester) async {
        final cartRepo = FakeCartRepository()..error = ApiException.network;
        final app = TestApp(cart: cartRepo);
        await app.pump(tester, const CartScreen());
        app.container.read(cartControllerProvider.notifier).add(_jollofLine());
        await tester.pumpAndSettle(const Duration(milliseconds: 400));

        expect(find.text(ApiException.network.message), findsOneWidget);
        final checkout = tester.widget<FilledButton>(
          find.ancestor(
            of: find.text('Go to checkout'),
            matching: find.byType(FilledButton),
          ),
        );
        expect(checkout.onPressed, isNull);

        cartRepo.error = null;
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle(const Duration(milliseconds: 400));
        expect(find.text(ApiException.network.message), findsNothing);
        expect(app.container.read(cartControllerProvider).canCheckout, isTrue);
      },
    );
  });
}
