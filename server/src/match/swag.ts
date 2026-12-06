/**
 * Swag on the avatar (docs/design/engagement-plan.md "swag"): Founder shows
 * a crown and a gold ring, Designer a paint brush and a blue ring, wherever
 * the player's avatar appears, for everyone to see.
 *
 * WHY in the account metadata: other players read it from places the
 * server does not answer itself, such as Nakama's friends list, and only
 * the server can write metadata. The match reads ownership directly
 * (readSwag), so a table never depends on the copy being fresh.
 *
 * Known race: accountUpdateId has no version check, and set_name
 * (rpc_names.ts) also rewrites the metadata. Both write rarely (here only
 * when the tier changes), and a lost swag key comes back on the next
 * get_profile; a lost name flag would need the two in the same moment.
 */
import { readOwned } from './purchases';
import { swagTier, type SwagTier } from './store';

export const SWAG_KEY = 'swag';

/** The player's tier from what they own now; '' when the row cannot be read. */
export function readSwag(nk: nkruntime.Nakama, userId: string): SwagTier {
  try {
    return swagTier(readOwned(nk, userId).owned);
  } catch (e) {
    return '';
  }
}

/**
 * Keeps metadata.swag in step with `owned`. Writes only on a change, and
 * never throws: a failed write leaves the old mark until the next profile
 * load, which is cosmetic, while a purchase or grant must not fail over it.
 */
export function publishSwag(nk: nkruntime.Nakama, logger: nkruntime.Logger | null, userId: string, owned: ReadonlyArray<string>): SwagTier {
  const tier = swagTier(owned);
  try {
    const account = nk.accountGetId(userId);
    const old = (account && account.user && account.user.metadata) || {};
    if ((old[SWAG_KEY] || '') === tier) return tier;
    const metadata: { [key: string]: unknown } = {};
    for (const k of Object.keys(old)) metadata[k] = old[k];
    if (tier) metadata[SWAG_KEY] = tier;
    else delete metadata[SWAG_KEY];
    nk.accountUpdateId(userId, null, null, null, null, null, null, metadata);
  } catch (e) {
    if (logger) logger.warn('swag update failed for %s: %s', userId, String(e));
  }
  return tier;
}
