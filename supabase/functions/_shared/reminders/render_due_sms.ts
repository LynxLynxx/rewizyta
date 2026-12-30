import { serviceTypeName } from '../catalog/service_type_name.ts';

/** What the text of a due reminder is made of (`due_reminders_to_create`). */
export interface DueSmsData {
  template: string;
  client_name: string;
  services: { name: string | null; template_key: string | null }[];
  /** `YYYY-MM-DD` */
  due_on: string;
  business_name: string;
  /** E.164 */
  business_phone: string;
}

/**
 * The SMS of a due reminder: the account's template with the placeholders of
 * the app's `smsPlaceholders` filled as on the phone, then in plain letters.
 * An unknown placeholder stays as typed.
 */
export function renderDueSms(data: DueSmsData): string {
  const [year, month, day] = data.due_on.split('-');
  const values = new Map([
    ['imie', data.client_name],
    ['usluga', [...new Set(data.services.map(serviceTypeName))].join(', ')],
    ['termin', `${day}.${month}.${year}`],
    ['firma', data.business_name],
    ['telefon', formatPhone(data.business_phone)],
  ]);
  return plainSms(data.template.replace(/\{(\w+)\}/g, (match, name) => values.get(name) ?? match));
}

/** The app's `formatPhone`: `+48601234567` gives `601 234 567`, a foreign number keeps its prefix. */
function formatPhone(e164: string): string {
  if (e164.startsWith('+48') && e164.length === 12) {
    return `${e164.slice(3, 6)} ${e164.slice(6, 9)} ${e164.slice(9)}`;
  }
  return e164.replace(/(?<=^.{3}(?:.{3})*)(?=.)/g, ' ');
}

const plain: Record<string, string> = {
  'ą': 'a',
  'ć': 'c',
  'ę': 'e',
  'ł': 'l',
  'ń': 'n',
  'ó': 'o',
  'ś': 's',
  'ź': 'z',
  'ż': 'z',
  'Ą': 'A',
  'Ć': 'C',
  'Ę': 'E',
  'Ł': 'L',
  'Ń': 'N',
  'Ó': 'O',
  'Ś': 'S',
  'Ź': 'Z',
  'Ż': 'Z',
  '–': '-',
  '—': '-',
  '„': '"',
  '”': '"',
  '“': '"',
  '’': "'",
  '‘': "'",
  '…': '...',
  '\u00a0': ' ',
};

/**
 * [text] with the characters of the plain-letters table replaced, so one Polish
 * letter or dash does not cut an SMS from 160 to 70 characters. The app's
 * `plainSms` is the same table.
 */
export function plainSms(text: string): string {
  return text.replace(/./gsu, (char) => plain[char] ?? char);
}
