import 'package:jaspr/jaspr.dart';
import 'package:jaspr_test/jaspr_test.dart';
import 'package:rewizyta_website/pages/home/hero.dart';
import 'package:rewizyta_website/pages/home/home_page.dart';
import 'package:rewizyta_website/waitlist/signup_form.dart';

void main() {
  testComponents('renders every section of the waitlist page', (tester) async {
    tester.pumpComponent(const HomePage());

    for (final heading in [
      'Klient dzwoni. Ty już wiesz, kiedy u niego byłeś.',
      'Jak to działa',
      'Dla kogo',
      'Zeszyt i Excel kontra Rewizyta',
      'Twoi klienci są Twoi.',
      'Czym Rewizyta nie jest',
    ]) {
      expect(find.text(heading), findsOneComponent, reason: heading);
    }
    expect(
      find.descendant(of: find.tag('h2'), matching: find.text('Zapisz się na listę')),
      findsOneComponent,
    );
    expect(find.byType(SignupForm), findsOneComponent);
  });

  testComponents('S385 the call picture holds the lines of the card in the app', (tester) async {
    tester.pumpComponent(const HomePage());

    Finder inPicture(Finder matching) => find.descendant(of: find.byType(IncomingCallCard), matching: matching);

    for (final line in [
      'Henryk Wiśniewski',
      'za 12 dni',
      'Komin w kuchni, kocioł gazowy',
      'Ostatnia wizyta ',
      '14.10.2025',
      'ul. Leśna 12, Nowy Targ',
    ]) {
      expect(inPicture(find.text(line)), findsOneComponent, reason: line);
    }
    expect(inPicture(find.textContaining(RegExp(r'\d{2}\.\d{2}\.\d{4}'))), findsOneComponent);
    expect(
      find.byComponentPredicate(
        (component) => component is DomComponent && component.attributes?['aria-label'] == 'Połączenie przychodzące, a na ekranie karta klienta: imię i nazwisko, termin przeglądu, urządzenia, data ostatniej wizyty i adres.',
      ),
      findsOneComponent,
    );
  });

  testComponents('S386 the home page promises what the card shows, with the fixture number once', (tester) async {
    tester.pumpComponent(const HomePage());

    for (final line in [
      'Książka klientów w telefonie. Pamięta każdy termin przeglądu i sama wysyła klientom SMS, gdy się zbliża. Gdy klient dzwoni, widzisz, kto to i kiedy u niego byłeś. Działa w kotłowni, w piwnicy, bez zasięgu.',
      'Zanim odbierzesz, widzisz, kto dzwoni i kiedy u niego byłeś.',
      'Jedna lista: kto jest po terminie i kto wypada w ciągu 60 dni.',
      '12 miesięcy komin i gaz, 60 miesięcy pomiary. Terminy liczą się same, a lista pokazuje, kto jest po terminie i kto wypada w ciągu 60 dni.',
      '601 234 567',
    ]) {
      expect(find.text(line), findsOneComponent, reason: line);
    }
  });
}
