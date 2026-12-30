import { assert, assertEquals } from 'jsr:@std/assert@1';
import { type DueSmsData, plainSms, renderDueSms } from './render_due_sms.ts';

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
