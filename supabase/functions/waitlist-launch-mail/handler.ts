import { timingSafeEqual } from 'node:crypto';
import { type EmailGateway, EmailGatewayError } from '../_shared/email/email_gateway.ts';
import { json, readOptionalJsonObject } from '../_shared/http.ts';
import type { WaitlistConfig } from '../_shared/waitlist/config.ts';
import { launchMail, mailLinks } from '../_shared/waitlist/mails.ts';
import type { LaunchRecipient, WaitlistStore } from '../_shared/waitlist/waitlist_store.ts';

export interface LaunchMailDeps {
  store: WaitlistStore;
  email: EmailGateway;
  config: WaitlistConfig;
  /** What the caller sends as `Authorization: Bearer <secret>`. */
  secret: string;
  log?: (message: string) => void;
  /** Milliseconds, for the time budget. */
  now?: () => number;
}

export interface LaunchMailResponse {
  sent: number;
  /** Mails the provider refused for good, or accepted without saying so properly. */
  failed: number;
  /** The run gave up early: the provider looked at fault, or the time was up. */
  stopped: boolean;
  /** No address is left. */
  done: boolean;
}

const defaultLimit = 50;
const maxLimit = 100;

/** This many refusals with no sent mail between them point at the provider, not the addresses. */
const failuresToStop = 3;

/** No claim after this long, so the run ends and releases before the platform cuts it off. */
const timeBudgetMs = 100_000;

/**
 * `POST {limit?}` from the owner: claims one address, sends it the launch mail,
 * and repeats up to `limit` times. Logs hold row ids, counts and database
 * errors only, never anything from a recipient or the mail provider.
 */
export function createLaunchMailHandler(deps: LaunchMailDeps): (request: Request) => Promise<Response> {
  const log = deps.log ?? console.log;

  return async (request) => {
    if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
    if (!await isSecret(request.headers.get('authorization'), deps.secret)) {
      return json({ error: 'unauthorized' }, 401);
    }

    const body = await readOptionalJsonObject(request);
    if (body === null) return json({ error: 'invalid_request' }, 400);
    const limit = body.limit === undefined ? defaultLimit : body.limit;
    if (typeof limit !== 'number' || !Number.isInteger(limit) || limit < 1 || limit > maxLimit) {
      return json({ error: 'invalid_request' }, 400);
    }

    return await run(deps, limit, log);
  };
}

async function run(deps: LaunchMailDeps, limit: number, log: (message: string) => void): Promise<Response> {
  let sent = 0;
  let failed = 0;
  let stopped = false;
  let broken = false;
  let empty = false;
  // Released only after the loop: a claim takes the oldest unmarked row, so a
  // released one would come straight back.
  const release: string[] = [];
  // Refused for good since the last sent mail. A later sent mail leaves them
  // marked; otherwise they are released too.
  let refused: string[] = [];
  const now = deps.now ?? Date.now;
  const startedAt = now();

  while (sent + failed < limit) {
    if (now() - startedAt >= timeBudgetMs) {
      log('waitlist-launch-mail: time is up');
      stopped = true;
      break;
    }

    let recipient: LaunchRecipient | null;
    try {
      recipient = await deps.store.claimLaunchMail();
    } catch (error) {
      log(`waitlist-launch-mail: claim failed: ${databaseError(error)}`);
      broken = true;
      break;
    }
    if (recipient === null) {
      empty = true;
      break;
    }

    // If the run is cut off, the last of these lines names the address in flight.
    log(`waitlist-launch-mail: sending ${recipient.id}`);
    try {
      await send(deps, recipient);
    } catch (error) {
      if (!(error instanceof EmailGatewayError)) {
        // The mail may have gone out, so the address stays marked: nobody gets it twice.
        log(`waitlist-launch-mail: unknown send error, ${recipient.id} stays marked`);
        broken = true;
        break;
      }
      if (error.maybeSent) {
        log(`waitlist-launch-mail: ${recipient.id} may have been sent, stays marked`);
        failed++;
        stopped = true;
        break;
      }
      log(`waitlist-launch-mail: ${recipient.id} not sent (${error.retryable ? 'retryable' : 'permanent'})`);
      if (error.retryable) {
        release.push(recipient.id);
        stopped = true;
        break;
      }
      failed++;
      refused.push(recipient.id);
      if (refused.length === failuresToStop) {
        stopped = true;
        break;
      }
      continue;
    }
    sent++;
    refused = [];
  }

  release.push(...refused);
  for (const id of release) {
    try {
      await deps.store.releaseLaunchMail(id);
    } catch (error) {
      log(`waitlist-launch-mail: release of ${id} failed: ${databaseError(error)}`);
      broken = true;
    }
  }

  log(`waitlist-launch-mail: sent ${sent}, failed ${failed}, released ${release.length}`);
  if (broken) return json({ error: 'server_error' }, 500);
  const done = empty && release.length === 0;
  return json({ sent, failed, stopped, done } satisfies LaunchMailResponse, 200);
}

async function send(deps: LaunchMailDeps, recipient: LaunchRecipient): Promise<void> {
  const links = mailLinks(deps.config, { confirm: null, unsubscribe: recipient.unsubscribeToken });
  await deps.email.send({
    from: deps.config.from,
    replyTo: deps.config.replyTo,
    to: { email: recipient.email },
    ...launchMail(recipient.promoCode, links),
    unsubscribeUrl: links.unsubscribeEndpoint,
  });
}

/** Compares digests, so the time taken tells nothing about the secret, not even its length. */
async function isSecret(authorization: string | null, secret: string): Promise<boolean> {
  const given = authorization?.startsWith('Bearer ') ? authorization.slice('Bearer '.length) : null;
  const digest = async (value: string) =>
    new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value)));
  const matches = timingSafeEqual(await digest(given ?? ''), await digest(secret));
  return matches && given !== null;
}

/** The store's errors name the SQL function and the database's reason, never an address. */
function databaseError(error: unknown): string {
  return error instanceof Error ? error.message : 'unknown error';
}
