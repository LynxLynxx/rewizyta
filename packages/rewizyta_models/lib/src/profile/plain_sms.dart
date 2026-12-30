const _plain = {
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

/// [text] in plain letters, as the server sends an automatic reminder, so one
/// Polish letter or dash does not cut an SMS from 160 to 70 characters. The
/// table is the server's `plainSms` (`_shared/reminders/render_due_sms.ts`).
String plainSms(String text) => text.split('').map((char) => _plain[char] ?? char).join();
