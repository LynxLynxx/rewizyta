import 'package:jaspr/jaspr.dart';
import 'package:jaspr_test/jaspr_test.dart';
import 'package:rewizyta_website/waitlist/waitlist_client.dart';
import 'package:rewizyta_website/waitlist/widgets/signup_result_step.dart';

void main() {
  const passItOn = 'Znasz kogoś z branży? Prześlij mu tę stronę.';

  void pump(ComponentTester tester, SignupOutcome outcome) {
    tester.pumpComponent(
      signupResultStep(outcome: outcome, email: 'jan@example.com', copied: null, onCopy: (_) {}),
    );
  }

  testComponents('a closed list says so and links to the home page', (tester) async {
    pump(tester, const SignupClosed());

    expect(find.text('Zapisy są zakończone'), findsOneComponent);
    expect(
      find.text('Rewizyta już działa. Jesteś na liście? Kod z naszego e-maila wpiszesz w aplikacji.'),
      findsOneComponent,
    );
    expect(
      find.ancestor(
        of: find.text('Przejdź na stronę główną'),
        matching: find.byComponentPredicate((c) => c is DomComponent && c.tag == 'a' && c.attributes?['href'] == '/'),
      ),
      findsOneComponent,
    );
    expect(find.text(passItOn), findsNothing);
    // A screen reader hears the change, as for the other results.
    expect(
      find.ancestor(
        of: find.text('Zapisy są zakończone'),
        matching: find.byComponentPredicate((c) => c is DomComponent && c.attributes?['role'] == 'status'),
      ),
      findsOneComponent,
    );
  });

  testComponents('the other results still ask to pass the page on', (tester) async {
    pump(tester, const SignupCreated(promoCode: 'REWI-7K3M-9QZT', mail: MailDelivery.sent));
    expect(find.text(passItOn), findsOneComponent);
  });

  testComponents('S458 the card after the sign-up says the code works after the confirmation', (tester) async {
    pump(tester, const SignupCreated(promoCode: 'REWI-7K3M-9QZT', mail: MailDelivery.sent));
    expect(
      find.text(
        'Wysłaliśmy na jan@example.com link potwierdzający i ten sam kod. '
        'Kliknij link: kod zadziała dopiero po potwierdzeniu adresu.',
      ),
      findsOneComponent,
    );
  });

  testComponents('a known address is asked to pass the page on too', (tester) async {
    pump(tester, const SignupKnown(confirmed: true, mail: MailDelivery.sent));
    expect(find.text(passItOn), findsOneComponent);
  });
}
