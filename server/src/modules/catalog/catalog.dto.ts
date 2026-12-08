import type { Cuisine, MenuItem, OptionChoice, OptionGroup, Prisma, Restaurant } from '@prisma/client';
import { fromMinor, toMinor } from '../../lib/money';
import type { OptionGroupRule } from '../pricing/pricing';

export const money = (value: Prisma.Decimal) => fromMinor(toMinor(value));

export type RestaurantWithCuisines = Restaurant & { cuisines: Array<{ cuisine: Cuisine }> };

/** Whether new orders are accepted right now (browsing is always allowed). */
export function isOrderable(restaurant: Pick<Restaurant, 'active' | 'serviceStatus'>): boolean {
  return restaurant.active && restaurant.serviceStatus !== 'closed';
}

export function restaurantCardDto(r: RestaurantWithCuisines) {
  return {
    id: r.id,
    slug: r.slug,
    name: r.name,
    description: r.description,
    imageUrl: r.imageUrl,
    area: r.area,
    cuisines: r.cuisines
      .map((c) => c.cuisine)
      .sort((a, b) => a.sortOrder - b.sortOrder)
      .map((c) => ({ slug: c.slug, name: c.name })),
    serviceStatus: r.serviceStatus,
    isOrderable: isOrderable(r),
    deliveryFee: money(r.deliveryFee),
    minOrder: money(r.minOrder),
    // A configured window, presented by the app as an estimate.
    etaMinutes: { min: r.etaMinMinutes, max: r.etaMaxMinutes },
    featured: r.featured,
  };
}

export const RESTAURANT_CARD_INCLUDE = { cuisines: { include: { cuisine: true } } } as const;

type ItemWithGroups = MenuItem & { optionGroups: Array<OptionGroup & { choices: OptionChoice[] }> };

export function menuItemSummaryDto(item: MenuItem & { optionGroups?: Array<{ id: string }> }) {
  return {
    id: item.id,
    restaurantId: item.restaurantId,
    categoryId: item.categoryId,
    name: item.name,
    description: item.description,
    imageUrl: item.imageUrl,
    price: money(item.price),
    available: item.available,
    popular: item.popular,
    hasOptions: (item.optionGroups?.length ?? 0) > 0,
  };
}

export function optionGroupsDto(groups: ItemWithGroups['optionGroups']) {
  return [...groups]
    .sort((a, b) => a.sortOrder - b.sortOrder)
    .map((g) => ({
      id: g.id,
      name: g.name,
      selectionType: g.selectionType,
      required: g.required,
      minChoices: g.required ? Math.max(1, g.minChoices) : g.minChoices,
      maxChoices: g.selectionType === 'single' ? 1 : g.maxChoices,
      choices: [...g.choices]
        .sort((a, b) => a.sortOrder - b.sortOrder)
        .map((c) => ({
          id: c.id,
          name: c.name,
          priceDelta: money(c.priceDelta),
          available: c.available,
          isDefault: c.isDefault,
        })),
    }));
}

/** Converts stored option groups into the pure pricing module's rule format. */
export function toOptionRules(groups: ItemWithGroups['optionGroups']): OptionGroupRule[] {
  return [...groups]
    .sort((a, b) => a.sortOrder - b.sortOrder)
    .map((g) => ({
      id: g.id,
      name: g.name,
      selectionType: g.selectionType,
      required: g.required,
      minChoices: g.minChoices,
      maxChoices: g.maxChoices,
      choices: [...g.choices]
        .sort((a, b) => a.sortOrder - b.sortOrder)
        .map((c) => ({ id: c.id, name: c.name, priceDelta: toMinor(c.priceDelta), available: c.available })),
    }));
}
