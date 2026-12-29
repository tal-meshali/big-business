/**
 * The look a room shows: custom card art (Designer), the host's own
 * companies (Founder) and, in a Plus host's
 * private room, the host's card back and table felt for every seat ("the
 * host unlocks the table"). Chosen once when the game starts and sent to the
 * seats as OP_DECK, and again to anyone rejoining. A game whose only human
 * is one player (bots fill the rest) shows that player's look the same way.
 *
 * The look has two versions: others get approved pictures only, its owner
 * also gets their own pictures that still wait for review. WHY: review
 * protects other people; hiding a player's own photo from them only looks
 * broken.
 *
 * WHY private rooms and the host by default (decision D5, research 05
 * section 4): players there chose to play together, it keeps the moderation
 * surface small, and quick play and the tutorial look the same for everyone.
 * Plus members may also opt their deck into quick play; there it only goes
 * to players who said they are 13 or older, and the client shows it only if
 * that player turned public custom cards on.
 */
import { availableCosmetics, dropUnavailable } from './cosmetics';
import { AGE_BRACKETS, deckHashes, deckManifest, STRIKES_TO_BAN } from './designer';
import { designerAccess, readArt, readDecks, readStanding, type ArtRow } from './designer_store';
import { companiesManifest, pictureHashes } from './founder';
import { ownsFounder, readCompanies } from './founder_store';
import { loadProfile } from './profile';
import { OP_DECK, type DeckMessage } from './protocol';
import { readOwned } from './purchases';
import { readRemoteConfig } from './rpc_config';
import { send, type MatchState } from './state';

/** Which pictures show: approved ones, and with `own` (the owner looking) those waiting for review too. */
function shows(arts: { [hash: string]: { art: ArtRow } }, own: boolean): (hash: string) => boolean {
  return (h) => !!arts[h] && (arts[h].art.status === 'approved' || (own && arts[h].art.status === 'pending'));
}

/** The player's active deck as a table shows it (`own`: to the player themself), or null. */
function activeDeck(nk: nkruntime.Nakama, userId: string, needPublic: boolean, own: boolean): DeckMessage | null {
  if (!designerAccess(nk, userId).designer) return null;
  if (readStanding(nk, userId).standing.strikes >= STRIKES_TO_BAN) return null;
  const row = readDecks(nk, userId).row;
  if (needPublic && !row.public) return null;
  const deck = row.decks[row.active];
  if (!deck) return null;
  const arts = readArt(nk, deckHashes(deck));
  const shown = deckManifest(deck, shows(arts, own));
  return shown ? { owner: userId, back: shown.back, art: shown.art } : null;
}

/** The host's deck for their game, or null for the standard cards. */
export function hostDeck(nk: nkruntime.Nakama, hostId: string, own = false): DeckMessage | null {
  if (!readRemoteConfig(nk).designerEnabled) return null;
  return activeDeck(nk, hostId, false, own);
}

/**
 * The host's custom companies for their game (Founder), with only the logo
 * pictures the viewer may see, or null for the standard companies.
 */
export function hostCompanies(nk: nkruntime.Nakama, hostId: string, own = false): DeckMessage['companies'] | null {
  if (!readRemoteConfig(nk).companiesEnabled || !ownsFounder(nk, hostId)) return null;
  if (readStanding(nk, hostId).standing.strikes >= STRIKES_TO_BAN) return null;
  const row = readCompanies(nk, hostId).row;
  const arts = readArt(nk, pictureHashes(row));
  return companiesManifest(row, shows(arts, own));
}

/**
 * A Plus host's equipped card back and felt, so every seat sees them
 * (only skins the host may still use), or null without Plus.
 */
export function hostSkins(nk: nkruntime.Nakama, hostId: string): { cardBack: string; table: string } | null {
  if (!designerAccess(nk, hostId).plus) return null;
  const p = loadProfile(nk, hostId).progress;
  return dropUnavailable(p.equipped, availableCosmetics(p.trackXp, readOwned(nk, hostId).owned));
}

/**
 * Everything `hostId` brings to a table they host, or null for the standard
 * look. `own`: as they see it themself, with pictures still under review.
 */
