import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/money.dart';
import '../../../core/layout/adaptive.dart';
import '../../../core/motion/cart_flight.dart';
import '../../../core/motion/motion_widgets.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_image.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/state_views.dart';
import '../../cart/application/cart_controller.dart';
import '../../cart/data/cart_models.dart';
import '../../cart/presentation/cart_button.dart';
import '../../favourites/data/favourites_repository.dart';
import '../../favourites/presentation/heart_button.dart';
import '../application/catalog_providers.dart';
import '../data/catalog_models.dart';

/// Pure selection rules for a dish's option groups, kept apart from the widget so they are testable.
class DishSelection {
  DishSelection(this.groups) : selected = {for (final g in groups) g.id: _defaults(g)};

  final List<OptionGroup> groups;
  final Map<String, Set<String>> selected;

  /// Only choices the restaurant marked as default are preselected. A required choice without a
  /// default is left for the customer, so nothing that costs extra is ever added silently.
  static Set<String> _defaults(OptionGroup g) {
    final defaults = g.choices.where((c) => c.isDefault && c.available).map((c) => c.id).toSet();
    if (defaults.isEmpty) return {};
    return g.single ? {defaults.first} : defaults.take(g.maxChoices).toSet();
  }

  bool isSelected(OptionGroup g, OptionChoice c) => selected[g.id]!.contains(c.id);

  bool canAdd(OptionGroup g) => g.single || selected[g.id]!.length < g.maxChoices;

  void toggle(OptionGroup g, OptionChoice c) {
    if (!c.available) return;
    final set = selected[g.id]!;
    if (g.single) {
      if (set.contains(c.id) && !g.required) {
        set.clear();
      } else {
        set
          ..clear()
          ..add(c.id);
      }
    } else if (set.contains(c.id)) {
      set.remove(c.id);
    } else if (set.length < g.maxChoices) {
      set.add(c.id);
    }
  }

  /// The first group that still needs a choice, if any.
  OptionGroup? get firstIncomplete {
    for (final g in groups) {
      if (selected[g.id]!.length < g.minChoices) return g;
    }
    return null;
  }

  List<OptionChoice> get chosen => [
    for (final g in groups)
      for (final c in g.choices)
        if (selected[g.id]!.contains(c.id)) c,
  ];

  Kobo unitPrice(Kobo base) => chosen.fold(base, (sum, c) => sum + c.priceDelta);

  String get label => chosen.map((c) => c.name).join(', ');
}

class DishScreen extends ConsumerWidget {
  const DishScreen({super.key, required this.id, required this.heroPrefix});

  final String id;
  final String heroPrefix;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(menuItemProvider(id));
    return detail.when(
      loading: () => Scaffold(
        appBar: AppBar(),
        body: Column(
          children: [
            // Keep the hero target in place while the details load, so the flight lands smoothly.
            Hero(
              tag: 'dish-$heroPrefix-$id',
              child: const SizedBox(height: 260, width: double.infinity),
            ),
            const Expanded(child: ListSkeleton(count: 2, imageHeight: 0)),
          ],
        ),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorView(
          error: e,
          onRetry: () => ref.invalidate(menuItemProvider(id)),
        ),
      ),
      data: (d) => _DishView(detail: d, heroTag: 'dish-$heroPrefix-$id'),
    );
  }
}

class _DishView extends ConsumerStatefulWidget {
  const _DishView({required this.detail, required this.heroTag});

  final MenuItemDetail detail;
  final String heroTag;

  @override
  ConsumerState<_DishView> createState() => _DishViewState();
}

class _DishViewState extends ConsumerState<_DishView> {
  late final DishSelection _selection = DishSelection(
    widget.detail.optionGroups,
  );
  final _imageKey = GlobalKey();
  final _note = TextEditingController();
  final Map<String, GlobalKey> _groupKeys = {};
  int _quantity = 1;
  String? _missingGroup;
  bool _adding = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  NewCartLine _line() {
    final item = widget.detail.item;
    final note = _note.text.trim();
    return NewCartLine(
      restaurantId: widget.detail.restaurant.id,
      restaurantName: widget.detail.restaurant.name,
      menuItemId: item.id,
      name: item.name,
      imageUrl: item.imageUrl,
      quantity: _quantity,
      choiceIds: _selection.chosen.map((c) => c.id).toList(),
      optionsLabel: _selection.label,
      unitPrice: _selection.unitPrice(item.price),
      note: note.isEmpty ? null : note,
    );
  }

