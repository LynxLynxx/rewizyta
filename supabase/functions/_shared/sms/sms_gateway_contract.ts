import { assert, assertEquals } from 'jsr:@std/assert@1';
import type { SmsGateway, SmsMessage } from './sms_gateway.ts';

/** What an adapter put on the wire, in a vendor-neutral shape (`to` in E.164). */
export interface DeliveredSms {
  to: string;
  body: string;
  from?: string;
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
}
