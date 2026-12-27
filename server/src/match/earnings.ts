/**
 * The earnings receipt: what a finished game paid one player. The server
 * builds it (awards.ts settleGame) and sends it as OP_EARNINGS; the client
 * draws it as the earnings report (client/scripts/ui/earnings_report.gd).
 * Types only.
 *
 * WHY not in protocol.ts with the other payloads: that file is imported by
 * nearly every module, and the graph check caps how much one file holds.
 */

/** One XP line of the earnings report, in the order the client lists them. */
export interface EarningsLine {
  /** `capital`: XP for final capital. `finish`: for finishing. `quest`: a quest this game completed. */
  kind: 'capital' | 'finish' | 'quest';
  xp: number;
  /** Quest lines: the quest's text. */
  text?: string;
}

/** A quest this game moved but did not finish, for the report's "next" rows. */
export interface EarningsQuest {
  id: string;
  text: string;
  progress: number;
  target: number;
  xp: number;
  weekly: boolean;
}

/**
 * OP_EARNINGS payload: the receipt for one player's finished game (plan
 * section 4). Everything is computed on the server; the client only draws it.
 */
export interface EarningsMessage {
  /** Finishing place and the number of seats. */
  rank: number;
  seats: number;
  /** Final capital: bronze plus three per gold coin. */
  capital: number;
  /** XP per coin the capital line was paid at (halved against only bots). */
  rate: number;
  /** true when no other person played, so the game paid half. */
  botsOnly: boolean;
  lines: EarningsLine[];
  /** Sum of the lines. */
  xp: number;
  xpBefore: number;
  xpAfter: number;
  levelBefore: number;
  levelAfter: number;
  /** Season points this game added (0 against only bots). */
  seasonPoints: number;
  /** Quests still open (quests.ts openQuests): those this game moved first, then the nearest to done. */
  quests: EarningsQuest[];
  /** Track cosmetics this game unlocked (ids from cosmetics.ts). */
  unlocked: string[];
  /** Coins this game paid, the levels it gained included (decision D33). */
  coins: number;
  /** Coins the player has now. */
  coinsAfter: number;
  /** Avatar pieces the levels gained unlocked (ids from avatar.ts). */
  pieces: string[];
}
