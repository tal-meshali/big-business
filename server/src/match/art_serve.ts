/** Which stored pictures a player may load (the get_card_art RPC). */
import { deckHashes } from './designer';
import { readArt, readDecks } from './designer_store';
import { pictureHashes } from './founder';
import { readCompanies } from './founder_store';

/** Every picture in the player's decks and companies; only an upload puts one there. */
function ownHashes(nk: nkruntime.Nakama, userId: string): string[] {
  const out = pictureHashes(readCompanies(nk, userId).row);
  for (const d of readDecks(nk, userId).row.decks) for (const h of deckHashes(d)) out.push(h);
  return out;
}

/**
 * The base64 pictures behind `hashes` that this player may see: approved
 * ones, and those waiting for review that they uploaded. Others are left out.
 */
export function servedArt(nk: nkruntime.Nakama, userId: string, hashes: ReadonlyArray<string>): { [hash: string]: string } {
  const arts = readArt(nk, hashes);
  const out: { [hash: string]: string } = {};
  // WHY not only the row's owner: one picture uploaded by two accounts is one
  // row under the first; it is in the second one's deck or companies too.
  let mine: string[] | null = null;
  for (const h of hashes) {
    const a = arts[h];
    if (!a || !a.art.data || a.art.status === 'rejected') continue;
    if (a.art.status === 'pending' && a.art.owner !== userId) {
      mine = mine || ownHashes(nk, userId);
      if (mine.indexOf(h) < 0) continue;
    }
    out[h] = a.art.data;
  }
  return out;
}
