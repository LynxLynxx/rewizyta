import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jaspr/jaspr.dart';
import 'package:jaspr_test/jaspr_test.dart';
import 'package:rewizyta_website/constants/site.dart';
import 'package:rewizyta_website/waitlist/confirm_action.dart';
import 'package:rewizyta_website/waitlist/mail_action.dart';
import 'package:rewizyta_website/waitlist/unsubscribe_action.dart';

const _token = 'AbCdEfGhIjKlMnOpQrStUvWxYz0123456789-_AbCdE';

/// A mail page as the browser shows it for a link with a token.
class _Linked extends StatefulComponent {
  const _Linked(this.action);

  final MailAction action;

  @override
  State<_Linked> createState() => MailActionState<_Linked>.withToken(action, _token);
}

/// Presses [button] on the page of [action] while the server answers [status].
Future<void> press(ComponentTester tester, MailAction action, String button, String status) {
  return http.runWithClient(() async {
    tester.pumpComponent(_Linked(action));
    await tester.click(find.ancestor(of: find.text(button), matching: find.tag('button')));
  }, () => MockClient((_) async => http.Response('{"status": "$status"}', 200)));
}

void main() {
  group('mailToken', () {
    const token = 'AbCdEfGhIjKlMnOpQrStUvWxYz0123456789-_AbCdE';

    test('reads the token from the fragment the mail links carry', () {
      expect(mailToken('t=$token'), token);
      expect(mailToken('utm_source=x&t=$token'), token);
    });

    test('refuses a link cut short or tampered with', () {
      expect(mailToken(''), isNull);
      expect(mailToken('t='), isNull);
      expect(mailToken('t=${token.substring(1)}'), isNull);
      expect(mailToken('t=${token}x'), isNull);
      expect(mailToken('t=${token.replaceFirst('A', '+')}'), isNull);
      expect(mailToken('token=$token'), isNull);
    });
  });

  // Pre-rendering (and the VM) has no fragment: the page ships with the button,
  // and the browser checks the link once it runs.
  testComponents('the confirm page offers the confirm button', (tester) async {
    tester.pumpComponent(const ConfirmAction());

    expect(find.text('Potwierdź zapis na listę'), findsOneComponent);
    expect(find.text('Jedno kliknięcie. Bez potwierdzenia nie napiszemy do Ciebie.'), findsOneComponent);
    expect(find.ancestor(of: find.text('Potwierdzam zapis'), matching: find.tag('button')), findsOneComponent);
  });

  testComponents('the unsubscribe page offers the unsubscribe button', (tester) async {
    tester.pumpComponent(const UnsubscribeAction());

    expect(find.text('Wypisz się z listy'), findsOneComponent);
    expect(find.ancestor(of: find.text('Wypisz mnie'), matching: find.tag('button')), findsOneComponent);
  });

  testComponents('a confirmed address hears of one mail about the launch', (tester) async {
    await press(tester, MailAction.confirm, 'Potwierdzam zapis', 'confirmed');

    expect(
      find.text(
        'O starcie aplikacji napiszemy raz. Zachowaj kod z wiadomości: wpiszesz go w aplikacji '
        'i dostaniesz 3 miesiące za darmo.',
      ),
      findsOneComponent,
    );
  });

  testComponents('a used confirm link points to the contact address, not to the sign-up', (tester) async {
    await press(tester, MailAction.confirm, 'Potwierdzam zapis', 'invalid');

    expect(
      find.text(
        'Jeśli adres jest już potwierdzony, nic więcej nie trzeba robić. Jeśli nie, napisz na $contactEmail.',
      ),
      findsOneComponent,
    );
    expect(find.tag('a'), findsNothing);
  });

  testComponents('after unsubscribing there is no offer to sign up again', (tester) async {
    await press(tester, MailAction.unsubscribe, 'Wypisz mnie', 'unsubscribed');

    expect(find.text('Wypisano'), findsOneComponent);
    expect(find.tag('a'), findsNothing);
  });
}
