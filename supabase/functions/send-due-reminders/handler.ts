import { json } from '../_shared/http.ts';
import type { DueReminder, ReminderStore } from '../_shared/reminders/reminder_store.ts';
import { renderDueSms } from '../_shared/reminders/render_due_sms.ts';
import { hasBearerSecret } from '../_shared/secret.ts';

export interface SendDueRemindersDeps {
  store: ReminderStore;
  /** What the caller sends as `Authorization: Bearer <secret>`. */
  secret: string;
  log?: (message: string) => void;
  now?: () => Date;
}

/**
 * `POST` from the daily job: creates the reminders due today, one account at a
 * time (sending them is `send-pending-sms`). Logs hold account ids, counts and
 * database errors only.
 */
export function createSendDueRemindersHandler(deps: SendDueRemindersDeps): (request: Request) => Promise<Response> {
  const log = deps.log ?? console.log;

  return async (request) => {
    if (request.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
    if (!await hasBearerSecret(request, deps.secret)) return json({ error: 'unauthorized' }, 401);

    let accounts: string[];
    try {
      accounts = await deps.store.dueReminderAccounts();
    } catch (error) {
      log(`send-due-reminders: account list failed: ${message(error)}`);
      return json({ error: 'server_error' }, 500);
    }

    // shortcut: every account in one call; page them when a run nears the function's time limit.
    const now = (deps.now ?? (() => new Date()))();
    let created = 0;
    let failed = 0;
    for (const userId of accounts) {
      try {
        const due = await deps.store.dueRemindersToCreate(userId, now);
        if (due.length > 0) created += await deps.store.createDueReminders(userId, due.map(newReminder));
      } catch (error) {
        log(`send-due-reminders: account ${userId} failed: ${message(error)}`);
        failed++;
      }
    }

    log(`send-due-reminders: accounts ${accounts.length}, created ${created}, failed ${failed}`);
    return json({ created, failed }, 200);
  };
}

function newReminder(due: DueReminder) {
  const { client_id, due_on, offset_days, send_at, equipment_id } = due;
  return { client_id, due_on, offset_days, send_at, equipment_id, phone: due.client_phone, body: renderDueSms(due) };
}

/** The store's errors name the SQL function and the database's reason, never a row's data. */
function message(error: unknown): string {
  return error instanceof Error ? error.message : 'unknown error';
}
