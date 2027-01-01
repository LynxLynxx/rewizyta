import { type Answer, type GetClaims, signedInUser } from '../_shared/auth.ts';
import { EmailGatewayError } from '../_shared/email/email_gateway.ts';
import { json, readOptionalJsonObject } from '../_shared/http.ts';

export interface DeleteDeps {
  getClaims: GetClaims;
  /** The account's address when this call deleted it, otherwise null. */
  deleteAccount: (userId: string, reason: string | null) => Promise<Answer<string>>;
  sendConfirmation: ((email: string) => Promise<void>) | null;
  deleteAnalytics: ((userId: string) => Promise<void>) | null;
  /** Work that goes on after the answer: EdgeRuntime.waitUntil. */
  background: (work: Promise<void>) => void;
  now?: () => Date;
  log?: (message: string) => void;
}

/** How recent the password sign-in behind the token must be. */
export const reauthenticationSeconds = 5 * 60;

/**
 * The app's answers to "why are you leaving". Codes, never free text, which
 * could carry personal data into `account_deletions`, kept for good. Its check
 * constraint (supabase/schemas/account/account_tables.sql) holds the same list
 * plus the operator's `email_request`; a code goes there first.
 */
export const deletionReasons: readonly string[] = [
  'no_longer_needed',
  'missing_feature',
  'too_expensive',
  'switched_app',
  'other',
];

/**
 * `POST` with the access token of a password sign-in from the last five
 * minutes, and optionally `{"reason": "<one of deletionReasons>"}` (docs/TRD.md,
 * "Account export and deletion"). Deletes the account, the auth user included,
 * in the one transaction of `delete_account` (supabase/schemas/account/),
 * then, in the background and independently of each other, mails the
 * confirmation (mail.ts) and deletes the account's analytics (posthog.ts), one
 * try each. The mail needs an address from the deletion; the analytics delete
 * runs after every successful call, so a repeated call tries it again.
 * Answers `{status: 'deleted'}` only after it commits. It is safe to repeat,
 * so after a failure or a lost answer the app calls again.
 */
export function createDeleteHandler(deps: DeleteDeps): (request: Request) => Promise<Response> {
  const log = deps.log ?? console.error;
  const now = deps.now ?? (() => new Date());

  // Nothing here may fail or delay the answer: the deletion has committed. The
  // log line names the vendor's status, never the error's text, which may quote
  // the address.
  const confirm = (email: string) => {
    const send = deps.sendConfirmation;
    if (send === null) return;
    const failed = (error: unknown) => {
      const status = error instanceof EmailGatewayError && error.vendorStatus ? `: ${error.vendorStatus}` : '';
      log(`delete-account: confirmation mail not sent${status}`);
    };
    try {
      deps.background((async () => await send(email))().catch(failed));
    } catch (error) {
      failed(error);
    }
  };

  // Like [confirm]; the line names the account, so the operator can repeat it by hand.
  const eraseAnalytics = (userId: string) => {
    const erase = deps.deleteAnalytics;
    if (erase === null) return;
    const failed = () => log(`delete-account: PostHog did not delete ${userId}`);
    try {
      deps.background((async () => await erase(userId))().catch(failed));
    } catch {
      failed();
    }
  };

  return async (request) => {
    if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
    try {
      const user = await signedInUser(request, deps.getClaims);
      if (user === null) return json({ error: 'unauthorized' }, 401);
      if (!isRecentPasswordSignIn(user.claims, now())) return json({ error: 'reauthentication_required' }, 403);

      const body = await readOptionalJsonObject(request);
      const reason = body?.reason ?? null;
      if (body === null || (reason !== null && (typeof reason !== 'string' || !deletionReasons.includes(reason)))) {
        return json({ error: 'invalid_request' }, 400);
      }

      const { data: email, error } = await deps.deleteAccount(user.id, reason);
      if (error) throw new Error(`delete_account: ${error.message}`);
      if (typeof email === 'string' && email !== '') confirm(email);
      eraseAnalytics(user.id);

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
