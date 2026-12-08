import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/money.dart';
import '../../../core/layout/adaptive.dart';
import '../../../core/motion/motion.dart';
import '../../../core/motion/motion_widgets.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_image.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/gliding_chips.dart';
import '../../../core/widgets/state_views.dart';
import '../../cart/application/cart_controller.dart';
import '../../cart/presentation/cart_button.dart';
import '../../favourites/data/favourites_repository.dart';
import '../../favourites/presentation/heart_button.dart';
import '../application/catalog_providers.dart';
import '../data/catalog_models.dart';
import 'widgets/catalog_cards.dart';

/// A restaurant's menu, grouped by category. The category chips scroll the menu, and follow it.
class RestaurantScreen extends ConsumerStatefulWidget {
  const RestaurantScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<RestaurantScreen> createState() => _RestaurantScreenState();
}

class _RestaurantScreenState extends ConsumerState<RestaurantScreen> {
  final _scroll = ScrollController();
  final Map<String, GlobalKey> _sectionKeys = {};
  int _category = 0;
  bool _jumping = false;
  List<MenuCategory> _categories = const [];

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_followScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  GlobalKey _keyFor(String id) => _sectionKeys.putIfAbsent(id, GlobalKey.new);

  /// Highlights the last category whose header has scrolled past the pinned chip bar.
  void _followScroll() {
    if (_jumping || _categories.isEmpty) return;
    var current = 0;
    for (var i = 0; i < _categories.length; i++) {
      final box = _sectionKeys[_categories[i].id]?.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) continue;
      if (box.localToGlobal(Offset.zero).dy < 200) current = i;
    }
    if (current != _category) setState(() => _category = current);
  }

  Future<void> _jumpTo(int index) async {
    setState(() => _category = index);
    final target = _sectionKeys[_categories[index].id]?.currentContext;
    if (target == null) return;
    _jumping = true;
    await Scrollable.ensureVisible(
      target,
      duration: context.motion(QbDurations.emphasized),
      curve: QbCurves.emphasized,
    );
    _jumping = false;
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(restaurantDetailProvider(widget.id));
    return Scaffold(
      body: detail.when(
        loading: () => const _RestaurantSkeleton(),
        error: (e, _) => Scaffold(
          appBar: AppBar(),
          body: ErrorView(
            error: e,
            onRetry: () => ref.invalidate(restaurantDetailProvider(widget.id)),
          ),
        ),
        data: (d) {
          _categories = d.categories.where((c) => c.items.isNotEmpty).toList();
          return _buildMenu(context, d);
        },
      ),
      bottomNavigationBar: _ViewCartBar(
        restaurantId: detail.value?.restaurant.id,
      ),
    );
  }

  Widget _buildMenu(BuildContext context, RestaurantDetail d) {
    final r = d.restaurant;
    final text = Theme.of(context).textTheme;
    return CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: 240,
          backgroundColor: QbColors.cream,
          leading: Padding(
            padding: const EdgeInsets.all(4),
            child: IconButton.filled(
              style: IconButton.styleFrom(
                backgroundColor: QbColors.surface,
                foregroundColor: QbColors.charcoal,
              ),
              tooltip: 'Back',
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () => context.canPop() ? context.pop() : context.go('/discover'),
            ),
          ),
          actions: [
            HeartButton(
              favourite: FavouriteKey(FavouriteType.restaurant, r.id),
              name: r.name,
              onImage: true,
            ),
            const Padding(
              padding: EdgeInsets.only(right: QbSpace.sm),
              child: CartButton(filled: true),
            ),
          ],
          flexibleSpace: FlexibleSpaceBar(
            background: Hero(
              tag: 'restaurant-${r.id}',
              child: AppNetworkImage(url: r.imageUrl, memCacheWidth: 1000),
            ),
          ),
        ),
        // The photo header spans the window; the menu keeps a readable width beneath it.
        SliverCentered(
          maxWidth: QbLayout.browse,
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  QbSpace.page,
                  QbSpace.xl,
                  QbSpace.page,
                  QbSpace.md,
                ),
                child: FadeSlideIn(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(r.name, style: text.headlineSmall),
                            ),
                          ),
                          ServiceStatusTag(status: r.serviceStatus),
                        ],
                      ),
                      const SizedBox(height: QbSpace.xs),
                      Text(
                        '${r.cuisineLabel} · ${r.area}',
                        style: text.bodyMedium?.copyWith(color: QbColors.muted),
                      ),
                      const SizedBox(height: QbSpace.md),
                      Text(r.description, style: text.bodyMedium),
                      const SizedBox(height: QbSpace.lg),
                      DefaultTextStyle.merge(
                        style: text.labelLarge!.copyWith(
                          fontFeatures: tabularFigures,
                        ),
                        child: Wrap(
                          spacing: QbSpace.lg,
                          runSpacing: QbSpace.sm,
                          children: [
                            _Fact(
                              icon: Icons.delivery_dining_rounded,
                              label: 'Delivery ${formatNaira(r.deliveryFee)}',
                            ),
                            _Fact(icon: Icons.schedule_rounded, label: etaLabel(r)),
                            if (r.minOrder > 0)
                              _Fact(
                                icon: Icons.shopping_basket_outlined,
                                label: 'Minimum ${formatNaira(r.minOrder)}',
                              ),
                          ],
                        ),
                      ),
                      if (!r.isOrderable) ...[
                        const SizedBox(height: QbSpace.lg),
                        const _Notice(
                          message: 'This restaurant is not taking orders right now. You can still browse the menu.',
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (_categories.length > 1)
              SliverPersistentHeader(
                pinned: true,
                delegate: _ChipBarDelegate(
                  child: GlidingChips(
                    semanticsLabel: 'Menu categories',
                    labels: [for (final c in _categories) c.name],
                    selected: _category,
                    onSelected: _jumpTo,
                  ),
                ),
              ),
            if (_categories.isEmpty)
              const SliverToBoxAdapter(
                child: EmptyView(
                  icon: Icons.menu_book_outlined,
                  title: 'No dishes yet',
                  message: 'This menu is empty for now. Check back soon.',
                ),
              ),
            for (final c in _categories)
              SliverToBoxAdapter(
                child: Padding(
                  key: _keyFor(c.id),
                  padding: const EdgeInsets.fromLTRB(
                    QbSpace.page,
                    QbSpace.xl,
                    QbSpace.page,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SectionHeader(title: c.name),
                      // A single list on phones; two columns of dishes on wider screens.
                      ResponsiveGrid(
                        columns: context.gridColumns.clamp(1, 2),
                        spacing: QbSpace.xxxl,
                        runSpacing: 0,
                        children: [
                          for (final (i, item) in c.items.indexed)
                            StaggeredEntrance(
                              index: i,
                              child: DishRow(dish: item),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 120)),
          ],
        ),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 18, color: QbColors.tangerineDeep),
      const SizedBox(width: 6),
      Text(label),
    ],
  );
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(QbSpace.md),
    decoration: BoxDecoration(
      color: QbColors.amberSoft,
      borderRadius: BorderRadius.circular(QbRadius.sm),
    ),
    child: Row(
      children: [
        const Icon(Icons.info_outline_rounded, color: QbColors.amber),
        const SizedBox(width: QbSpace.sm),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(
              color: QbColors.amber,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class _ChipBarDelegate extends SliverPersistentHeaderDelegate {
  const _ChipBarDelegate({required this.child});

  final Widget child;

  @override
  double get minExtent => 60;

  @override
  double get maxExtent => 60;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => ColoredBox(
    color: QbColors.cream,
    child: Center(child: child),
  );

  @override
  bool shouldRebuild(_ChipBarDelegate old) => old.child != child;
}

/// A bar at the bottom with the cart total, shown while the cart holds items from this restaurant.
class _ViewCartBar extends ConsumerWidget {
  const _ViewCartBar({required this.restaurantId});

  final String? restaurantId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartControllerProvider);
    final visible = restaurantId != null && !cart.isEmpty && cart.local.restaurantId == restaurantId;
    return AnimatedSwitcher(
      duration: context.motion(QbDurations.standard),
      transitionBuilder: (child, a) => SizeTransition(
        sizeFactor: a,
        alignment: Alignment.topCenter,
        child: child,
      ),
      child: !visible
          ? const SizedBox.shrink()
          : SafeArea(
              child: Padding(
                padding: context.centered(
                  const EdgeInsets.fromLTRB(
                    QbSpace.page,
                    QbSpace.sm,
                    QbSpace.page,
                    QbSpace.md,
                  ),
                ),
                child: PrimaryButton(
                  label: 'View cart · ${cart.itemCount} item${cart.itemCount == 1 ? '' : 's'}',
                  icon: Icons.shopping_bag_outlined,
                  trailing: AnimatedNumberText(
                    value: cart.server?.quote.subtotal ?? cart.local.estimatedSubtotal,
                    format: formatNaira,
                  ),
                  onPressed: () => context.push('/cart'),
                ),
              ),
            ),
    );
  }
}

class _RestaurantSkeleton extends StatelessWidget {
  const _RestaurantSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading menu',
      child: Shimmer(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          children: [
            const SkeletonBox(height: 240, radius: 0),
            Padding(
              padding: const EdgeInsets.all(QbSpace.page),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SkeletonBox(width: 220, height: 26),
                  const SizedBox(height: QbSpace.md),
                  const SkeletonBox(width: 160),
                  const SizedBox(height: QbSpace.xxl),
                  for (var i = 0; i < 4; i++) ...[
                    const Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SkeletonBox(width: 140, height: 16),
                              SizedBox(height: 8),
                              SkeletonBox(height: 12),
                            ],
                          ),
                        ),
                        SizedBox(width: QbSpace.lg),
                        SkeletonBox(width: 96, height: 96, radius: QbRadius.md),
                      ],
                    ),
                    const SizedBox(height: QbSpace.xl),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
