// Test doubles shared by the waitlist handler tests. Not imported by any function.
import type { WaitlistConfig } from './config.ts';
import type { LaunchRecipient, SignupInput, SignupResult, WaitlistStore } from './waitlist_store.ts';

export const confirmToken = 'c'.repeat(43);
export const unsubscribeToken = 'u'.repeat(43);

export const testConfig: WaitlistConfig = {
  siteUrl: 'https://waitlist.example.com',
  functionsUrl: 'https://api.example.com/functions/v1',
  allowedOrigins: ['https://waitlist.example.com'],
  from: { email: 'lista@example.com', name: 'Rewizyta' },
  replyTo: { email: 'kontakt@example.com' },
  ipSalt: 'salt',
};

/** An in-memory [WaitlistStore] that records calls and answers what it is told. */
export class FakeWaitlistStore implements WaitlistStore {
  readonly signups: SignupInput[] = [];
  readonly hits: string[] = [];
  readonly confirmed: string[] = [];
  readonly unsubscribed: string[] = [];
  readonly released: string[] = [];

  signupResult: SignupResult | null = {
    status: 'created',
    mail: 'confirm',
    promoCode: 'REWI-7K3M-9QZT',
    confirmToken,
    unsubscribeToken,
  };
  /** Keys refused by [rateLimitHit]. */
  limitedKeys: string[] = [];
  /** Tokens [confirm] and [unsubscribe] know. */
  knownTokens = [confirmToken, unsubscribeToken];
  failWith: Error | null = null;
  /** Handed out by [claimLaunchMail], in order. */
  launchRecipients: LaunchRecipient[] = [];
  private readonly claimed = new Set<string>();

  signup(input: SignupInput): Promise<SignupResult | null> {
    this.signups.push(input);
    return this.answer(this.signupResult);
  }

  confirm(token: string): Promise<boolean> {
    this.confirmed.push(token);
    return this.answer(this.knownTokens.includes(token));
  }

  unsubscribe(token: string): Promise<boolean> {
    this.unsubscribed.push(token);
    return this.answer(this.knownTokens.includes(token));
  }

  rateLimitHit(key: string, _max?: number, _windowSeconds?: number): Promise<boolean> {
    this.hits.push(key);
    return this.answer(!this.limitedKeys.some((limited) => key.startsWith(limited)));
  }

  claimLaunchMail(): Promise<LaunchRecipient | null> {
    const next = this.launchRecipients.find((recipient) => !this.claimed.has(recipient.id));
    if (next !== undefined) this.claimed.add(next.id);
    return this.answer(next ?? null);
  }

  releaseLaunchMail(id: string): Promise<void> {
    this.released.push(id);
    this.claimed.delete(id);
    return this.answer(undefined);
  }

  private answer<T>(value: T): Promise<T> {
    return this.failWith === null ? Promise.resolve(value) : Promise.reject(this.failWith);
  }
}

/** A JSON POST as the waitlist page sends it. */
export function post(url: string, body: unknown, origin: string | null = testConfig.siteUrl): Request {
  const headers: Record<string, string> = { 'content-type': 'application/json' };
  if (origin !== null) headers.origin = origin;
  return new Request(url, { method: 'POST', headers, body: JSON.stringify(body) });
}
