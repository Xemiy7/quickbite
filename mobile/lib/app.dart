import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/motion/motion.dart';
import 'core/providers.dart';
import 'core/routing/router.dart';
import 'core/theme/app_theme.dart';

class QuickBiteApp extends ConsumerWidget {
  const QuickBiteApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final reduceMotion = ref.watch(reduceMotionProvider);
    return MaterialApp.router(
      title: 'QuickBite',
      debugShowCheckedModeBanner: false,
      theme: buildQuickBiteTheme(),
      routerConfig: router,
      builder: (context, child) => MotionScope(userPrefersReduced: reduceMotion, child: child!),
    );
  }
}
