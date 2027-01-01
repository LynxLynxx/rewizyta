import { assert, assertEquals } from 'jsr:@std/assert@1';
import { type DueSmsData, maxSmsLength, plainSms, renderDueSms } from './render_due_sms.ts';

/** The default `profiles.sms_template`. */
const defaultTemplate =
  'Dzień dobry {imie}, zbliża się termin: {usluga} – {termin}. Proszę o kontakt: {telefon}. {firma}';

const inspection = { name: null, template_key: 'chimney_inspection' };
const boiler = { name: null, template_key: 'boiler_service' };

const data = (changes: Partial<DueSmsData> = {}): DueSmsData => ({
  template: defaultTemplate,
  client_name: 'Zofia Wójcik',
  services: [inspection],
  due_on: '2027-01-05',
  business_name: 'Usługi Żak',
  business_phone: '+48601234567',
  ...changes,
});

const isPlain = (text: string) => [...text].every((char) => char.codePointAt(0)! < 0x7F);

Deno.test('S77: the default template with one and with two services is plain', () => {
  for (const services of [[inspection], [inspection, boiler]]) {
    const text = renderDueSms(data({ services }));

    assert(isPlain(text), text);
  }
});

Deno.test('the placeholders are filled as on the phone', () => {
  assertEquals(
    renderDueSms(
      data({
        template: '{imie}|{usluga}|{termin}|{firma}|{telefon}',
        services: [{ name: 'Komin', template_key: null }],
      }),
    ),
    'Zofia Wojcik|Komin|05.01.2027|Uslugi Zak|601 234 567',
  );
});

Deno.test('a foreign number keeps its prefix', () => {
  assertEquals(
    renderDueSms(data({ template: '{telefon}', business_phone: '+4915112345678' })),
    '+49 151 123 456 78',
  );
});

Deno.test('S77: the same service twice is named once, two are joined with a comma', () => {
  const text = (services: DueSmsData['services']) => renderDueSms(data({ template: '{usluga}', services }));

  assertEquals(text([{ name: 'Komin', template_key: null }, { name: 'Komin', template_key: null }]), 'Komin');
  assertEquals(text([{ name: 'Komin', template_key: null }, { name: 'Piec', template_key: null }]), 'Komin, Piec');
});

Deno.test('S77: an unknown placeholder stays as typed', () => {
  assertEquals(renderDueSms(data({ template: '{cena} {constructor} {imie}' })), '{cena} {constructor} Zofia Wojcik');
});

Deno.test('a value with a replacement pattern is written as it is', () => {
  assertEquals(renderDueSms(data({ template: '{firma}', business_name: "$& $' Komin" })), "$& $' Komin");
});

Deno.test('S78: every row of the plain-letters table', () => {
  assertEquals(plainSms('ąćęłńóśźż ĄĆĘŁŃÓŚŹŻ'), 'acelnoszz ACELNOSZZ');
  assertEquals(plainSms('– —'), '- -');
  assertEquals(plainSms('„ ” “'), '" " "');
  assertEquals(plainSms('’ ‘'), "' '");
  assertEquals(plainSms('a…'), 'a...');
  assertEquals(plainSms('a\u00a0b'), 'a b');
  assertEquals(plainSms('é ü 🔥\n'), 'é ü 🔥\n');
});

Deno.test('S423: a rendered SMS is at most 1,000 characters, whatever the template and the values', () => {
  const huge = 'x'.repeat(100_000);
  const many = (name: string) => `{${name}}`.repeat(100_000);
  const cases: Partial<DueSmsData>[] = [
    // Each case is far over the limit.
    { template: many('imie'), client_name: huge },
    { template: many('firma'), business_name: huge },
    {
      template: many('usluga'),
      services: Array.from({ length: 10_000 }, (_, i) => ({ name: 'x'.repeat(2000) + i, template_key: null })),
    },
    { template: many('telefon'), business_phone: huge },
    { template: many('termin'), due_on: huge },
    { template: huge },
    { template: '…'.repeat(100_000) },
    { template: '{imie}', client_name: '…'.repeat(100_000) },
    { template: `{${huge}}` },
    { template: `${'{imie}'.repeat(100_000)}${huge}`, client_name: '' },
  ];

  assertEquals(maxSmsLength, 1000);
  for (const changes of cases) {
    const text = renderDueSms(data(changes));

    assertEquals(text.length, 1000);
  }
});

Deno.test('S423: filling ends once the text is full', () => {
  const template = '{imie}'.repeat(100_000);
  let reads = 0;
  renderDueSms({
    ...data({ client_name: 'x'.repeat(1000) }),
    get template() {
      reads++;
      return template;
    },
  });

  // The search for placeholders, the text before the first one and the tail.
  assertEquals(reads, 3);
});

Deno.test('S423: the limit holds for the plain text, and the cut leaves no half of a pair', () => {
  assertEquals(renderDueSms(data({ template: '…'.repeat(1000) })), '.'.repeat(1000));
  assertEquals(renderDueSms(data({ template: `${'a'.repeat(999)}🔥` })), 'a'.repeat(999));
  assertEquals(renderDueSms(data({ template: '{imie}', client_name: `${'a'.repeat(999)}🔥` })), 'a'.repeat(999));
});

Deno.test('S423: a usual reminder is whole', () => {
  assertEquals(
    renderDueSms(data({ services: [inspection, boiler] })),
    plainSms(
      'Dzień dobry Zofia Wójcik, zbliża się termin: Przegląd przewodów kominowych, Przegląd kotła – 05.01.2027. ' +
        'Proszę o kontakt: 601 234 567. Usługi Żak',
    ),
  );
});
