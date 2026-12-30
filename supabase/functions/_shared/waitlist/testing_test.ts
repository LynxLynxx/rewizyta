import { assertEquals } from 'jsr:@std/assert@1';
import { FakeWaitlistStore, unsubscribeToken } from './testing.ts';

const recipient = (id: string) => ({
  id,
  email: `${id}@example.com`,
  promoCode: 'REWI-7K3M-9QZT',
  unsubscribeToken,
});

Deno.test('the fake hands recipients out in order, and a released one again', async () => {
  const store = new FakeWaitlistStore();
  const [first, second] = [recipient('a'), recipient('b')];
  store.launchRecipients = [first, second];

  assertEquals(await store.claimLaunchMail(), first);
  assertEquals(await store.claimLaunchMail(), second);
  assertEquals(await store.claimLaunchMail(), null);

  await store.releaseLaunchMail('a');

  assertEquals(store.released, ['a']);
  assertEquals(await store.claimLaunchMail(), first);
  assertEquals(await store.claimLaunchMail(), null);
});
