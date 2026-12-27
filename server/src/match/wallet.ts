/**
 * Coins (decision D33): the one balance, `coins` in the profile row. Playing
 * pays into it, avatar pieces are paid from it, and coin stacks bought in the
 * stores are added to it. Every change of the balance goes through addCoins;
 * changeCoins also stores it, together with any record that must land in the
 * same moment (a store transaction id), so nothing is ever paid twice.
 */
import { loadProfile } from './profile';
import { PROFILE_COLLECTION, PROFILE_KEY, addCoins } from './progression';

/** Tries at the versioned write before giving up. */
const TRIES = 4;

/**
 * Adds `delta` coins (negative to take) to `userId` and writes the rows in
 * `also` in the same storage batch: all of it lands, or none. With `spend`
 * the balance must cover the amount; without it a refund may take the
 * balance below zero. Returns false when nothing was stored: too few coins,
 * or the batch kept being refused (a row in `also` with version '*' already
 * exists, or the storage is down).
 */
export function changeCoins(nk: nkruntime.Nakama, userId: string, delta: number, also: nkruntime.StorageWriteRequest[] = [], spend = false): boolean {
  for (let attempt = 0; attempt < TRIES; attempt++) {
    const row = loadProfile(nk, userId);
    if (spend && row.progress.coins + delta < 0) return false;
    const value = addCoins(row.progress, delta);
    try {
      nk.storageWrite([
        { collection: PROFILE_COLLECTION, key: PROFILE_KEY, userId, value, version: row.version === null ? '*' : row.version, permissionRead: 1, permissionWrite: 0 } as nkruntime.StorageWriteRequest,
      ].concat(also));
      return true;
    } catch (e) {
      // The profile moved since the read, or a row in `also` is already there.
    }
  }
  return false;
}
