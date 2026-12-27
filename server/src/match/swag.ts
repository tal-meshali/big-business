/**
 * Swag on the avatar (docs/design/engagement-plan.md "swag"): Founder shows
 * a crown and a gold ring, Designer a paint brush and a blue ring, wherever
 * the player's avatar appears, for everyone to see.
 *
 * WHY in the account metadata: other players read it from places the
 * server does not answer itself, such as Nakama's friends list, and only
 * the server can write metadata. The match reads ownership directly
 * (views.ts noteSwag), so a table never depends on the copy being fresh.
 */
import { publishKey } from './account_meta';
import { swagTier, type SwagTier } from './store';

export const SWAG_KEY = 'swag';

/** Keeps metadata.swag in step with `owned` (account_meta.ts: only on a change, never throws). */
export function publishSwag(nk: nkruntime.Nakama, logger: nkruntime.Logger | null, userId: string, owned: ReadonlyArray<string>): SwagTier {
  const tier = swagTier(owned);
  publishKey(nk, logger, userId, SWAG_KEY, tier);
  return tier;
}
