import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/motion.dart';

/// Bottom navigation for the five core destinations. The selected icon gets a small lift and the
/// Material 3 indicator glides between items.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const _items = [
    (Icons.explore_outlined, Icons.explore_rounded, 'Discover'),
    (Icons.search_rounded, Icons.search_rounded, 'Search'),
    (Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Orders'),
    (Icons.favorite_border_rounded, Icons.favorite_rounded, 'Saved'),
    (Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        animationDuration: context.motion(QbDurations.standard),
        onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        destinations: [
          for (final (i, item) in _items.indexed)
            NavigationDestination(
              icon: Icon(item.$1),
              selectedIcon: _Lift(
                selected: i == shell.currentIndex,
                child: Icon(item.$2),
              ),
              label: item.$3,
            ),
        ],
      ),
    );
  }
}

class _Lift extends StatelessWidget {
  const _Lift({required this.selected, required this.child});

  final bool selected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.8, end: selected ? 1 : 0.8),
      duration: context.motion(QbDurations.standard),
      curve: Curves.easeOutBack,
      builder: (context, v, child) => Transform.scale(scale: v.clamp(0.8, 1.2), child: child),
      child: child,
    );
  }
}
