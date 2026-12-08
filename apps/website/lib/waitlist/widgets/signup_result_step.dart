import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../waitlist_client.dart';

/// What came back: the promo code, or that the address is already on the list.
///
/// [copied] is null until "Skopiuj kod" is pressed; false when the browser refused the clipboard.
Component signupResultStep({
  required SignupOutcome? outcome,
  required String email,
  required bool? copied,
  required void Function(String code) onCopy,
}) {
  return div(
    classes: 'signup-step',
    attributes: {'role': 'status'},
    [
      switch (outcome) {
        SignupCreated(:final promoCode, :final mail) => div(classes: 'signup-step', [
          h3(classes: 'signup-done-title', [.text('Dziękujemy! Potwierdź jeszcze adres e-mail.')]),
          div(classes: 'signup-code', [
            span(classes: 'signup-hint', [.text('Twój kod bonusowy')]),
            span(classes: 'signup-code-value', [.text(promoCode)]),
            span([.text('3 miesiące za darmo przy starcie.')]),
          ]),
          button(
            type: ButtonType.button,
            classes: 'signup-copy',
            onClick: () => onCopy(promoCode),
            [.text(copied == true ? 'Skopiowano' : 'Skopiuj kod')],
          ),
          if (copied == false)
            p(
              classes: 'signup-note',
              attributes: {'role': 'alert'},
              [
                .text('Nie udało się skopiować. Zaznacz kod powyżej i skopiuj go ręcznie.'),
              ],
            ),
          p(classes: 'signup-note', [
            .text(
              mail == MailDelivery.sent
                  ? 'Wysłaliśmy na $email link potwierdzający i ten sam kod. '
                        'Bez potwierdzenia nie napiszemy więcej.'
                  : 'E-mail z potwierdzeniem nie wyszedł. Zapisz kod i spróbuj ponownie za kwadrans.',
            ),
          ]),
        ]),
        SignupKnown(:final confirmed, :final mail) => div(classes: 'signup-step', [
          h3(classes: 'signup-done-title', [.text('Ten adres jest już na liście.')]),
          p(classes: 'signup-note', [
            .text(switch ((confirmed, mail)) {
              (true, MailDelivery.sent) => 'Wysłaliśmy na $email e-mail z Twoim kodem.',
              (false, MailDelivery.sent) => 'Wysłaliśmy na $email e-mail z linkiem potwierdzającym i kodem.',
              (_, MailDelivery.throttled) =>
                'Wiadomość na ten adres wysłaliśmy niedawno. Jeśli jej nie ma, także w folderze spam, '
                    'spróbuj ponownie za kwadrans.',
              (_, MailDelivery.failed) => 'Nie udało się wysłać e-maila. Spróbuj ponownie za kwadrans.',
            }),
          ]),
        ]),
        _ => div([]),
      },
      p(classes: 'signup-note', [.text('Znasz kogoś z branży? Prześlij mu tę stronę.')]),
    ],
  );
}