export function hostLook(nk: nkruntime.Nakama, hostId: string, own: boolean): DeckMessage | null {
  const deck = hostDeck(nk, hostId, own);
  const skins = hostSkins(nk, hostId);
  const companies = hostCompanies(nk, hostId, own);
  if (!deck && !skins && !companies) return null;
  return { ...(deck || { owner: hostId, back: null, art: [null, null, null, null, null, null] }), ...(skins || {}), ...(companies ? { companies } : {}) };
}

/** The first seated Plus member (seat order) who opted their deck into quick play. */
export function publicDeck(nk: nkruntime.Nakama, seatIds: ReadonlyArray<string>): DeckMessage | null {
  if (!readRemoteConfig(nk).designerEnabled) return null;
  for (const id of seatIds) {
    if (id.startsWith('bot:') || !designerAccess(nk, id).plus) continue;
    const deck = activeDeck(nk, id, true, false);
    if (deck) return { ...deck, public: true };
  }
  return null;
}

/**
 * Picks the room's look at game start. Never throws; on any failure the
 * room plays with the standard cards.
 */
export function chooseRoomDeck(s: MatchState, nk: nkruntime.Nakama, logger: nkruntime.Logger): void {
  const had = !!s.customDeck || !!s.ownLook;
  s.customDeck = null;
  s.ownLook = null;
  try {
    pickRoomDeck(s, nk);
  } catch (e) {
    logger.warn('room look failed: %s', String(e));
  }
  // WHY: a rematch in the same room whose host switched the look off (or was
  // reset by a moderator) must not keep showing the last game's look.
  s.clearLook = had;
}

function pickRoomDeck(s: MatchState, nk: nkruntime.Nakama): void {
  if (!s.game || s.params.tutorial) return;
  const humans = Object.keys(s.seatByUser);
  // A game against bots only is its one player's own, however it was started.
  const host = s.params.isPrivate ? s.params.hostId : humans.length === 1 ? humans[0] : undefined;
  if (host && s.seatByUser[host] !== undefined) {
    const shown = hostLook(nk, host, false);
    // WHY public: outside a private room only friends watching get this one,
    // and the quick play rules hold for them (13 or older, and opted in).
    s.customDeck = shown && !s.params.isPrivate ? { ...shown, public: true } : shown;
    const own = hostLook(nk, host, true);
    // Only when it differs: otherwise one message serves every seat.
    s.ownLook = JSON.stringify(own) === JSON.stringify(s.customDeck) ? null : own;
  } else if (!s.params.isPrivate) {
    s.customDeck = publicDeck(nk, s.game.seats.map((seat) => seat.id));
  }
}

/** True when this player said they are 13 or older (public custom decks). */
function oldEnoughForPublic(nk: nkruntime.Nakama, userId: string): boolean {
  return AGE_BRACKETS.indexOf(readStanding(nk, userId).standing.ageBracket) >= 1;
}

/** Sends each of `to` (every presence when omitted) the room's look, when there is one. */
export function sendDeck(s: MatchState, nk: nkruntime.Nakama, dispatcher: nkruntime.MatchDispatcher, to?: nkruntime.Presence[]): void {
  const own = s.ownLook || null;
  const targets = to || Object.keys(s.presences).map((id) => s.presences[id] as nkruntime.Presence);
  sendLook(s, nk, dispatcher, own, targets.filter((p) => own !== null && p.userId === own.owner), !!to);
  sendLook(s, nk, dispatcher, s.customDeck, targets.filter((p) => own === null || p.userId !== own.owner), !!to);
  if (!to) s.clearLook = false;
}

function sendLook(s: MatchState, nk: nkruntime.Nakama, dispatcher: nkruntime.MatchDispatcher, deck: DeckMessage | null, to: nkruntime.Presence[], joining: boolean): void {
  let targets = to;
  if (deck && deck.public) {
    targets = targets.filter((p) => {
      try {
        return oldEnoughForPublic(nk, p.userId);
      } catch (e) {
        return false;
      }
    });
  }
  if (targets.length === 0) return;
  // An empty look tells the seats to go back to the standard one. Someone
  // rejoining gets it too (their client may still hold the last game's look).
  if (deck) send(dispatcher, OP_DECK, deck, targets);
  else if (joining || s.clearLook) send(dispatcher, OP_DECK, {}, targets);
}
