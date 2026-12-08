import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/layout/adaptive.dart';
import '../../../core/motion/motion_widgets.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/brand_mark.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/gliding_chips.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/application/auth_controller.dart';
import '../../cart/presentation/cart_button.dart';
import '../application/catalog_providers.dart';
import '../data/catalog_models.dart';
import 'widgets/catalog_cards.dart';

/// Home: greeting, search entry, the current offer, cuisine filter, dish rails and restaurants.
class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key});

  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  /// Selected cuisine slug; null means all.
  String? _cuisine;

  Future<void> _refresh() async {
    ref
      ..invalidate(homeFeedProvider)
      ..invalidate(restaurantsProvider(_cuisine));
    await Future.wait([
      ref.read(homeFeedProvider.future),
      ref.read(restaurantsProvider(_cuisine).future),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(homeFeedProvider);
    final user = ref.watch(currentUserProvider);
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: QbColors.tangerineDeep,
          onRefresh: _refresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverCentered(
                maxWidth: QbLayout.browse,
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        QbSpace.page,
                        QbSpace.md,
                        QbSpace.sm,
                        0,
                      ),
                      child: Row(
                        children: [
                          // On wider windows the navigation rail already carries the brand.
                          if (context.windowClass == WindowClass.compact) ...[
                            const QbLogoMark(size: 36),
                            const SizedBox(width: QbSpace.md),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user == null ? 'Hello there' : 'Hello, ${user.firstName}',
                                  style: text.titleMedium,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.place_outlined,
                                      size: 14,
                                      color: QbColors.muted,
                                    ),
                                    const SizedBox(width: 2),
                                    Flexible(
                                      child: Text(
                                        'Delivering across Lagos',
                                        style: text.bodySmall?.copyWith(color: QbColors.muted),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const CartButton(),
                        ],
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        QbSpace.page,
                        QbSpace.lg,
                        QbSpace.page,
                        0,
                      ),
                      child: _SearchEntry(onTap: () => context.go('/search')),
                    ),
                  ),
                  ...feed.when(
                    skipLoadingOnRefresh: true,
                    loading: () => const [
                      SliverToBoxAdapter(child: _FeedSkeleton()),
                    ],
                    error: (e, _) => [
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: ErrorView(
                          error: e,
                          onRetry: () => ref.invalidate(homeFeedProvider),
                        ),
                      ),
                    ],
                    data: (home) => [
                      if (home.offer != null)
                        SliverToBoxAdapter(
                          child: StaggeredEntrance(
                            index: 0,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                QbSpace.page,
                                QbSpace.xl,
                                QbSpace.page,
                                0,
                              ),
                              child: _OfferBanner(offer: home.offer!),
                            ),
                          ),
                        ),
                      if (home.recentlyOrdered.isNotEmpty)
                        _rail(
                          context,
                          'Order again',
                          'From your recent orders',
                          home.recentlyOrdered,
                          'recent',
                          1,
                        ),
                      if (home.popular.isNotEmpty)
                        _rail(
                          context,
                          'Popular right now',
                          'Most ordered dishes this week',
                          home.popular,
                          'popular',
                          2,
                        ),
                      SliverToBoxAdapter(
                        child: StaggeredEntrance(
                          index: 3,
                          child: Padding(
                            padding: const EdgeInsets.only(top: QbSpace.xxl),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: QbSpace.page,
                                  ),
                                  child: SectionHeader(title: 'Restaurants'),
                                ),
                                const SizedBox(height: QbSpace.md),
                                GlidingChips(
                                  semanticsLabel: 'Filter by cuisine',
                                  labels: [
                                    'All',
                                    for (final c in home.cuisines) c.name,
                                  ],
                                  selected: _cuisine == null
                                      ? 0
                                      : 1 +
                                            home.cuisines.indexWhere(
                                              (c) => c.slug == _cuisine,
                                            ),
                                  onSelected: (i) => setState(
                                    () => _cuisine = i == 0 ? null : home.cuisines[i - 1].slug,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      _RestaurantList(cuisine: _cuisine),
                    ],
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: QbSpace.xxxl)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rail(
    BuildContext context,
    String title,
    String subtitle,
    List<MenuItemSummary> dishes,
    String hero,
    int index,
  ) {
    return SliverToBoxAdapter(
      child: StaggeredEntrance(
        index: index,
        child: Padding(
          padding: const EdgeInsets.only(top: QbSpace.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: QbSpace.page),
                child: SectionHeader(title: title, subtitle: subtitle),
              ),
              const SizedBox(height: QbSpace.md),
              SizedBox(
                height: 228,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: QbSpace.page),
                  itemCount: dishes.length,
                  separatorBuilder: (_, _) => const SizedBox(width: QbSpace.md),
                  itemBuilder: (context, i) => DishRailCard(dish: dishes[i], heroPrefix: hero),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchEntry extends StatelessWidget {
  const _SearchEntry({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Search restaurants and dishes',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: QbSpace.lg),
          decoration: BoxDecoration(
            color: QbColors.surface,
            borderRadius: BorderRadius.circular(QbRadius.md),
            border: Border.all(color: QbColors.border),
          ),
          child: Row(
            children: [
              const Icon(Icons.search_rounded, color: QbColors.muted),
              const SizedBox(width: QbSpace.md),
              Expanded(
                child: Text(
                  'Search jollof, suya, ramen…',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: QbColors.muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OfferBanner extends StatelessWidget {
  const _OfferBanner({required this.offer});

  final Offer offer;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(QbSpace.xl),
      decoration: BoxDecoration(
        gradient: QbColors.brandGradient,
        borderRadius: BorderRadius.circular(QbRadius.lg),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${offer.percentOff.round()}% off your order',
                  style: text.titleLarge,
                ),
                const SizedBox(height: QbSpace.xs),
                Text(
                  offer.description,
                  style: text.bodyMedium?.copyWith(
                    color: QbColors.charcoalSoft,
                  ),
                ),
                const SizedBox(height: QbSpace.md),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: QbSpace.md,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: QbColors.charcoal,
                    borderRadius: BorderRadius.circular(QbRadius.sm),
                  ),
                  child: Text(
                    'Code ${offer.code}',
                    style: text.labelLarge?.copyWith(
                      color: QbColors.cream,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: QbSpace.md),
          const Icon(
            Icons.local_offer_rounded,
            size: 56,
            color: QbColors.charcoal,
          ),
        ],
      ),
    );
  }
}

class _RestaurantList extends ConsumerWidget {
  const _RestaurantList({required this.cuisine});

  final String? cuisine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final restaurants = ref.watch(restaurantsProvider(cuisine));
    return restaurants.when(
      skipLoadingOnRefresh: true,
      loading: () => const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.only(top: QbSpace.lg),
          child: ListSkeleton(count: 2),
        ),
      ),
      error: (e, _) => SliverToBoxAdapter(
        child: ErrorView(
          error: e,
          compact: true,
          onRetry: () => ref.invalidate(restaurantsProvider(cuisine)),
        ),
      ),
      data: (page) => page.items.isEmpty
          ? const SliverToBoxAdapter(
              child: EmptyView(
                icon: Icons.storefront_outlined,
                title: 'No restaurants here yet',
                message: 'Try another cuisine, or see all restaurants.',
              ),
            )
          : SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                QbSpace.page,
                QbSpace.lg,
                QbSpace.page,
                0,
              ),
              // One column on phones; a grid of cards on tablets and desktop windows.
              sliver: SliverToBoxAdapter(
                child: ResponsiveGrid(
                  columns: context.gridColumns,
                  spacing: QbSpace.lg,
                  runSpacing: QbSpace.lg,
                  children: [
                    for (final (i, r) in page.items.indexed)
                      StaggeredEntrance(
                        key: ValueKey('${cuisine ?? 'all'}-${r.id}'),
                        index: i,
                        child: RestaurantCardView(restaurant: r),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _FeedSkeleton extends StatelessWidget {
  const _FeedSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading',
      child: Shimmer(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            QbSpace.page,
            QbSpace.xl,
            QbSpace.page,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SkeletonBox(height: 132, radius: QbRadius.lg),
              const SizedBox(height: QbSpace.xxl),
              const SkeletonBox(width: 180, height: 20),
              const SizedBox(height: QbSpace.md),
              Row(
                children: [
                  for (var i = 0; i < 2; i++) ...[
                    const Expanded(
                      child: SkeletonBox(height: 200, radius: QbRadius.md),
                    ),
                    if (i == 0) const SizedBox(width: QbSpace.md),
                  ],
                ],
              ),
              const SizedBox(height: QbSpace.xxl),
              const SkeletonBox(height: 220, radius: QbRadius.md),
            ],
          ),
        ),
      ),
    );
  }
}
