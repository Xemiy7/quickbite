import type { Prisma } from '@prisma/client';

/**
 * All arithmetic on money happens in integer minor units (kobo for NGN). Decimal values from
 * MySQL are converted exactly from their string form, never through floating point.
 */
export type Minor = number;

const DECIMAL_PATTERN = /^(-)?(\d+)(?:\.(\d{1,2}))?$/;

/** "1250.5" or Decimal(1250.50) -> 125050. Throws on anything that is not a 2dp decimal. */
export function toMinor(value: Prisma.Decimal | string | number): Minor {
  const text = typeof value === 'number' ? value.toFixed(2) : value.toString();
  const match = DECIMAL_PATTERN.exec(text);
  if (!match) throw new Error(`Not a money amount: ${text}`);
  const [, sign, whole, fraction = ''] = match;
  const minor = Number(whole) * 100 + Number(fraction.padEnd(2, '0'));
  if (!Number.isSafeInteger(minor)) throw new Error('Money amount out of range');
  return sign ? -minor : minor;
}

/** 125050 -> "1250.50" (the API's wire format for money). */
export function fromMinor(minor: Minor): string {
  if (!Number.isSafeInteger(minor)) throw new Error('Money amount must be an integer number of minor units');
  const sign = minor < 0 ? '-' : '';
  const abs = Math.abs(minor);
  return `${sign}${Math.floor(abs / 100)}.${String(abs % 100).padStart(2, '0')}`;
}

/** Applies a rate in basis points with half-up rounding to the nearest minor unit. */
export function applyBps(amount: Minor, bps: number): Minor {
  return Math.floor((amount * bps + 5000) / 10000);
}
