import { timingSafeEqual } from 'node:crypto';

/**
 * Whether [given] is [secret]. Compares digests, so the time taken tells nothing
 * about the secret, not even its length.
 */
export async function isSecret(given: string, secret: string): Promise<boolean> {
  const digest = async (value: string) =>
    new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value)));
  return timingSafeEqual(await digest(given), await digest(secret));
}

/** Whether the request carries `Authorization: Bearer <secret>`, compared with [isSecret]. */
export async function hasBearerSecret(request: Request, secret: string): Promise<boolean> {
  const authorization = request.headers.get('authorization');
  const given = authorization?.startsWith('Bearer ') ? authorization.slice('Bearer '.length) : null;
  const matches = await isSecret(given ?? '', secret);
  return matches && given !== null;
}
