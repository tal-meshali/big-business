/**
 * Avatars (decision D33): the character a player dresses up, what each piece
 * costs, and the rules for wearing one. Pure; storage is in rpc_avatar.ts.
 *
 * A piece is free, bought with coins, or reached at a level, never two of
 * them, so its tile can say one thing. Coins are earned by playing
 * (progression.ts coinsForGame) or bought in stacks (wallet.ts).
 *
 * Ids are shared with the client's drawings (client/scripts/game/
 * avatar_look.gd); avatar.test.ts fails when either side lacks one.
 */

export const AVATAR_SLOTS = ['kind', 'hair', 'top', 'pants', 'shoes', 'hat', 'glasses', 'item', 'frame'] as const;
export type AvatarSlot = (typeof AVATAR_SLOTS)[number];

/** Colour choices are free: an index into the client's palettes. */
export const AVATAR_COLORS = { skin: 8, hairColor: 8, topColor: 10, pantsColor: 10, shoesColor: 10 } as const;
export type AvatarColor = keyof typeof AVATAR_COLORS;

export type AvatarLook = { [S in AvatarSlot]: string } & { [C in AvatarColor]: number };

export interface AvatarItem {
  id: string;
  slot: AvatarSlot;
  name: string;
  /** Coins; 0 when it is not for sale (free, or reached by level). */
  price: number;
  /** Career level that unlocks it; 0 when no level does. */
  level: number;
}

const free = (slot: AvatarSlot, id: string, name: string): AvatarItem => ({ id, slot, name, price: 0, level: 0 });
const coins = (slot: AvatarSlot, id: string, name: string, price: number): AvatarItem => ({ id, slot, name, price, level: 0 });
const level = (slot: AvatarSlot, id: string, name: string, at: number): AvatarItem => ({ id, slot, name, price: 0, level: at });

