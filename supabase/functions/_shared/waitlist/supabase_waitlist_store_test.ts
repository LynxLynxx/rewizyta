import { assertEquals } from 'jsr:@std/assert@1';
import type { SupabaseClient } from 'npm:@supabase/supabase-js@2.117.2';
import { SupabaseWaitlistStore } from './supabase_waitlist_store.ts';

/** A store whose `rpc` answers [data] and records each call. */
function storeAnswering(data: unknown) {
  const calls: [string, unknown][] = [];
  const client = {
    rpc: (fn: string, args: unknown) => {
      calls.push([fn, args]);
      return Promise.resolve({ data, error: null });
    },
  } as unknown as SupabaseClient;
  return { store: new SupabaseWaitlistStore(client), calls };
}

Deno.test('claiming maps the returned row', async () => {
  const { store, calls } = storeAnswering([
    { id: 'a', email: 'a@example.com', promo_code: 'REWI-7K3M-9QZT', unsubscribe_token: 'token' },
  ]);

  assertEquals(await store.claimLaunchMail(), {
    id: 'a',
    email: 'a@example.com',
    promoCode: 'REWI-7K3M-9QZT',
    unsubscribeToken: 'token',
  });
  assertEquals(calls, [['waitlist_claim_launch_mail', {}]]);
});

Deno.test('claiming from an empty list is null', async () => {
  assertEquals(await storeAnswering([]).store.claimLaunchMail(), null);
});

Deno.test('releasing passes the id', async () => {
  const { store, calls } = storeAnswering(null);

  await store.releaseLaunchMail('a');

  assertEquals(calls, [['waitlist_release_launch_mail', { p_id: 'a' }]]);
});

const input = { email: 'a@example.com', trade: null, source: null, answers: null, phone: null, consent: false };

Deno.test('a closed sign-up is null', async () => {
  const { store } = storeAnswering({
    status: 'closed',
    mail: null,
    promo_code: null,
    confirm_token: null,
    unsubscribe_token: null,
  });

  assertEquals(await store.signup(input), null);
});

Deno.test('a sign-up maps the returned object', async () => {
  const { store } = storeAnswering({
    status: 'created',
    mail: 'confirm',
    promo_code: 'REWI-7K3M-9QZT',
    confirm_token: 'confirm',
    unsubscribe_token: 'unsubscribe',
  });

  assertEquals(await store.signup(input), {
    status: 'created',
    mail: 'confirm',
    promoCode: 'REWI-7K3M-9QZT',
    confirmToken: 'confirm',
    unsubscribeToken: 'unsubscribe',
  });
});
