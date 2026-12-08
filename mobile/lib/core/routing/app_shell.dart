import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../layout/adaptive.dart';
import '../motion/motion.dart';
import '../theme/tokens.dart';
import '../widgets/brand_mark.dart';

/// Navigation for the five core destinations, adapted to the window:
/// - phones: a bottom navigation bar;
/// - tablets and small desktop windows: a navigation rail;
/// - large windows: an extended rail with labels and the brand mark.
///
/// The selected icon gets a small lift and the Material 3 indicator glides between items.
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

  static const _railWidth = 88.0;
  static const _extendedRailWidth = 232.0;

  void _select(int i) => shell.goBranch(i, initialLocation: i == shell.currentIndex);

  Widget _selectedIcon(int i, IconData icon) => _Lift(selected: i == shell.currentIndex, child: Icon(icon));

  @override
  Widget build(BuildContext context) {
    final windowClass = context.windowClass;
    if (windowClass == WindowClass.compact) {
      return Scaffold(
        body: shell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: shell.currentIndex,
          animationDuration: context.motion(QbDurations.standard),
          onDestinationSelected: _select,
          destinations: [
            for (final (i, item) in _items.indexed)
              NavigationDestination(
                icon: Icon(item.$1),
                selectedIcon: _selectedIcon(i, item.$2),
                label: item.$3,
              ),
          ],
        ),
      );
    }

    final extended = windowClass == WindowClass.expanded;
    final railWidth = extended ? _extendedRailWidth : _railWidth;
    final media = MediaQuery.of(context);
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: shell.currentIndex,
            onDestinationSelected: _select,
            extended: extended,
            minWidth: _railWidth,
            minExtendedWidth: _extendedRailWidth,
            labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
            groupAlignment: -0.85,
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: QbSpace.lg),
              child: extended
                  ? const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        QbLogoMark(size: 36),
                        SizedBox(width: QbSpace.md),
                        Text('QuickBite', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                      ],
                    )
                  : const QbLogoMark(size: 36),
            ),
            destinations: [
              for (final (i, item) in _items.indexed)
                NavigationRailDestination(
                  icon: Icon(item.$1),
                  selectedIcon: _selectedIcon(i, item.$2),
                  label: Text(item.$3),
                ),
            ],
          ),
          const VerticalDivider(width: 1, thickness: 1, color: QbColors.border),
          // Screens size their content from MediaQuery, so they see the space beside the rail.
          Expanded(
            child: MediaQuery(
              data: media.copyWith(size: Size(media.size.width - railWidth - 1, media.size.height)),
              child: shell,
            ),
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
