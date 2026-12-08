import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quickbite/core/networking/api_exception.dart';
import 'package:quickbite/features/catalog/data/catalog_models.dart';
import 'package:quickbite/features/catalog/presentation/discover_screen.dart';
import 'package:quickbite/features/catalog/presentation/widgets/catalog_cards.dart';

import '../support/fixtures.dart';
import '../support/harness.dart';

/// The vertical page scroller (the dish rails and chip row scroll sideways inside it).
final _page = find.byType(Scrollable).first;

Finder _card(String id) => find.byWidgetPredicate((w) => w is RestaurantCardView && w.restaurant.id == id);

void main() {
  testWidgets('shows a loading skeleton, then the feed', (tester) async {
    final catalog = FakeCatalogRepository()..homeGate = Completer<HomeFeed>();
    final app = TestApp(catalog: catalog);
    await app.pump(tester, const DiscoverScreen());

    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    expect(find.text('Popular right now'), findsNothing);

    catalog.homeGate!.complete(homeFeed());
    await tester.pumpAndSettle();

    expect(find.text('10% off your order'), findsOneWidget);
    expect(find.text('Code WELCOME10'), findsOneWidget);
    expect(find.text('Popular right now'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Ember & Salt'), 300, scrollable: _page);
    expect(find.text("Mama Tolu's Kitchen"), findsWidgets);
  });

  testWidgets('filters restaurants by cuisine', (tester) async {
    final app = TestApp();
    await app.pump(tester, const DiscoverScreen());
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Grill'), 300, scrollable: _page);
    await tester.tap(find.text('Grill'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Ember & Salt'), 300, scrollable: _page);
    expect(_card('r2'), findsOneWidget);
    expect(_card('r1'), findsNothing); // Nigerian, filtered out (it can still appear in the dish rails)
  });

  testWidgets('shows an error with a working retry', (tester) async {
    final catalog = FakeCatalogRepository(homeError: ApiException.network);
    final app = TestApp(catalog: catalog);
    await app.pump(tester, const DiscoverScreen());
    await tester.pumpAndSettle();

    expect(find.text(ApiException.network.message), findsOneWidget);
    catalog.homeError = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(catalog.homeCalls, 2);
    expect(find.text('Popular right now'), findsOneWidget);
  });
}
