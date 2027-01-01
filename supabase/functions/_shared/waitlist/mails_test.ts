import { assert, assertEquals, assertStringIncludes } from 'jsr:@std/assert@1';
import { codeMail, confirmationMail, launchMail, mailLinks } from './mails.ts';
import { confirmToken, testConfig, unsubscribeToken } from './testing.ts';

const links = mailLinks(testConfig, { confirm: confirmToken, unsubscribe: unsubscribeToken });

Deno.test('mail links point at site pages, with the token in the fragment', () => {
  assertEquals(links.confirmPage, `https://waitlist.example.com/potwierdz/#t=${confirmToken}`);
  assertEquals(links.unsubscribePage, `https://waitlist.example.com/wypisz/#t=${unsubscribeToken}`);
  assertEquals(
    links.unsubscribeEndpoint,
    `https://api.example.com/functions/v1/waitlist-unsubscribe?token=${unsubscribeToken}`,
  );
});

Deno.test('no confirm token, no confirm page', () => {
  assertEquals(mailLinks(testConfig, { confirm: null, unsubscribe: unsubscribeToken }).confirmPage, undefined);
});

Deno.test('the confirmation mail carries the link, the code and the way out in both bodies', () => {
  const mail = confirmationMail('REWI-7K3M-9QZT', links);

  for (const body of [mail.text, mail.html]) {
    assertStringIncludes(body, links.confirmPage!);
    assertStringIncludes(body, 'REWI-7K3M-9QZT');
    assertStringIncludes(body, links.unsubscribePage);
  }
  assertStringIncludes(mail.html, '<html lang="pl">');
});

Deno.test('the code mail has no confirm link', () => {
  const mail = codeMail('REWI-7K3M-9QZT', { ...links, confirmPage: undefined });

  assertStringIncludes(mail.text, 'REWI-7K3M-9QZT');
  assert(!mail.text.includes('/potwierdz/'));
  assertStringIncludes(mail.html, links.unsubscribePage);
});

Deno.test('both mails say what the code is worth, as the page does', () => {
  const confirmation = confirmationMail('REWI-7K3M-9QZT', links);
  const code = codeMail('REWI-7K3M-9QZT', { ...links, confirmPage: undefined });

  for (const body of [confirmation.text, confirmation.html, code.text, code.html]) {
    assertStringIncludes(body, '3 miesiące za darmo');
  }
});

Deno.test('S458: the confirmation mail says the code works after the confirmation, in both bodies', () => {
  const sentence =
    'Zachowaj go. Zadziała, gdy potwierdzisz adres. Po starcie wpiszesz go w aplikacji i dostaniesz 3 miesiące za darmo.';
  const confirmation = confirmationMail('REWI-7K3M-9QZT', links);
  const code = codeMail('REWI-7K3M-9QZT', { ...links, confirmPage: undefined });

  for (const body of [confirmation.text, confirmation.html]) {
    assertStringIncludes(body, sentence);
  }
  for (const body of [code.text, code.html]) {
    assert(!body.includes('gdy potwierdzisz adres'));
  }
});

Deno.test('values are escaped in the HTML body', () => {
  const mail = codeMail('<b>&"', links);

  assertStringIncludes(mail.html, '&lt;b&gt;&amp;&quot;');
  assert(!mail.html.includes('<b>&"'));
});

Deno.test('the launch mail carries the code, the home page and the way out in both bodies', () => {
  const mail = launchMail('REWI-7K3M-9QZT', links);

  // The unsubscribe link also starts with the site URL, so match the whole line and attribute.
  assertStringIncludes(mail.text, '\nPobierz aplikację:\nhttps://waitlist.example.com\n');
  assertStringIncludes(mail.html, 'href="https://waitlist.example.com"');
  for (const body of [mail.text, mail.html]) {
    assertStringIncludes(body, 'REWI-7K3M-9QZT');
    assertStringIncludes(body, links.unsubscribePage);
  }
});

Deno.test('the launch mail escapes the code in the HTML body', () => {
  const mail = launchMail('<b>&"', links);

  assertStringIncludes(mail.html, '&lt;b&gt;&amp;&quot;');
  assert(!mail.html.includes('<b>&"'));
});

Deno.test('S271: only the launch mail says how long the code works', () => {
  const sentence = 'Kod działa przez 12 miesięcy od startu aplikacji.';
  const launch = launchMail('REWI-7K3M-9QZT', links);
  const confirmation = confirmationMail('REWI-7K3M-9QZT', links);
  const code = codeMail('REWI-7K3M-9QZT', { ...links, confirmPage: undefined });

  for (const body of [launch.text, launch.html]) {
    assertStringIncludes(body, sentence);
  }
  for (const body of [confirmation.text, confirmation.html, code.text, code.html]) {
    assert(!body.includes(sentence));
  }
});
