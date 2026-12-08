import 'package:flutter_test/flutter_test.dart';
import 'package:quickbite/core/format/money.dart';
import 'package:quickbite/features/catalog/presentation/dish_screen.dart';

import '../support/fixtures.dart';

void main() {
  group('money', () {
    test('parses wire amounts into exact kobo', () {
      expect(parseMoney('8762.50'), 876250);
      expect(parseMoney('4500'), 450000);
      expect(parseMoney('0.05'), 5);
    });

    test('round-trips kobo to the wire format', () {
      expect(toWireMoney(876250), '8762.50');
      expect(toWireMoney(450000), '4500.00');
    });

    test('formats naira with grouping and only shows kobo when present', () {
      expect(formatNaira(450000), '₦4,500');
      expect(formatNaira(876250), '₦8,762.50');
    });
  });

  group('DishSelection', () {
    test('does not preselect a paid required choice that has no default', () {
      final s = DishSelection(jollofDetail().optionGroups);
      expect(s.chosen, isEmpty);
      expect(s.firstIncomplete?.name, 'Protein');
      expect(s.unitPrice(jollof.price), 450000);
    });

    test('adds option prices to the unit price and builds the label', () {
      final s = DishSelection(jollofDetail().optionGroups);
      s
        ..toggle(proteinGroup, proteinGroup.choices[0]) // Chicken +1500
        ..toggle(extrasGroup, extrasGroup.choices[0]); // Dodo +800
      expect(s.firstIncomplete, isNull);
      expect(s.unitPrice(jollof.price), 450000 + 150000 + 80000);
      expect(s.label, 'Chicken, Dodo');
    });

    test(
      'single choice replaces; required single choice cannot be cleared',
      () {
        final s = DishSelection(jollofDetail().optionGroups);
        s
          ..toggle(proteinGroup, proteinGroup.choices[0])
          ..toggle(proteinGroup, proteinGroup.choices[1])
          ..toggle(proteinGroup, proteinGroup.choices[1]);
        expect(s.chosen.map((c) => c.name), ['Turkey']);
      },
    );

    test('respects the maximum and ignores unavailable choices', () {
      final s = DishSelection(jollofDetail().optionGroups);
      final dodo = extrasGroup.choices[0];
      final egg = extrasGroup.choices[1];
      final slaw = extrasGroup.choices[2];
      final plantain = extrasGroup.choices[3];
      s
        ..toggle(extrasGroup, egg)
        ..toggle(extrasGroup, dodo)
        ..toggle(extrasGroup, slaw)
        ..toggle(extrasGroup, plantain);
      expect(s.chosen.map((c) => c.name), ['Dodo', 'Coleslaw']);
      expect(s.canAdd(extrasGroup), isFalse);
    });
  });
}
