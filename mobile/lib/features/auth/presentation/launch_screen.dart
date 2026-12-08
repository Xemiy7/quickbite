import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/motion/motion.dart';
import '../../../core/routing/router.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/brand_mark.dart';

/// Compact brand reveal. It plays while the saved session is restored, so it adds no waiting:
/// the router moves on as soon as both are done (instantly with reduced motion).
class LaunchScreen extends ConsumerStatefulWidget {
  const LaunchScreen({super.key});

  @override
  ConsumerState<LaunchScreen> createState() => _LaunchScreenState();
}

class _LaunchScreenState extends ConsumerState<LaunchScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: QbDurations.launch,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (context.reduceMotion) {
      _controller.value = 1;
      scheduleMicrotask(_finish);
    } else {
      unawaited(_controller.forward().then((_) => _finish()));
    }
  }

  void _finish() {
    if (mounted) ref.read(launchCompleteProvider.notifier).complete();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mark = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0, 0.6, curve: Curves.easeOutBack),
    );
    final word = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.3, 1, curve: QbCurves.emphasized),
    );
    return Scaffold(
      backgroundColor: QbColors.cream,
      body: Center(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Transform.scale(
                scale: 0.6 + 0.4 * mark.value,
                child: Opacity(
                  opacity: mark.value.clamp(0, 1),
                  child: const QbLogoMark(size: 84),
                ),
              ),
              const SizedBox(height: QbSpace.lg),
              Opacity(
                opacity: word.value,
                child: Transform.translate(
                  offset: Offset(0, 10 * (1 - word.value)),
                  child: Text.rich(
                    const TextSpan(
                      children: [
                        TextSpan(
                          text: 'Quick',
                          style: TextStyle(color: QbColors.charcoal),
                        ),
                        TextSpan(
                          text: 'Bite',
                          style: TextStyle(color: QbColors.tangerineDeep),
                        ),
                      ],
                    ),
                    style: Theme.of(context).textTheme.headlineMedium,
                    semanticsLabel: 'QuickBite',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
