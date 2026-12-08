import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quickbite/core/motion/motion.dart';
import 'package:quickbite/core/motion/motion_widgets.dart';

import '../support/harness.dart';

double _opacityOf(WidgetTester tester, Finder child) {
  final opacities = tester.widgetList<Opacity>(
    find.ancestor(of: child, matching: find.byType(Opacity)),
  );
  final fades = tester.widgetList<FadeTransition>(
    find.ancestor(of: child, matching: find.byType(FadeTransition)),
  );
  var value = 1.0;
  for (final o in opacities) {
    value *= o.opacity;
  }
  for (final f in fades) {
    value *= f.opacity.value;
  }
  return value;
}

void main() {
  testWidgets('entrances animate in when motion is allowed', (tester) async {
    await TestApp().pump(
      tester,
      const FadeSlideIn(child: Text('Hello')),
      reduceMotion: false,
    );
    expect(_opacityOf(tester, find.text('Hello')), lessThan(1));
    await tester.pumpAndSettle();
    expect(_opacityOf(tester, find.text('Hello')), 1);
  });

  testWidgets('with reduced motion, content appears immediately', (
    tester,
  ) async {
    await TestApp().pump(tester, const FadeSlideIn(child: Text('Hello')));
    expect(_opacityOf(tester, find.text('Hello')), 1);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('shimmer stands still with reduced motion', (tester) async {
    await TestApp().pump(tester, const Shimmer(child: SkeletonBox(width: 100)));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the system "remove animations" setting also reduces motion', (
    tester,
  ) async {
    late bool reduced;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MotionScope(
          userPrefersReduced: false,
          child: Builder(
            builder: (context) {
              reduced = context.reduceMotion;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    expect(reduced, isTrue);
    expect(QbDurations.emphasized, greaterThan(Duration.zero));
  });
}
