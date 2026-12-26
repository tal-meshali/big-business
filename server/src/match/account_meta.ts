/**
 * Copies of what other players may see (swag tier, avatar look) in the
 * account metadata, which Nakama's own friends list carries. Only the server
 * can write metadata.
 *
 * Known race: accountUpdateId has no version check, and set_name
 * (rpc_names.ts) also rewrites the metadata. All write rarely, and a lost key
 * comes back on the next write; a lost name flag would need two in the same
 * moment.
 */

/**
 * Sets `metadata[key]`, or drops it when `value` is empty. Writes only on a
 * change, and never throws: the copy is cosmetic, while the purchase, grant
 * or save it follows must not fail over it.
 */
export function publishKey(nk: nkruntime.Nakama, logger: nkruntime.Logger | null, userId: string, key: string, value: unknown): void {
  try {
    const account = nk.accountGetId(userId);
    const old = (account && account.user && account.user.metadata) || {};
    if (JSON.stringify(old[key] || '') === JSON.stringify(value || '')) return;
    const metadata: { [key: string]: unknown } = {};
    for (const k of Object.keys(old)) metadata[k] = old[k];
    if (value) metadata[key] = value;
    else delete metadata[key];
    nk.accountUpdateId(userId, null, null, null, null, null, null, metadata);
  } catch (e) {
    if (logger) logger.warn('metadata %s update failed for %s: %s', key, userId, String(e));
  }
}
