/** Sends each connected player the view of the game its seat may see. */
import { playerView } from '../engine';
import { OP_EARNINGS, OP_VIEW, type ViewMessage } from './protocol';
import { readOwned } from './purchases';
import { readLook } from './rpc_avatar';
import { nowMs, send, type MatchState } from './state';
import { swagTier } from './store';

export function sendViews(s: MatchState, dispatcher: nkruntime.MatchDispatcher): void {
  if (!s.game) return;
  const startsInMs = Math.max(0, s.playStartsAt - nowMs());
  for (const userId in s.presences) {
    const presence = s.presences[userId];
    if (!presence) continue;
    const seat = s.seatByUser[userId];
    const view = playerView(s.game, seat === undefined ? null : seat) as ViewMessage;
    addSwag(s, view);
    view.startsInMs = startsInMs;
    // WHY: nobody may act during the get-ready countdown, so clients wait
    // on an empty legal list instead of sending moves that get rejected.
    if (startsInMs > 0) {
      view.legal = [];
      view.drawCost = null;
    }
    send(dispatcher, OP_VIEW, view, [presence]);
  }
}

/**
 * Notes the swag tier (swag.ts) of a player who joins, read from what they
 * own now, so a crown bought between games shows at the next. A row that
 * cannot be read shows none.
 */
export function noteSwag(s: MatchState, nk: nkruntime.Nakama, userId: string): void {
  if (!s.swag) s.swag = {};
  try {
    s.swag[userId] = swagTier(readOwned(nk, userId).owned);
  } catch (e) {
    s.swag[userId] = '';
  }
}

/** Notes the avatar look of a player who joins. Without one the client draws a look from their id. */
export function noteLook(s: MatchState, nk: nkruntime.Nakama, userId: string): void {
  if (!s.looks) s.looks = {};
  try {
    const look = readLook(nk, userId);
    if (look) s.looks[userId] = look;
    else delete s.looks[userId];
  } catch (e) {
    // The look noted earlier stays: a failed read must not undress anyone.
  }
}

/** Notes everything others see on a player who joins: swag and look. */
export function noteOutfit(s: MatchState, nk: nkruntime.Nakama, userId: string): void {
  noteSwag(s, nk, userId);
  noteLook(s, nk, userId);
}

/**
 * Puts each human seat's swag tier (swag.ts) and avatar look on the view,
 * beside the engine's fields: the engine stays free of shop concepts.
 */
function addSwag(s: MatchState, view: ViewMessage): void {
  const swag = s.swag || {};
  for (const seat of view.seats as Array<{ id: string; isBot: boolean; swag?: string; look?: unknown }>) {
    // WHY also on a seat a bot has taken over: the character at the table
    // must not turn into someone else in the middle of a game.
    const look = s.looks && s.looks[seat.id];
    if (look) seat.look = look;
    // WHY not on a bot: a forfeited seat keeps its player's id while a bot
    // plays it, and the crown is the player's, not the bot's.
    if (seat.isBot) continue;
    const tier = swag[seat.id];
    if (tier) seat.swag = tier;
  }
}

/**
 * Sends each connected player the earnings receipt of the finished game:
 * to everyone once the awards are written, or to `only` (a player who came
 * back while the result is still up).
 */
export function sendEarnings(s: MatchState, dispatcher: nkruntime.MatchDispatcher, only?: nkruntime.Presence[]): void {
  const targets = only || Object.keys(s.presences).map((userId) => s.presences[userId]);
  for (const presence of targets) {
    if (!presence) continue;
    const earnings = s.earnings[presence.userId];
    if (earnings) send(dispatcher, OP_EARNINGS, earnings, [presence]);
  }
}
