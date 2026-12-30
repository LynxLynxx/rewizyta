import { assert, assertEquals, assertRejects } from 'jsr:@std/assert@1';
import { type SmsGateway, SmsGatewayError, type SmsMessage } from './sms_gateway.ts';

/** What an adapter put on the wire, in a vendor-neutral shape (`to` in E.164). */
export interface DeliveredSms {
  to: string;
  body: string;
  from?: string;
  reference?: string;
}

export interface GatewayHarness {
  gateway: SmsGateway;
  /** The last message the adapter handed to its vendor (or to the log). */
  lastDelivered(): DeliveredSms;
}

const message: SmsMessage = {
  to: '+48601234567',
  body: 'Dzień dobry Jan, zbliża się termin: przegląd kominiarski – 12.01.2027. Proszę o kontakt.',
};

/**
 * The behaviour every SmsGateway must share. Each adapter's test calls this
 * with a harness; the real vendor gets the same checks by hand (a smoke test
 * with a real token to your own number) before it is switched on.
 */
export function smsGatewayContract(name: string, harness: () => GatewayHarness): void {
  Deno.test(`${name} (contract): returns the provider's message id`, async () => {
    const { gateway } = harness();
    const sent = await gateway.send(message);
    assert(sent.providerMessageId.length > 0);
  });

  Deno.test(`${name} (contract): delivers the number and the text unchanged, Polish letters included`, async () => {
    const h = harness();
    await h.gateway.send(message);
    const delivered = h.lastDelivered();
    assertEquals(delivered.to, message.to);
    assertEquals(delivered.body, message.body);
  });

  Deno.test(`${name} (contract): a sender name is delivered, and none without one`, async () => {
    const h = harness();
    await h.gateway.send(message);
    assertEquals(h.lastDelivered().from, undefined);
    await h.gateway.send({ ...message, from: 'KOMINIARZ' });
    assertEquals(h.lastDelivered().from, 'KOMINIARZ');
  });

  Deno.test(`${name} (contract): a null or empty sender, as an unapproved profile has, is no sender`, async () => {
    const h = harness();
    for (const from of [null, '']) {
      await h.gateway.send({ ...message, from });
      assertEquals(h.lastDelivered().from, undefined, `from ${JSON.stringify(from)}`);
    }
  });

  Deno.test(`${name} (contract): the reference arrives, and a second send with it is already sent`, async () => {
    const h = harness();
    const withReference = { ...message, reference: '98000000-0000-4000-8000-000000000001' };
    await h.gateway.send(withReference);
    // A vendor may drop the hyphens.
    assertEquals(h.lastDelivered().reference?.replaceAll('-', ''), withReference.reference.replaceAll('-', ''));

    const error = await assertRejects(() => h.gateway.send(withReference), SmsGatewayError);
    assertEquals(error.alreadySent, true);
    assertEquals(error.retryable, false);
  });
}
