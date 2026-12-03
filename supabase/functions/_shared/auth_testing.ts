// Test doubles for the functions a signed-in user calls. Not imported by any function.
import type { GetClaims } from './auth.ts';

export const userId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
export const now = new Date('2026-12-03T12:00:00Z');
export const nowSeconds = now.getTime() / 1000;

/** The claims of a user who signed in with the password [secondsAgo] ago. */
export function userClaims(secondsAgo = 10): Record<string, unknown> {
  return {
    sub: userId,
    role: 'authenticated',
    is_anonymous: false,
    iat: nowSeconds,
    amr: [{ method: 'password', timestamp: nowSeconds - secondsAgo }],
  };
}

/** A [GetClaims] that knows the tokens in [tokens]; any other token is invalid (400). */
export function fakeGetClaims(tokens: Record<string, Record<string, unknown>>): GetClaims & { calls: string[] } {
  const calls: string[] = [];
  const getClaims = (token: string) => {
    calls.push(token);
    const claims = tokens[token];
    return Promise.resolve(
      claims === undefined
        ? { data: null, error: { message: 'invalid JWT', status: 400 } }
        : { data: { claims }, error: null },
    );
  };
  return Object.assign(getClaims, { calls });
}

/** A POST as the app sends it: the bearer token and an optional JSON body. */
export function post(url: string, token: string | null, body?: unknown): Request {
  const headers: Record<string, string> = {};
  if (token !== null) headers.authorization = `Bearer ${token}`;
  if (body !== undefined) headers['content-type'] = 'application/json';
  return new Request(url, {
    method: 'POST',
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
}