  Future<void> _add() async {
    if (_adding) return;
    final missing = _selection.firstIncomplete;
    if (missing != null) {
      setState(() => _missingGroup = missing.id);
      final ctx = _groupKeys[missing.id]?.currentContext;
      if (ctx != null) {
        unawaited(
          Scrollable.ensureVisible(
            ctx,
            alignment: 0.1,
            duration: const Duration(milliseconds: 300),
          ),
        );
      }
      showSnack(context, 'Choose ${missing.name.toLowerCase()} to continue.');
      return;
    }
    final cart = ref.read(cartControllerProvider.notifier);
    var result = cart.add(_line());
    if (result is NeedsNewCart) {
      final replace = await _confirmNewCart(result.currentRestaurantName);
      if (!mounted || replace != true) return;
      result = cart.startNewCartWith(_line());
    }
    switch (result) {
      case LimitReached(:final message):
        showSnack(context, message);
      case NeedsNewCart():
        break;
      case Added(:final quantity):
        setState(() => _adding = true);
        unawaited(HapticFeedback.lightImpact());
        await _fly(quantity);
        if (!mounted) return;
        setState(() => _adding = false); // stays usable if there is nothing to return to (deep link)
        showSnack(
          context,
          '$quantity × ${widget.detail.item.name} added to your cart.',
        );
        unawaited(Navigator.of(context).maybePop());
    }
  }

  Future<void> _fly(int quantity) async {
    final box = _imageKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final origin = box.localToGlobal(Offset.zero);
    final size = box.size;
    // Start from the centre of the photo, as a small square, not from the full-width image.
    final side = size.shortestSide * 0.45;
    final from = Rect.fromCenter(
      center: origin + size.center(Offset.zero),
      width: side,
      height: side,
    );
    await CartFlight.fly(
      context: context,
      from: from,
      quantity: quantity,
      thumbnail: AppNetworkImage(
        url: widget.detail.item.imageUrl,
        borderRadius: BorderRadius.circular(QbRadius.md),
      ),
    );
  }

