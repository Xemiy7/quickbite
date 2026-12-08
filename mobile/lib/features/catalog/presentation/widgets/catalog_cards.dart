import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/format/money.dart';
import '../../../../core/motion/motion_widgets.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/app_image.dart';
import '../../../../core/widgets/common.dart';
import '../../../favourites/data/favourites_repository.dart';
import '../../../favourites/presentation/heart_button.dart';
import '../../data/catalog_models.dart';

/// Status shown on a restaurant: only configured, stored facts (no invented ratings).
class ServiceStatusTag extends StatelessWidget {
  const ServiceStatusTag({super.key, required this.status});

  final ServiceStatus status;

  @override
  Widget build(BuildContext context) => switch (status) {
    ServiceStatus.open => const Tag.positive(label: 'Open', icon: Icons.circle),
    ServiceStatus.busy => const Tag.warning(
      label: 'Busy · longer waits',
      icon: Icons.schedule_rounded,
    ),
    ServiceStatus.closed => const Tag.neutral(
      label: 'Closed',
      icon: Icons.do_not_disturb_on_outlined,
    ),
  };
}

String etaLabel(RestaurantCard r) => '${r.etaMin}–${r.etaMax} min (est.)';

/// Large restaurant card for lists.
class RestaurantCardView extends StatelessWidget {
  const RestaurantCardView({super.key, required this.restaurant, this.width});

  final RestaurantCard restaurant;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final r = restaurant;
    final closed = !r.isOrderable;
    return SizedBox(
      width: width,
      child: Semantics(
        button: true,
        label:
            '${r.name}. ${r.cuisineLabel}. ${closed ? 'Closed.' : ''} Delivery ${formatNaira(r.deliveryFee)}. '
            '${etaLabel(r)}.',
        excludeSemantics: true,
        child: Pressable(
          onTap: () => context.push('/restaurant/${r.id}'),
          child: Container(
            decoration: BoxDecoration(
              color: QbColors.surface,
              borderRadius: QbRadius.card,
              border: Border.all(color: QbColors.border),
              boxShadow: QbShadow.card,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Hero(
                        tag: 'restaurant-${r.id}',
                        child: AppNetworkImage(
                          url: r.imageUrl,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(QbRadius.md),
                          ),
                          memCacheWidth: 720,
                        ),
                      ),
                      if (closed)
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            color: Color(0x8CFFFFFF),
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(QbRadius.md),
                            ),
                          ),
                        ),
                      Positioned(
                        left: 10,
                        top: 10,
                        child: ServiceStatusTag(status: r.serviceStatus),
                      ),
                      Positioned(
                        right: 4,
                        top: 4,
                        child: HeartButton(
                          favourite: FavouriteKey(
                            FavouriteType.restaurant,
                            r.id,
                          ),
                          name: r.name,
                          onImage: true,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.name,
                        style: text.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${r.cuisineLabel} · ${r.area}',
                        style: text.bodySmall?.copyWith(color: QbColors.muted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: QbSpace.sm),
                      DefaultTextStyle.merge(
                        style: text.labelMedium!.copyWith(
                          color: QbColors.charcoalSoft,
                          fontFeatures: tabularFigures,
                        ),
                        child: Wrap(
                          spacing: QbSpace.md,
                          runSpacing: 4,
                          children: [
                            _Meta(
                              icon: Icons.delivery_dining_rounded,
                              label: formatNaira(r.deliveryFee),
                            ),
                            _Meta(
                              icon: Icons.schedule_rounded,
                              label: etaLabel(r),
                            ),
                            if (r.minOrder > 0)
                              _Meta(
                                icon: Icons.shopping_basket_outlined,
                                label: 'Min ${formatNaira(r.minOrder)}',
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 15, color: QbColors.muted),
      const SizedBox(width: 4),
      Text(label),
    ],
  );
}

/// Compact dish card for horizontal rails (Popular, Order again).
class DishRailCard extends StatelessWidget {
  const DishRailCard({super.key, required this.dish, this.heroPrefix = 'rail'});

  final MenuItemSummary dish;
  final String heroPrefix;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SizedBox(
      width: 168,
      child: Semantics(
        button: true,
        label:
            '${dish.name}, ${formatNaira(dish.price)}${dish.restaurantName == null ? '' : ', from ${dish.restaurantName}'}',
        excludeSemantics: true,
        child: Pressable(
          onTap: () => context.push('/dish/${dish.id}?hero=$heroPrefix'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 4 / 3,
                child: Hero(
                  tag: 'dish-$heroPrefix-${dish.id}',
                  child: AppNetworkImage(
                    url: dish.imageUrl,
                    borderRadius: QbRadius.card,
                    memCacheWidth: 400,
                  ),
                ),
              ),
              const SizedBox(height: QbSpace.sm),
              Text(
                dish.name,
                style: text.titleSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (dish.restaurantName != null)
                Text(
                  dish.restaurantName!,
                  style: text.bodySmall?.copyWith(color: QbColors.muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              const SizedBox(height: 2),
              Text(
                formatNaira(dish.price),
                style: text.labelLarge?.copyWith(fontFeatures: tabularFigures),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Menu row: text on the left, photo on the right.
class DishRow extends StatelessWidget {
  const DishRow({super.key, required this.dish, this.heroPrefix = 'menu'});

  final MenuItemSummary dish;
  final String heroPrefix;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final soldOut = !dish.available;
    return Semantics(
      button: !soldOut,
      label: '${dish.name}, ${formatNaira(dish.price)}${soldOut ? ', sold out' : ''}. ${dish.description}',
      excludeSemantics: true,
      child: Pressable(
        onTap: soldOut ? null : () => context.push('/dish/${dish.id}?hero=$heroPrefix'),
        borderRadius: BorderRadius.circular(QbRadius.md),
        child: Opacity(
          opacity: soldOut ? 0.55 : 1,
          child: Padding(
            // Vertical only: the list's page padding aligns rows with their section header.
            padding: const EdgeInsets.symmetric(vertical: QbSpace.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(dish.name, style: text.titleSmall),
                          ),
                          if (dish.popular && !soldOut) ...[
                            const SizedBox(width: 6),
                            const Tag(label: 'Popular'),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        dish.description,
                        style: text.bodySmall?.copyWith(color: QbColors.muted),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: QbSpace.sm),
                      Row(
                        children: [
                          Text(
                            formatNaira(dish.price),
                            style: text.labelLarge?.copyWith(
                              fontFeatures: tabularFigures,
                            ),
                          ),
                          if (soldOut) ...[
                            const SizedBox(width: QbSpace.sm),
                            const Tag.neutral(label: 'Sold out'),
                          ],
                          if (dish.hasOptions && !soldOut) ...[
                            const SizedBox(width: QbSpace.sm),
                            Text(
                              'Customisable',
                              style: text.bodySmall?.copyWith(
                                color: QbColors.muted,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: QbSpace.md),
                SizedBox(
                  width: 96,
                  height: 96,
                  child: Hero(
                    tag: 'dish-$heroPrefix-${dish.id}',
                    child: AppNetworkImage(
                      url: dish.imageUrl,
                      borderRadius: QbRadius.card,
                      memCacheWidth: 240,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