/** In the order the wardrobe shows them. The first of each slot is its default. */
export const AVATAR_ITEMS: ReadonlyArray<AvatarItem> = [
  free('kind', 'person', 'Person'),
  free('kind', 'cat', 'Cat'),
  free('kind', 'fox', 'Fox'),
  free('kind', 'bear', 'Bear'),
  free('kind', 'rabbit', 'Rabbit'),
  coins('kind', 'frog', 'Frog', 80),
  coins('kind', 'owl', 'Owl', 80),
  coins('kind', 'penguin', 'Penguin', 120),
  coins('kind', 'bull', 'Bull', 120),
  level('kind', 'lion', 'Lion', 4),
  level('kind', 'giraffe', 'Giraffe', 7),
  level('kind', 'elephant', 'Elephant', 10),
  level('kind', 'dinosaur', 'Dinosaur', 15),

  free('hair', 'hair_short', 'Short'),
  free('hair', 'hair_none', 'Bald'),
  free('hair', 'hair_bob', 'Bob'),
  free('hair', 'hair_long', 'Long'),
  free('hair', 'hair_curly', 'Curly'),
  free('hair', 'hair_bun', 'Bun'),
  free('hair', 'hair_ponytail', 'Ponytail'),
  free('hair', 'hair_spiky', 'Spiky'),
  free('hair', 'hair_scarf', 'Headscarf'),

  free('top', 'top_suit', 'Suit'),
  free('top', 'top_tee', 'T-shirt'),
  free('top', 'top_shirt', 'Shirt'),
  free('top', 'top_blouse', 'Blouse'),
  coins('top', 'top_stripes', 'Striped shirt', 50),
  coins('top', 'top_hoodie', 'Hoodie', 60),
  coins('top', 'top_vest', 'Waistcoat', 100),
  coins('top', 'top_hawaii', 'Holiday shirt', 140),
  coins('top', 'top_tuxedo', 'Tuxedo', 240),
  coins('top', 'top_space', 'Space suit', 400),
  level('top', 'top_robe', 'Royal robe', 9),

  free('pants', 'pants_trousers', 'Trousers'),
  free('pants', 'pants_shorts', 'Shorts'),
  free('pants', 'pants_skirt', 'Skirt'),
  coins('pants', 'pants_joggers', 'Joggers', 50),
  coins('pants', 'pants_pinstripe', 'Pinstripes', 60),
  coins('pants', 'pants_plaid', 'Plaid', 90),
  level('pants', 'pants_gold', 'Gold trousers', 6),

  free('shoes', 'shoes_sneakers', 'Sneakers'),
  free('shoes', 'shoes_loafers', 'Loafers'),
  coins('shoes', 'shoes_flipflops', 'Flip-flops', 40),
  coins('shoes', 'shoes_boots', 'Boots', 60),
  coins('shoes', 'shoes_heels', 'Heels', 60),
  coins('shoes', 'shoes_bunny', 'Bunny slippers', 120),
  coins('shoes', 'shoes_skates', 'Roller skates', 160),
  level('shoes', 'shoes_gold', 'Gold sneakers', 5),

  free('hat', 'hat_none', 'No hat'),
  free('hat', 'hat_cap', 'Cap'),
  coins('hat', 'hat_beanie', 'Beanie', 40),
  coins('hat', 'hat_party', 'Party hat', 60),
  coins('hat', 'hat_bowler', 'Bowler', 80),
  coins('hat', 'hat_hard', 'Hard hat', 90),
  coins('hat', 'hat_chef', "Chef's hat", 100),
  coins('hat', 'hat_cowboy', 'Cowboy hat', 120),
  coins('hat', 'hat_headphones', 'Headphones', 120),
  coins('hat', 'hat_top', 'Top hat', 140),
  level('hat', 'hat_viking', 'Viking helmet', 8),
  level('hat', 'hat_halo', 'Halo', 12),

  free('glasses', 'glasses_none', 'No glasses'),
  free('glasses', 'glasses_round', 'Round'),
  free('glasses', 'glasses_square', 'Square'),
  coins('glasses', 'glasses_3d', '3D glasses', 70),
  coins('glasses', 'glasses_shades', 'Sunglasses', 80),
  coins('glasses', 'glasses_hearts', 'Hearts', 90),
  coins('glasses', 'glasses_monocle', 'Monocle', 120),
  level('glasses', 'glasses_visor', 'Visor', 6),

  free('item', 'item_none', 'Empty hands'),
  free('item', 'item_coffee', 'Coffee'),
  coins('item', 'item_flower', 'Flower', 40),
  coins('item', 'item_newspaper', 'Newspaper', 40),
  coins('item', 'item_balloon', 'Balloon', 60),
  coins('item', 'item_briefcase', 'Briefcase', 80),
  coins('item', 'item_magnifier', 'Magnifier', 80),
  coins('item', 'item_umbrella', 'Umbrella', 90),
  coins('item', 'item_piggy', 'Piggy bank', 140),
  coins('item', 'item_moneybag', 'Money bag', 180),
  level('item', 'item_trophy', 'Trophy', 11),

  free('frame', 'frame_plain', 'Plain'),
  coins('frame', 'frame_copper', 'Copper', 100),
  coins('frame', 'frame_pinstripe', 'Pinstripe', 160),
  coins('frame', 'frame_candy', 'Candy', 200),
  level('frame', 'frame_silver', 'Silver', 5),
  level('frame', 'frame_laurel', 'Laurel', 8),
  level('frame', 'frame_diamond', 'Diamond', 13),
];

const BY_ID: { [id: string]: AvatarItem } = {};
for (const it of AVATAR_ITEMS) BY_ID[it.id] = it;

export function avatarItem(id: string): AvatarItem | null {
  return Object.prototype.hasOwnProperty.call(BY_ID, id) ? (BY_ID[id] as AvatarItem) : null;
}

function defaultOf(slot: AvatarSlot): string {
  for (const it of AVATAR_ITEMS) if (it.slot === slot) return it.id;
  return '';
}

