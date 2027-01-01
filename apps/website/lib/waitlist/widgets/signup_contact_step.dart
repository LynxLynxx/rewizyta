import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../../constants/site.dart';
import '../signup_flow.dart';
import '../waitlist_client.dart';

/// The last step: where to send the code, the consent and the privacy note.
Component signupContactStep({
  required SignupFlow flow,
  required SignupOutcome? outcome,
  required void Function(String email) onEmail,
  required void Function(String phone) onPhone,
  required void Function(bool consent) onConsent,
  required void Function(String decoy) onDecoy,
}) {
  final emailError =
      (flow.showErrors && !flow.emailValid) ||
      (outcome is SignupFailed && outcome.reason == SignupFailureReason.invalidEmail);
  final phoneError =
      (flow.showErrors && !flow.phoneValid) ||
      (outcome is SignupFailed && outcome.reason == SignupFailureReason.invalidPhone);
  final consentError = flow.showErrors && !flow.consent;

  return div(classes: 'signup-step', [
    div(classes: 'signup-heading', [
      h3([.text('Gdzie wysłać kod?')]),
      span(classes: 'signup-hint', [.text('Kod pokażemy też tutaj, od razu.')]),
    ]),
    label(classes: 'signup-field', [
      .text('E-mail'),
      input<String>(
        type: InputType.email,
        classes: 'signup-input${emailError ? ' has-error' : ''}',
        value: flow.email,
        attributes: {
          'inputmode': 'email',
          'autocomplete': 'email',
          'placeholder': 'jan.kowalski@example.pl',
          'required': '',
          if (emailError) 'aria-invalid': 'true',
          if (emailError) 'aria-describedby': 'signup-email-error',
        },
        onInput: onEmail,
      ),
    ]),
    if (emailError)
      span(
        id: 'signup-email-error',
        classes: 'signup-error',
        attributes: {'role': 'alert'},
        [.text('Sprawdź adres e-mail.')],
      ),
    label(classes: 'signup-field', [
      span([
        .text('Telefon '),
        span(classes: 'signup-optional', [.text('— nieobowiązkowo')]),
      ]),
      input<String>(
        type: InputType.tel,
        classes: 'signup-input is-mono${phoneError ? ' has-error' : ''}',
        value: flow.phone,
        attributes: {
          'inputmode': 'tel',
          'autocomplete': 'tel',
          'placeholder': '601 234 567',
          if (phoneError) 'aria-invalid': 'true',
          if (phoneError) 'aria-describedby': 'signup-phone-error',
        },
        onInput: onPhone,
      ),
      span(classes: 'signup-optional', [.text('Jeśli możemy oddzwonić na 10 minut rozmowy.')]),
    ]),
    if (phoneError)
      span(
        id: 'signup-phone-error',
        classes: 'signup-error',
        attributes: {'role': 'alert'},
        [.text('Sprawdź numer telefonu.')],
      ),
    label(classes: 'signup-consent${consentError ? ' has-error' : ''}', [
      input<bool>(
        type: InputType.checkbox,
        checked: flow.consent,
        attributes: {
          if (consentError) 'aria-invalid': 'true',
          if (consentError) 'aria-describedby': 'signup-consent-error',
        },
        onChange: onConsent,
      ),
      span([.text('Zgadzam się na kontakt w sprawie Rewizyty. Mogę się wypisać w każdej chwili.')]),
    ]),
    if (consentError)
      span(
        id: 'signup-consent-error',
        classes: 'signup-error',
        attributes: {'role': 'alert'},
        [.text('Zaznacz zgodę, żeby się zapisać.')],
      ),
    // A decoy for bots. People never see it; a filled one is dropped by the server.
    div(
      classes: 'visually-hidden',
      attributes: {'aria-hidden': 'true'},
      [
        input<String>(
          type: InputType.text,
          name: 'website',
          attributes: {'tabindex': '-1', 'autocomplete': 'off'},
          onInput: onDecoy,
        ),
      ],
    ),
    if (outcome case SignupFailed(:final reason)
        when reason == SignupFailureReason.rateLimited || reason == SignupFailureReason.other)
      span(
        classes: 'signup-error',
        attributes: {'role': 'alert'},
        [
          .text(
            reason == SignupFailureReason.rateLimited
                ? 'Za dużo prób naraz. Spróbuj ponownie za 10 minut.'
                : 'Nie udało się wysłać. Sprawdź połączenie i spróbuj ponownie.',
          ),
        ],
      ),
    p(classes: 'signup-privacy', [
      .text(
        'Administratorem danych jest $controllerName. Używamy ich, żeby wysłać kod '
        'i wiadomość o starcie, zaplanować aplikację i zadzwonić, jeśli podasz numer. Możesz poprosić o ich usunięcie w każdej chwili. ',
      ),
      a(href: '/prywatnosc/', [.text('Polityka prywatności')]),
    ]),
  ]);
}
