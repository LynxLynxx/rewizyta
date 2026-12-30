import { timingSafeEqual } from 'node:crypto';

/**
 * Whether the request carries `Authorization: Bearer <secret>`. Compares
 * digests, so the time taken tells nothing about the secret, not even its length.
 */
export async function hasBearerSecret(request: Request, secret: string): Promise<boolean> {
  const authorization = request.headers.get('authorization');
  const given = authorization?.startsWith('Bearer ') ? authorization.slice('Bearer '.length) : null;
  const digest = async (value: string) =>
    new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value)));
  const matches = timingSafeEqual(await digest(given ?? ''), await digest(secret));
  return matches && given !== null;
}
