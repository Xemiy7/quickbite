import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/layout/adaptive.dart';
import '../../../core/motion/motion_widgets.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/state_views.dart';
import '../../catalog/presentation/widgets/catalog_cards.dart';
import '../application/favourites_controller.dart';

class FavouritesScreen extends ConsumerWidget {
  const FavouritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favourites = ref.watch(favouritesListProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Saved')),
      body: RefreshIndicator(
        color: QbColors.tangerineDeep,
        onRefresh: () => ref.refresh(favouritesListProvider.future),
        child: favourites.when(
          skipLoadingOnRefresh: true,
          skipLoadingOnReload: true,
          loading: () => const ListSkeleton(count: 2),
          error: (e, _) => ListView(
            children: [
              ErrorView(
                error: e,
                onRetry: () => ref.invalidate(favouritesListProvider),
              ),
            ],
          ),
          data: (f) => f.isEmpty
              ? ListView(
                  children: [
                    EmptyView(
                      icon: Icons.favorite_border_rounded,
                      title: 'Nothing saved yet',
                      message: 'Tap the heart on a restaurant or dish to keep it here.',
                      action: FilledButton(
                        onPressed: () => context.go('/discover'),
                        child: const Text('Explore'),
                      ),
                    ),
                  ],
                )
              : ListView(
                  padding: context.centered(
                    const EdgeInsets.fromLTRB(
                      QbSpace.page,
                      QbSpace.sm,
                      QbSpace.page,
                      QbSpace.xxxl,
                    ),
                  ),
                  children: [
                    if (f.restaurants.isNotEmpty) ...[
                      const SectionHeader(title: 'Restaurants'),
                      const SizedBox(height: QbSpace.md),
                      for (final (i, r) in f.restaurants.indexed) ...[
                        StaggeredEntrance(
                          index: i,
                          child: RestaurantCardView(restaurant: r),
                        ),
                        const SizedBox(height: QbSpace.lg),
                      ],
                    ],
                    if (f.dishes.isNotEmpty) ...[
                      const SectionHeader(title: 'Dishes'),
                      for (final (i, d) in f.dishes.indexed)
                        StaggeredEntrance(
                          index: i,
                          child: DishRow(dish: d, heroPrefix: 'saved'),
                        ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}