/**
 * A stored or sent look made whole: unknown pieces, pieces in the wrong
 * slot and colours out of range become the default. null for anything that
 * is not an object, which means "never dressed"; the client then shows the
 * starter look it derives from the player's id.
 */
export function normalizeLook(raw: unknown): AvatarLook | null {
  if (typeof raw !== 'object' || raw === null || Array.isArray(raw)) return null;
  const r = raw as { [k: string]: unknown };
  const out: { [k: string]: string | number } = {};
  for (const slot of AVATAR_SLOTS) {
    const v = r[slot];
    const it = typeof v === 'string' ? avatarItem(v) : null;
    out[slot] = it && it.slot === slot ? it.id : defaultOf(slot);
  }
  for (const key of Object.keys(AVATAR_COLORS) as AvatarColor[]) {
    const v = r[key];
    out[key] = typeof v === 'number' && Math.floor(v) === v && v >= 0 && v < AVATAR_COLORS[key] ? v : 0;
  }
  return out as unknown as AvatarLook;
}

/** Bought ids that exist and are for sale, once each. */
export function normalizeWardrobe(raw: unknown): string[] {
  const out: string[] = [];
  if (!Array.isArray(raw)) return out;
  for (const id of raw) {
    const it = typeof id === 'string' ? avatarItem(id) : null;
    if (it && it.price > 0 && out.indexOf(it.id) < 0) out.push(it.id);
  }
  return out;
}

/** What decides if a piece may be worn. `everything` is the owner's "all" grant (store.ts). */
export interface Closet {
  level: number;
  wardrobe: ReadonlyArray<string>;
  everything: boolean;
}

export function canWear(id: string, c: Closet): boolean {
  const it = avatarItem(id);
  if (!it) return false;
  if (c.everything) return true;
  if (it.price > 0) return c.wardrobe.indexOf(id) >= 0;
  return c.level >= it.level;
}

export function wearable(c: Closet): string[] {
  return AVATAR_ITEMS.filter((it) => canWear(it.id, c)).map((it) => it.id);
}

/** The first piece of `look` the player may not wear, or ''. */
export function lockedPiece(look: AvatarLook, c: Closet): string {
  for (const slot of AVATAR_SLOTS) if (!canWear(look[slot], c)) return look[slot];
  return '';
}

/** The look others see: a piece no longer allowed (a grant taken back) is left out. */
export function allowedLook(look: AvatarLook | null, c: Closet): AvatarLook | null {
  if (!look) return null;
  const out = { ...look };
  for (const slot of AVATAR_SLOTS) if (!canWear(out[slot], c)) out[slot] = defaultOf(slot);
  return out;
}

/** A price after the operator's percentage (Remote Config avatarPricePercent), to the nearest 5. */
export function priceOf(it: AvatarItem, percent: number): number {
  if (it.price <= 0) return 0;
  return Math.max(5, Math.round((it.price * percent) / 500) * 5);
}

export interface AvatarRow extends AvatarItem {
  owned: boolean;
}

export function avatarCatalog(c: Closet, percent: number): AvatarRow[] {
  return AVATAR_ITEMS.map((it) => ({ ...it, price: priceOf(it, percent), owned: canWear(it.id, c) }));
}

/** Pieces that levels after `from` up to `to` unlock, for the earnings report. */
export function levelPieces(from: number, to: number): string[] {
  return AVATAR_ITEMS.filter((it) => it.level > from && it.level <= to).map((it) => it.id);
}

/** Why `id` cannot be bought, or ''. `seen` is the price the player was shown. */
export function buyProblem(id: string, seen: number, coinsHeld: number, percent: number, c: Closet): string {
  const it = avatarItem(id);
  if (!it || it.price <= 0) return 'not for sale';
  if (canWear(id, c)) return 'already owned';
  const price = priceOf(it, percent);
  // WHY: a price raised since the wardrobe was opened must not be charged unseen.
  if (seen < price) return 'price changed';
  if (coinsHeld < price) return 'not enough coins';
  return '';
}