  Future<bool?> _confirmNewCart(String current) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Start a new cart?'),
      content: Text(
        'Your cart has items from $current. A cart can hold dishes from one restaurant, so adding this '
        'dish will remove them.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Keep current cart'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Start new cart'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final d = widget.detail;
    final item = d.item;
    final text = Theme.of(context).textTheme;
    final unit = _selection.unitPrice(item.price);
    final orderable = d.orderable && item.available;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 300,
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
                favourite: FavouriteKey(FavouriteType.dish, item.id),
                name: item.name,
                onImage: true,
              ),
              const Padding(
                padding: EdgeInsets.only(right: QbSpace.sm),
                child: CartButton(filled: true),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Hero(
                tag: widget.heroTag,
                child: KeyedSubtree(
                  key: _imageKey,
                  child: AppNetworkImage(
                    url: item.imageUrl,
                    memCacheWidth: 1000,
                    semanticLabel: 'Photo of ${item.name}',
                  ),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: context.centered(
              const EdgeInsets.fromLTRB(
                QbSpace.page,
                QbSpace.xl,
                QbSpace.page,
                QbSpace.xxxl,
              ),
            ),
            sliver: SliverList.list(
              children: [
                FadeSlideIn(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(item.name, style: text.headlineSmall),
                      ),
                      const SizedBox(height: QbSpace.xs),
                      InkWell(
                        onTap: () => context.push('/restaurant/${d.restaurant.id}'),
                        child: Text(
                          'from ${d.restaurant.name}',
                          style: text.bodyMedium?.copyWith(
                            color: QbColors.tangerineDeep,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: QbSpace.md),
                      Text(item.description, style: text.bodyLarge),
                      const SizedBox(height: QbSpace.md),
                      Row(
                        children: [
                          Text(formatNaira(item.price), style: text.titleLarge),
                          const SizedBox(width: QbSpace.sm),
                          if (item.popular)
                            const Tag(
                              label: 'Popular',
                              icon: Icons.local_fire_department_rounded,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (!orderable) ...[
                  const SizedBox(height: QbSpace.lg),
                  Tag.warning(
                    label: !item.available ? 'Sold out today' : '${d.restaurant.name} is not taking orders right now',
                    icon: Icons.info_outline_rounded,
                  ),
                ],
                for (final g in d.optionGroups) ...[
                  const SizedBox(height: QbSpace.xxl),
                  _OptionGroupView(
                    key: _groupKeys.putIfAbsent(g.id, GlobalKey.new),
                    group: g,
                    selection: _selection,
                    highlight: _missingGroup == g.id,
                    enabled: orderable,
                    onToggle: (c) => setState(() {
                      _selection.toggle(g, c);
                      if (_missingGroup == g.id && _selection.selected[g.id]!.length >= g.minChoices) {
                        _missingGroup = null;
                      }
                    }),
                  ),
                ],
                const SizedBox(height: QbSpace.xxl),
                Text('Note for the kitchen', style: text.titleMedium),
                const SizedBox(height: QbSpace.sm),
                TextField(
                  controller: _note,
                  enabled: orderable,
                  maxLength: 140,
                  maxLines: 2,
                  minLines: 1,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'e.g. No pepper, please',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: context.centered(
            const EdgeInsets.fromLTRB(
              QbSpace.page,
              QbSpace.md,
              QbSpace.page,
              QbSpace.md,
            ),
          ),
          decoration: const BoxDecoration(
            color: QbColors.surface,
            boxShadow: QbShadow.floating,
          ),
          child: Row(
            children: [
              QuantityStepper(
                value: _quantity,
                max: CartLimits.maxLineQuantity,
                itemName: item.name,
                onChanged: orderable ? (v) => setState(() => _quantity = v) : (_) {},
              ),
              const SizedBox(width: QbSpace.lg),
              Expanded(
                child: PrimaryButton(
                  label: orderable ? 'Add' : 'Unavailable',
                  busy: _adding,
                  onPressed: orderable ? _add : null,
                  trailing: orderable
                      ? AnimatedNumberText(
                          value: unit * _quantity,
                          format: formatNaira,
                        )
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OptionGroupView extends StatelessWidget {
  const _OptionGroupView({
    super.key,
    required this.group,
    required this.selection,
    required this.highlight,
    required this.enabled,
    required this.onToggle,
  });

  final OptionGroup group;
  final DishSelection selection;
  final bool highlight;
  final bool enabled;
  final ValueChanged<OptionChoice> onToggle;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      padding: const EdgeInsets.all(QbSpace.md),
      decoration: BoxDecoration(
        color: QbColors.surface,
        borderRadius: QbRadius.card,
        border: Border.all(
          color: highlight ? QbColors.error : QbColors.border,
          width: highlight ? 2 : 1,
        ),
      ),
      // The tiles paint their ripples on this Material, above the card's background colour.
      child: Material(
        type: MaterialType.transparency,
        child: _content(context),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final g = group;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(g.name, style: text.titleMedium)),
            if (g.required)
              Tag(
                label: 'Required',
                background: highlight ? QbColors.errorSoft : QbColors.tangerineSoft,
              ),
          ],
        ),
        Text(
          g.hint,
          style: text.bodySmall?.copyWith(
            color: highlight ? QbColors.error : QbColors.muted,
          ),
        ),
        const SizedBox(height: QbSpace.xs),
        if (g.single)
          RadioGroup<String>(
            groupValue: g.choices.where((c) => selection.isSelected(g, c)).firstOrNull?.id,
            onChanged: (id) {
              // `id` is null when a toggleable (optional) choice is tapped again: unselect it.
              final current = g.choices.where((c) => selection.isSelected(g, c)).firstOrNull;
              final tapped = id == null ? current : g.choices.firstWhere((c) => c.id == id);
              if (tapped != null) onToggle(tapped);
            },
            child: Column(
              children: [for (final c in g.choices) _choice(context, c)],
            ),
          )
        else
          for (final c in g.choices) _choice(context, c),
      ],
    );
  }

  Widget _choice(BuildContext context, OptionChoice c) {
    final g = group;
    final selected = selection.isSelected(g, c);
    final active = enabled && c.available && (selected || selection.canAdd(g));
    final price = c.priceDelta == 0 ? null : '+${formatNaira(c.priceDelta)}';
    final subtitle = !c.available ? 'Unavailable' : null;
    final title = Text(c.name);
    final trailing = price == null ? null : Text(price, style: Theme.of(context).textTheme.labelLarge);
    if (g.single) {
      return RadioListTile<String>(
        value: c.id,
        enabled: active,
        toggleable: !g.required,
        contentPadding: EdgeInsets.zero,
        title: title,
        subtitle: subtitle == null ? null : Text(subtitle),
        secondary: trailing,
        controlAffinity: ListTileControlAffinity.leading,
      );
    }
    return CheckboxListTile(
      value: selected,
      contentPadding: EdgeInsets.zero,
      title: title,
      subtitle: subtitle == null ? null : Text(subtitle),
      secondary: trailing,
      controlAffinity: ListTileControlAffinity.leading,
      onChanged: active ? (_) => onToggle(c) : null,
    );
  }
}
