import { json } from '../_shared/http.ts';
import type { SmsDeliveryStore } from '../_shared/reminders/reminder_store.ts';
import { isSecret } from '../_shared/secret.ts';

export interface SmsWebhookDeps {
  store: SmsDeliveryStore;
  /** The last path segment of the address SMSAPI calls. */
  secret: string;
  log?: (message: string) => void;
}

/** SMSAPI puts at most this many reports into one call. */
const maxReports = 5;

/**
 * SMSAPI's final status codes; the error of a failed one is stored in
 * `reminders.error`. Every other code leaves the row as it is.
 */
const statuses = new Map<string, string | null>([
  ['404', null],
  ['402', 'smsapi: 402 EXPIRED'],
  ['405', 'smsapi: 405 UNDELIVERED'],
  ['406', 'smsapi: 406 FAILED'],
  ['407', 'smsapi: 407 REJECTED'],
]);

/**
 * `GET <...>/sms-webhook/<secret>?MsgId=…&status=…&idx=…` from SMSAPI, the
 * three parameters being comma lists in the same order. SMSAPI repeats a report
 * until it reads `OK` and may stop calling after too many errors, so only a
 * fault on our side answers 500.
 *
 * The address holds the secret and the recipient's number, so nothing from it
 * goes into a log or a body: logs hold reminder ids, the status codes of the
 * table above, counts and database errors.
 */
export function createSmsWebhookHandler(deps: SmsWebhookDeps): (request: Request) => Promise<Response> {
  const log = deps.log ?? console.log;

  return async (request) => {
    if (request.method !== 'GET') return json({ error: 'method_not_allowed' }, 405);
    const url = new URL(request.url);
    const given = url.pathname.slice(url.pathname.lastIndexOf('/') + 1);
    if (!await isSecret(given, deps.secret)) return json({ error: 'unauthorized' }, 401);

    // Split without filtering: a report is the same position in all three lists.
    const list = (name: string) => url.searchParams.get(name)?.split(',') ?? [];
    const messageIds = list('MsgId');
    const codes = list('status');
    let changed = 0;
    let failed = 0;
    for (const [i, idx] of list('idx').slice(0, maxReports).entries()) {
      const id = reminderId(idx);
      const error = statuses.get(codes[i]);
      if (id === null || error === undefined) continue;
      try {
        if (await deps.store.recordSmsDelivery(id, messageIds[i] || null, error)) changed++;
      } catch (failure) {
        failed++;
        const reason = failure instanceof Error ? failure.message : 'unknown error';
        log(`sms-webhook: report ${codes[i]} of ${id} failed: ${reason}`);
      }
    }

    log(`sms-webhook: changed ${changed}, failed ${failed}`);
    if (failed > 0) return json({ error: 'server_error' }, 500);
    return new Response('OK', { headers: { 'content-type': 'text/plain', 'cache-control': 'no-store' } });
  };
}

/** `idx` is the reminder's id without hyphens; null for anything else. */
function reminderId(idx: string): string | null {
  if (!/^[0-9a-f]{32}$/i.test(idx)) return null;
  return idx.toLowerCase().replace(/^(.{8})(.{4})(.{4})(.{4})/, '$1-$2-$3-$4-');
}
