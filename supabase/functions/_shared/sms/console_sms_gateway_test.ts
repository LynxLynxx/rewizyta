import { assert, assertStringIncludes } from 'jsr:@std/assert@1';
import { ConsoleSmsGateway } from './console_sms_gateway.ts';
import { smsGatewayContract } from './sms_gateway_contract.ts';

smsGatewayContract('ConsoleSmsGateway', () => {
  const gateway = new ConsoleSmsGateway(() => {});
  return { gateway, lastDelivered: () => gateway.sent.at(-1)! };
});

Deno.test('ConsoleSmsGateway prints the recipient and the text', async () => {
  const lines: string[] = [];
  const gateway = new ConsoleSmsGateway((line) => lines.push(line));

  await gateway.send({ to: '+48601234567', body: 'Zbliża się termin przeglądu.' });

  assertStringIncludes(lines[0], 'To: +48601234567');
  assert(!lines[0].includes('From:'));
  assertStringIncludes(lines[0], 'Zbliża się termin przeglądu.');
});
