// The mail that confirms a deleted account, and the sender for it (docs/TRD.md, "Account export and deletion").
import { createEmailGateway, type Env } from '../_shared/email/create_email_gateway.ts';

/** The owner approved this text; the plain and the HTML part are built from it. */
const subject = 'Konto w Rewizycie zostało usunięte';
const paragraphs = [
  'Dzień dobry,',
  'usunęliśmy Twoje konto w Rewizycie razem z danymi: profilem, klientami, urządzeniami, wizytami i historią SMS-ów. Zaplanowane SMS-y już nie wyjdą.',
  'Z kopii zapasowych dane znikną w ciągu 30 dni.',
  'Zapis na listę oczekujących jest osobny. Możesz się z niej wypisać linkiem w mailu z kodem.',
  'Jeśli konto usunął ktoś inny, odpisz na tę wiadomość.',
  'Rewizyta',
];

export function deletedAccountMail(): { subject: string; text: string; html: string } {
  return {
    subject,
    text: paragraphs.join('\n\n'),
    html: [
      '<!doctype html>',
      '<html lang="pl">',
      `<head><meta charset="utf-8"><title>${subject}</title></head>`,
      '<body style="font-family:Arial,Helvetica,sans-serif;font-size:16px;line-height:1.5">',
      ...paragraphs.map((paragraph) => `<p>${paragraph}</p>`),
      '</body>',
      '</html>',
    ].join('\n'),
  };
}

/** Null when this project has no mail set up. */
export function createConfirmationSender(
  env: Env,
  log: (message: string) => void,
): ((email: string) => Promise<void>) | null {
  try {
    const gateway = createEmailGateway(env);
    const from = env('ACCOUNT_FROM_EMAIL')?.trim();
    if (!from) throw new Error('ACCOUNT_FROM_EMAIL is not set');
    const replyTo = env('ACCOUNT_REPLY_TO')?.trim();
    return async (email) => {
      await gateway.send({
        from: { email: from, name: 'Rewizyta' },
        to: { email },
        ...(replyTo ? { replyTo: { email: replyTo } } : {}),
        ...deletedAccountMail(),
      });
    };
  } catch (error) {
    log(`delete-account: no confirmation mail: ${error instanceof Error ? error.message : error}`);
    return null;
  }
}
