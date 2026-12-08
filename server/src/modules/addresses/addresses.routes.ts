import type { Address } from '@prisma/client';
import { Router } from 'express';
import { z } from 'zod';
import { badRequest, notFound } from '../../lib/errors';
import { prisma } from '../../lib/prisma';
import { parse } from '../../lib/validate';

export const MAX_ADDRESSES = 10;

const text = (label: string, max: number, min = 2) =>
  z.string().trim().min(min, `Enter ${label}.`).max(max, `Keep ${label} under ${max} characters.`);

const addressFields = {
  label: text('a label such as Home or Work', 40, 1),
  recipient: text('the recipient name', 80),
  phone: z
    .string()
    .trim()
    .regex(/^\+?[0-9 ]{7,20}$/, 'Enter a valid phone number.'),
  addressLine: text('the street address', 200, 5),
  city: text('the city', 80),
  instructions: z
    .string()
    .trim()
    .max(280, 'Keep instructions under 280 characters.')
    .transform((v) => v || null)
    .nullable()
    .optional(),
  isDefault: z.boolean().optional(),
};
const createSchema = z.object(addressFields);
const updateSchema = z.object(addressFields).partial();
const idParam = z.object({ id: z.string().min(1).max(40) });

export function addressDto(a: Address) {
  return {
    id: a.id,
    label: a.label,
    recipient: a.recipient,
    phone: a.phone,
    addressLine: a.addressLine,
    city: a.city,
    instructions: a.instructions,
    isDefault: a.isDefault,
  };
}

/** Loads an address only if it belongs to the user; other users' addresses look nonexistent. */
export async function findOwnedAddress(userId: string, id: string) {
  const address = await prisma.address.findFirst({ where: { id, userId } });
  if (!address) throw notFound('Address not found.');
  return address;
}

export const addressesRouter = Router();

addressesRouter.get('/', async (req, res) => {
  const rows = await prisma.address.findMany({
    where: { userId: req.auth!.user.id },
    orderBy: [{ isDefault: 'desc' }, { createdAt: 'asc' }],
  });
  res.json({ data: rows.map(addressDto) });
});

addressesRouter.post('/', async (req, res) => {
  const userId = req.auth!.user.id;
  const input = parse(createSchema, req.body);
  const address = await prisma.$transaction(async (tx) => {
    const count = await tx.address.count({ where: { userId } });
    if (count >= MAX_ADDRESSES) throw badRequest(`You can save up to ${MAX_ADDRESSES} addresses.`);
    // The first address becomes the default automatically.
    const isDefault = count === 0 || input.isDefault === true;
    if (isDefault) await tx.address.updateMany({ where: { userId }, data: { isDefault: false } });
    return tx.address.create({ data: { ...input, instructions: input.instructions ?? null, isDefault, userId } });
  });
  res.status(201).json({ data: addressDto(address) });
});

addressesRouter.patch('/:id', async (req, res) => {
  const userId = req.auth!.user.id;
  const { id } = parse(idParam, req.params);
  const input = parse(updateSchema, req.body);
  await findOwnedAddress(userId, id);
  const address = await prisma.$transaction(async (tx) => {
    if (input.isDefault === true) await tx.address.updateMany({ where: { userId }, data: { isDefault: false } });
    // Unsetting the default directly is not allowed; choose another address as default instead.
    const { isDefault, ...rest } = input;
    return tx.address.update({ where: { id }, data: { ...rest, ...(isDefault === true && { isDefault: true }) } });
  });
  res.json({ data: addressDto(address) });
});

addressesRouter.delete('/:id', async (req, res) => {
  const userId = req.auth!.user.id;
  const { id } = parse(idParam, req.params);
  const address = await findOwnedAddress(userId, id);
  await prisma.$transaction(async (tx) => {
    await tx.address.delete({ where: { id } });
    if (address.isDefault) {
      const next = await tx.address.findFirst({ where: { userId }, orderBy: { createdAt: 'asc' } });
      if (next) await tx.address.update({ where: { id: next.id }, data: { isDefault: true } });
    }
  });
  res.status(204).end();
});
