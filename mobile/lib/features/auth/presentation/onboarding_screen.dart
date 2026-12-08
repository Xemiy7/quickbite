import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/motion/motion.dart';
import '../../../core/motion/motion_widgets.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/brand_mark.dart';

class _Slide {
  const _Slide(this.icon, this.title, this.body);

  final IconData icon;
  final String title;
  final String body;
}

const _slides = [
  _Slide(
    Icons.ramen_dining_rounded,
    'Find something delicious',
    'Browse Lagos kitchens by cuisine, or search for the exact dish you are craving.',
  ),
  _Slide(
    Icons.tune_rounded,
    'Make it yours',
    'Choose sizes, sides and extras. Prices update as you go, and the final total is checked before you pay.',
  ),
  _Slide(
    Icons.delivery_dining_rounded,
    'Follow every step',
    'See your order move from the kitchen to your door, with a timestamp at each stage.',
  ),
];

/// Three short slides. Skippable at any time; nothing is collected here.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pages = PageController();
  int _index = 0;

  Future<void> _done(String to) async {
    await ref.read(preferencesProvider).setOnboardingSeen();
    if (mounted) context.go(to);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final last = _index == _slides.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                QbSpace.page,
                QbSpace.md,
                QbSpace.sm,
                0,
              ),
              child: Row(
                children: [
                  const QbWordmark(markSize: 30, fontSize: 20),
                  const Spacer(),
                  TextButton(
                    onPressed: () => _done('/discover'),
                    child: const Text('Skip'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: _slides.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) {
                  final slide = _slides[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: QbSpace.xxxl,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        FadeSlideIn(
                          key: ValueKey(i),
                          child: Container(
                            width: 168,
                            height: 168,
                            decoration: const BoxDecoration(
                              gradient: QbColors.brandGradient,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              slide.icon,
                              size: 76,
                              color: QbColors.charcoal,
                            ),
                          ),
                        ),
                        const SizedBox(height: QbSpace.xxxl),
                        Semantics(
                          header: true,
                          child: Text(
                            slide.title,
                            style: text.headlineMedium,
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(height: QbSpace.md),
                        Text(
                          slide.body,
                          style: text.bodyLarge?.copyWith(
                            color: QbColors.muted,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _slides.length; i++)
                  AnimatedContainer(
                    duration: context.motion(QbDurations.standard),
                    curve: QbCurves.standard,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _index ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _index ? QbColors.tangerine : QbColors.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(QbSpace.page),
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: last
                          ? () => _done('/discover')
                          : () => unawaited(
                              _pages.nextPage(
                                duration: context.motion(
                                  QbDurations.emphasized,
                                ),
                                curve: QbCurves.emphasized,
                              ),
                            ),
                      child: Text(last ? 'Start exploring' : 'Next'),
                    ),
                  ),
                  const SizedBox(height: QbSpace.sm),
                  TextButton(
                    onPressed: () => _done('/sign-in'),
                    child: const Text('I already have an account'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
