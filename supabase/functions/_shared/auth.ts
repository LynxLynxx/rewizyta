/**
 * The signed-in user behind a request, for the functions a user calls with
 * their own session (`export-account`, `delete-account`, `redeem-promo`).
 *
 * `verify_jwt` is on for them, but the gateway also lets through the legacy
 * anon and service-role JWTs and a request that carries only the `apikey`
 * header (checked locally on 2026-12-03), so the function verifies the caller
 * itself and takes the user id only from the verified token.
 */

/** supabase-js's answer shape: the data, or an error with its HTTP status when it has one. */
export interface Answer<T> {
  data: T | null;
  error: { message: string; status?: number } | null;
}

/** `auth.getClaims(token)`: checks the signature (against the JWKS, or with the auth server) and the expiry. */
export type GetClaims = (token: string) => Promise<Answer<{ claims: Record<string, unknown> }>>;

export interface SignedInUser {
  id: string;
  /** The access token as sent, to call the database as this user. */
  token: string;
  claims: Record<string, unknown>;
}

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function isUuid(value: unknown): value is string {
  return typeof value === 'string' && uuidPattern.test(value);
}

/**
 * The user whose valid access token the request carries, or null: no bearer
 * token, an invalid or expired one, or a token that is not a signed-in,
 * non-anonymous user's (the anon and service-role keys are not). Throws when
 * the check itself fails (the auth server or the key set out of reach), which
 * is the server's error, not the caller's.
 */
export async function signedInUser(request: Request, getClaims: GetClaims): Promise<SignedInUser | null> {
  const token = /^Bearer (\S+)$/i.exec(request.headers.get('authorization') ?? '')?.[1];
  if (token === undefined) return null;

  const { data, error } = await getClaims(token);
  if (error) {
    // 400 (malformed, expired, bad signature), 401 and 403 (the auth server
    // refused it) mean the token is not valid. Anything else, a 429 included,
    // is a check that failed, not a caller to send back to sign-in.
    if (error.status === 400 || error.status === 401 || error.status === 403) return null;
    throw new Error(`getClaims: ${error.message}`);
  }
  const claims = data?.claims;
  if (claims?.role !== 'authenticated' || claims.is_anonymous === true || !isUuid(claims.sub)) return null;
  return { id: claims.sub, token, claims };
}
