import { assertEquals } from 'jsr:@std/assert@1';
import type { SupabaseClient } from 'npm:@supabase/supabase-js@2.117.2';
import { SupabaseReminderStore } from './supabase_reminder_store.ts';

/** A store whose `rpc` answers [data] and records each call. */
function storeAnswering(data: unknown) {
  const calls: [string, unknown][] = [];
  const client = {
    rpc: (fn: string, args: unknown) => {
      calls.push([fn, args]);
      return Promise.resolve({ data, error: null });
    },
  } as unknown as SupabaseClient;
  return { store: new SupabaseReminderStore(client), calls };
}

Deno.test('S158: claiming passes p_billing and returns the first row, or null when there is none', async () => {
  const row = { id: 'a', user_id: 'u', phone: '+48601234567', body: 'Tekst', sender: null };
  const { store, calls } = storeAnswering([row]);

  assertEquals(await store.claimDueSms(true), row);
  assertEquals(await store.claimDueSms(false), row);
  assertEquals(calls, [['claim_due_sms', { p_billing: true }], ['claim_due_sms', { p_billing: false }]]);
  assertEquals(await storeAnswering([]).store.claimDueSms(true), null);
});

Deno.test('settling, finishing and releasing name every argument, nulls included', async () => {
  const { store, calls } = storeAnswering(null);

  await store.settleDueSms();
  await store.finishDueSms('a', 'msg', null);
  await store.finishDueSms('a', null, 'refused');
  await store.releaseDueSms('a');

  assertEquals(calls, [
    ['settle_due_sms', {}],
    ['finish_due_sms', { p_id: 'a', p_provider_message_id: 'msg', p_error: null }],
    ['finish_due_sms', { p_id: 'a', p_provider_message_id: null, p_error: 'refused' }],
    ['release_due_sms', { p_id: 'a' }],
  ]);
});

Deno.test('recording a delivery names every argument and returns whether the row changed', async () => {
  const { store, calls } = storeAnswering(true);

  assertEquals(await store.recordSmsDelivery('a', null, null), true);
  assertEquals(await storeAnswering(false).store.recordSmsDelivery('a', 'msg', 'error'), false);

  assertEquals(calls, [['record_sms_delivery', { p_id: 'a', p_provider_message_id: null, p_error: null }]]);
});
