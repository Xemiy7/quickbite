import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quickbite/core/layout/adaptive.dart';
import 'package:quickbite/core/routing/app_shell.dart';
import 'package:quickbite/features/catalog/presentation/discover_screen.dart';
import 'package:quickbite/features/catalog/presentation/widgets/catalog_cards.dart';

import '../support/harness.dart';

const _phone = Size(420, 900);
const _tablet = Size(800, 1100);
const _desktop = Size(1440, 900);

/// A shell with five simple branches, so the navigation chrome can be checked on its own.
GoRouter _shellRouter() => GoRouter(
  initialLocation: '/b0',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (_, _, shell) => AppShell(shell: shell),
      branches: [
        for (var i = 0; i < 5; i++)
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/b$i',
                builder: (context, _) => Text('Branch $i at ${MediaQuery.sizeOf(context).width.round()}'),
              ),
            ],
          ),
      ],
    ),
  ],
);

void main() {
  group('navigation adapts to the window', () {
    testWidgets('phones get a bottom navigation bar', (tester) async {
      final router = _shellRouter();
      addTearDown(router.dispose);
      await TestApp().pump(tester, null, router: router, size: _phone);
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
    });

    testWidgets('tablets get a labelled rail, and screens see the space beside it', (tester) async {
      final router = _shellRouter();
      addTearDown(router.dispose);
      await TestApp().pump(tester, null, router: router, size: _tablet);
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsNothing);
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.extended, isFalse);
      expect(rail.labelType, NavigationRailLabelType.all);
      // 800 - 88 (rail) - 1 (divider)
      expect(find.text('Branch 0 at 711'), findsOneWidget);

      await tester.tap(find.text('Orders'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Branch 2'), findsOneWidget);
    });

    testWidgets('desktop windows get an extended rail with the brand', (tester) async {
      final router = _shellRouter();
      addTearDown(router.dispose);
      await TestApp().pump(tester, null, router: router, size: _desktop);
      await tester.pumpAndSettle();

      expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).extended, isTrue);
      expect(find.text('QuickBite'), findsOneWidget);
    });
  });

  group('content layout', () {
    testWidgets('restaurants form a grid on a desktop window and a list on a phone', (tester) async {
      Future<List<double>> cardLefts(Size size) async {
        await TestApp().pump(tester, const DiscoverScreen(), size: size);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byType(RestaurantCardView).first,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        return [
          for (final e in find.byType(RestaurantCardView).evaluate()) tester.getTopLeft(find.byWidget(e.widget)).dx,
        ];
      }

      final phone = await cardLefts(_phone);
      expect(phone.toSet(), hasLength(1), reason: 'one column on a phone');

      final desktop = await cardLefts(_desktop);
      expect(desktop.toSet().length, greaterThan(1), reason: 'side-by-side cards on a desktop window');
      // The content is centred: the first column starts well inside the window.
      expect(desktop.reduce((a, b) => a < b ? a : b), greaterThan(100));
    });

    testWidgets('ResponsiveGrid fills rows left to right and pads the last row', (tester) async {
      await TestApp().pump(
        tester,
        Scaffold(
          body: SizedBox(
            width: 300,
            child: ResponsiveGrid(
              columns: 3,
              spacing: 0,
              children: [for (var i = 0; i < 4; i++) SizedBox(height: 20, child: Text('cell $i'))],
            ),
          ),
        ),
      );
      expect(find.byType(Row), findsNWidgets(2));
      expect(tester.getTopLeft(find.text('cell 3')).dx, tester.getTopLeft(find.text('cell 0')).dx);
      expect(tester.getTopLeft(find.text('cell 2')).dx, greaterThan(tester.getTopLeft(find.text('cell 1')).dx));
    });

    testWidgets('padding centres content and grids add columns only on wide windows', (tester) async {
      late EdgeInsets padding;
      late int columns;
      final probe = Builder(
        builder: (context) {
          padding = context.centered(const EdgeInsets.all(20));
          columns = context.gridColumns;
          return const SizedBox();
        },
      );
      await TestApp().pump(tester, probe, size: _phone);
      expect(padding, const EdgeInsets.all(20));
      expect(columns, 1);

      await TestApp().pump(tester, probe, size: _desktop);
      expect(padding.left, (1440 - QbLayout.readable) / 2 + 20);
      expect(padding.left, padding.right);
      expect(columns, 3); // 1180 px browsing width / 340 px columns
    });
  });
}
