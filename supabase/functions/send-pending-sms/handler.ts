import { json } from '../_shared/http.ts';
import type { ClaimedSms, SmsQueueStore } from '../_shared/reminders/reminder_store.ts';
import { hasBearerSecret } from '../_shared/secret.ts';
import { type SmsGateway, SmsGatewayError } from '../_shared/sms/sms_gateway.ts';

export interface SendPendingSmsDeps {
  store: SmsQueueStore;
  gateway: SmsGateway;
  /** What the caller sends as `Authorization: Bearer <secret>`. */
  secret: string;
  /** Whether a claim checks the account's paid period and monthly limit. */
  billing: boolean;
  log?: (message: string) => void;
  /** Milliseconds, for the time budget. */
  now?: () => number;
}

export interface SendPendingSmsResponse {
  sent: number;
  failed: number;
  released: number;
  /** Three retryable errors in a row that count (see `errorsToStop`), or the time, ended the run. */
  stopped: boolean;
}

/** Claims per run; the next run takes what is left. */
const limit = 200;

/**
 * This many retryable errors in a row point at the gateway, not at the messages.
 * One about a single number is not counted.
 */
const errorsToStop = 3;

/** No claim after this long, so the run ends and releases before the platform cuts it off. */
const timeBudgetMs = 100_000;

/**
 * `POST` from the scheduled job: settles the queue once, then claims and sends
 * one reminder at a time. A claim marks the row sent before the gateway is
 * called, so a run that is cut off never sends it twice. Logs hold reminder
 * ids, counts and database errors only, never a number, a text or anything the
 * gateway said.
 */
export function createSendPendingSmsHandler(deps: SendPendingSmsDeps): (request: Request) => Promise<Response> {
  const log = deps.log ?? console.log;

  return async (request) => {
    if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
    if (!await hasBearerSecret(request, deps.secret)) return json({ error: 'unauthorized' }, 401);
    return await run(deps, log);
  };
}

async function run(deps: SendPendingSmsDeps, log: (message: string) => void): Promise<Response> {
  let sent = 0;
  let failed = 0;
  let retryableInARow = 0;
  let stopped = false;
  let broken = false;
  // Released only after the loop, or this run would claim them again.
  const release: string[] = [];
  const now = deps.now ?? Date.now;
  const startedAt = now();

  try {
    await deps.store.settleDueSms();
  } catch (error) {
    log(`send-pending-sms: settle failed: ${databaseError(error)}`);
    return json({ error: 'server_error' }, 500);
  }

  for (let claimed = 0; claimed < limit; claimed++) {
    if (now() - startedAt >= timeBudgetMs) {
      log('send-pending-sms: time is up');
      stopped = true;
      break;
    }

    let sms: ClaimedSms | null;
    try {
      sms = await deps.store.claimDueSms(deps.billing);
    } catch (error) {
      log(`send-pending-sms: claim failed: ${databaseError(error)}`);
      broken = true;
      break;
    }
    if (sms === null) break;

    // If the run is cut off, the last of these lines names the reminder in flight.
    log(`send-pending-sms: sending ${sms.id}`);
    let providerMessageId: string | null = null;
    let refusal: string | null = null;
    try {
      ({ providerMessageId } = await deps.gateway.send({
        to: sms.phone,
        body: sms.body,
        from: sms.sender,
        reference: sms.id,
      }));
    } catch (error) {
      if (!(error instanceof SmsGatewayError)) {
        // The SMS may have gone out, so the row stays sent: nobody gets it twice.
        log(`send-pending-sms: unknown send error, ${sms.id} stays sent`);
        broken = true;
        break;
      }
      if (error.alreadySent) {
        log(`send-pending-sms: ${sms.id} was already sent`);
      } else if (error.retryable) {
        log(`send-pending-sms: ${sms.id} not sent (retryable)`);
        release.push(sms.id);
        if (!error.aboutThisNumber && ++retryableInARow === errorsToStop) {
          stopped = true;
          break;
        }
        continue;
      } else {
        log(`send-pending-sms: ${sms.id} not sent (final)`);
        refusal = error.message;
      }
    }

    retryableInARow = 0;
    if (refusal === null) sent++;
    else failed++;
    // Already sent: there is no id to store.
    if (providerMessageId === null && refusal === null) continue;
    try {
      await deps.store.finishDueSms(sms.id, providerMessageId, refusal);
    } catch (error) {
      // The row stays sent: releasing it could send it again.
      log(`send-pending-sms: finish of ${sms.id} failed: ${databaseError(error)}`);
      broken = true;
      break;
    }
  }

  let released = 0;
  for (const id of release) {
    try {
      await deps.store.releaseDueSms(id);
      released++;
    } catch (error) {
      log(`send-pending-sms: release of ${id} failed: ${databaseError(error)}`);
      broken = true;
    }
  }

  log(`send-pending-sms: sent ${sent}, failed ${failed}, released ${released}`);
  if (broken) return json({ error: 'server_error' }, 500);
  return json({ sent, failed, released, stopped } satisfies SendPendingSmsResponse, 200);
}

/** The store's errors name the SQL function and the database's reason, never a number or a text. */
function databaseError(error: unknown): string {
  return error instanceof Error ? error.message : 'unknown error';
}
