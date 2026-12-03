import { type Answer, type GetClaims, signedInUser } from '../_shared/auth.ts';
import { json, readOptionalJsonObject } from '../_shared/http.ts';

export interface DeleteDeps {
  getClaims: GetClaims;
  /** `delete_account(p_user_id, p_reason)` with the service role: one transaction. */
  deleteAccount: (userId: string, reason: string | null) => Promise<Answer<unknown>>;
  now?: () => Date;
  log?: (message: string) => void;
}

/** How recent the password sign-in behind the token must be. */
export const reauthenticationSeconds = 5 * 60;

/**
 * `POST` with the access token of a password sign-in from the last five
 * minutes, and optionally `{"reason": "<at most 200 characters>"}` (docs/TRD.md,
 * "Account export and deletion"). Deletes the account with `delete_account`, in
 * one transaction:
 *
 * - pending reminders are cancelled;
 * - the user's rows in every synced table are hard-deleted;
 * - the Vault key is dropped;
 * - the user's audit log entries go;
 * - the auth user goes, which signs every device out (their access tokens stay
 *   valid until they expire, with nothing left to reach);
 * - `account_deletions` is written.
 *
 * Answers `{status: 'deleted'}` only after the transaction commits. It is safe
 * to repeat, so after a failure or a lost answer the app calls again.
 */
export function createDeleteHandler(deps: DeleteDeps): (request: Request) => Promise<Response> {
  const log = deps.log ?? console.error;
  const now = deps.now ?? (() => new Date());

  return async (request) => {
    if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
    try {
      const user = await signedInUser(request, deps.getClaims);
      if (user === null) return json({ error: 'unauthorized' }, 401);
      if (!isRecentPasswordSignIn(user.claims, now())) return json({ error: 'reauthentication_required' }, 403);

      const body = await readOptionalJsonObject(request);
      const reason = body?.reason ?? null;
      if (body === null || (reason !== null && (typeof reason !== 'string' || reason.length > 200))) {
        return json({ error: 'invalid_request' }, 400);
      }

      const { error } = await deps.deleteAccount(user.id, reason);
      if (error) throw new Error(`delete_account: ${error.message}`);

      return json({ status: 'deleted' }, 200);
    } catch (error) {
      log(`delete-account: ${error instanceof Error ? error.message : error}`);
      return json({ error: 'server_error' }, 500);
    }
  };
}

/**
 * True when the token's `amr` holds a `password` sign-in from the last
 * [reauthenticationSeconds]. `amr` and not `iat`: a refresh issues a new `iat`
 * but keeps each method's original timestamp (checked locally), so only `amr`
 * tells a password typed just now from a session kept alive for weeks. A
 * timestamp slightly ahead of this clock passes. No `amr`, or a malformed
 * one, fails.
 */
export function isRecentPasswordSignIn(claims: Record<string, unknown>, now: Date): boolean {
  const amr = claims.amr;
  if (!Array.isArray(amr)) return false;
  const nowSeconds = now.getTime() / 1000;
  return amr.some((entry) =>
    entry?.method === 'password' && typeof entry.timestamp === 'number' &&
    nowSeconds - entry.timestamp <= reauthenticationSeconds
  );
}
