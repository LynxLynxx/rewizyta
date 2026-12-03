import { type Answer, type GetClaims, signedInUser } from '../_shared/auth.ts';
import { json, readOptionalJsonObject } from '../_shared/http.ts';

export interface DeleteDeps {
  getClaims: GetClaims;
  /** `delete_account(p_user_id, p_reason)` with the service role: one transaction. */
  deleteAccountData: (userId: string, reason: string | null) => Promise<Answer<unknown>>;
  /** `auth.admin.deleteUser(userId)` with the service role. */
  deleteAuthUser: (userId: string) => Promise<Answer<unknown>>;
  now?: () => Date;
  log?: (message: string) => void;
}

/** How recent the password sign-in behind the token must be. */
export const reauthenticationSeconds = 5 * 60;

/**
 * `POST` with the access token of a password sign-in from the last five
 * minutes, and optionally `{"reason": "<at most 200 characters>"}` (docs/TRD.md,
 * "Account export and deletion"). Deletes the account:
 *
 * 1. `delete_account` in one transaction: pending reminders cancelled, the
 *    user's rows in every synced table hard-deleted, the Vault key dropped,
 *    `account_deletions` written;
 * 2. then the auth user, which signs every device out (their access tokens
 *    stay valid until they expire, with nothing left to reach).
 *
 * Answers `{status: 'deleted'}` only after both. Both steps are safe to
 * repeat, so after a failure the app calls again; a user already gone counts
 * as deleted.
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

      const data = await deps.deleteAccountData(user.id, reason);
      if (data.error) throw new Error(`delete_account: ${data.error.message}`);

      const auth = await deps.deleteAuthUser(user.id);
      if (auth.error && auth.error.status !== 404) throw new Error(`deleteUser: ${auth.error.message}`);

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
