import { type GetClaims, signedInUser } from '../_shared/auth.ts';
import { json, readJsonObject } from '../_shared/http.ts';

/** `redeem_promo`'s answer. */
export interface Redemption {
  status: string;
  paid_until: string | null;
}

export interface RedeemDeps {
  getClaims: GetClaims;
  /** `redeem_promo(p_user_id, p_code)` with the service role: one transaction. */
  redeem: (userId: string, code: string) => Promise<{ data: Redemption | null; error: { code?: string } | null }>;
  log?: (message: string) => void;
}

/** The answer to each status of `redeem_promo` that pays nothing. */
const refusals: Record<string, number> = {
  unknown_code: 404,
  code_used: 409,
  unconfirmed: 409,
  account_redeemed: 409,
  rate_limited: 429,
};

/**
 * The stored form (`REWI-XXXX-XXXX`) of a code as a person typed it, or null
 * when it cannot be one. Case, spaces and dashes do not matter, `REWI` may be
 * left out, and `O`, `I` and `L`, which codes never hold, read as `0` and `1`.
 * The alphabet is the one of `waitlist_promo_code()`
 * (supabase/schemas/waitlist/waitlist_functions.sql).
 */
export function normalizePromoCode(input: string): string | null {
  const code = input.toUpperCase()
    .replace(/[^\p{L}\p{N}]/gu, '')
    .replace(/^REWI/, '')
    .replaceAll('O', '0')
    .replace(/[IL]/g, '1');
  return /^[0-9BCDFGHJKMNPQRSTVWXYZ]{8}$/.test(code) ? `REWI-${code.slice(0, 4)}-${code.slice(4)}` : null;
}

/**
 * `POST {"code": "<as typed>"}` with the user's access token (docs/TRD.md,
 * "E-mail: auth, waitlist and unsubscribe", "Promo code"). Pays the code out to
 * the caller and answers `{status: 'redeemed', paid_until}`; the same account
 * may repeat it while the code's row exists, so after a lost answer the app calls again.
 *
 * The log gets fixed text and a database error code only: an error's message
 * may echo the input, and the code must not reach a log.
 */
export function createRedeemHandler(deps: RedeemDeps): (request: Request) => Promise<Response> {
  const log = deps.log ?? console.error;

  return async (request) => {
    if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
    try {
      const user = await signedInUser(request, deps.getClaims);
      if (user === null) return json({ error: 'unauthorized' }, 401);

      const body = await readJsonObject(request);
      if (typeof body?.code !== 'string') return json({ error: 'invalid_request' }, 400);
      const code = normalizePromoCode(body.code);
      if (code === null) return json({ error: 'unknown_code' }, 404);

      const { data, error } = await deps.redeem(user.id, code);
      if (data?.status === 'redeemed') return json({ status: 'redeemed', paid_until: data.paid_until }, 200);
      if (data && Object.hasOwn(refusals, data.status)) return json({ error: data.status }, refusals[data.status]);

      log(`redeem-promo: redeem_promo failed (${error?.code || 'no code'})`);
      return json({ error: 'server_error' }, 500);
    } catch {
      log('redeem-promo: request failed');
      return json({ error: 'server_error' }, 500);
    }
  };
}
