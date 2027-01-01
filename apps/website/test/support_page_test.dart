import 'dart:convert';
import 'dart:io';

import 'package:jaspr/jaspr.dart';
import 'package:jaspr_test/jaspr_test.dart';
import 'package:rewizyta_website/components/launch.dart';
import 'package:rewizyta_website/constants/site.dart';
import 'package:rewizyta_website/pages/support_page.dart';

void main() {
  testComponents('answers the common questions', (tester) async {
    tester.pumpComponent(const SupportPage());

    // The footer links here with the same word.
    expect(find.descendant(of: find.tag('h1'), matching: find.text('Pomoc')), findsOneComponent);
    for (final heading in [
      'Kiedy aplikacja będzie dostępna?',
      'Nie dostałem e-maila z linkiem albo kodem',
      'Jak wypisać się z listy?',
      'Czy Rewizyta działa bez zasięgu?',
      'Kiedy klient dostaje SMS?',
      'Na jakich telefonach działa?',
      'Czy mogę wyeksportować klientów?',
      'Czy mogę postawić Rewizytę na własnym serwerze?',
      'Jak usunąć konto?',
    ]) {
      expect(find.text(heading), findsOneComponent, reason: heading);
    }
  });

  testComponents('gives the contact address and leads to account deletion', (tester) async {
    tester.pumpComponent(const SupportPage());

    expect(find.ancestor(of: find.text(contactEmail), matching: find.tag('a')), findsOneComponent);
    expect(find.ancestor(of: find.text('Usuwanie konta'), matching: find.tag('a')), findsOneComponent);
  });

  Finder linkTo(String href) => find.byComponentPredicate(
    (component) => component is DomComponent && component.tag == 'a' && component.attributes?['href'] == href,
  );

  const waitlistIntro =
      'Aplikacja jeszcze nie wystartowała, więc odpowiadamy tu na pytania o listę oczekujących i o to, jak Rewizyta będzie działać.';
  const waitlistQuestions = [
    'Kiedy aplikacja będzie dostępna?',
    'Nie dostałem e-maila z linkiem albo kodem',
    'Jak wypisać się z listy?',
  ];
  const launchedQuestions = [
    'Ile kosztuje Rewizyta?',
    'Aplikacja nie otwiera się po zalogowaniu',
    'Gdzie wpisać kod z listy oczekujących?',
  ];
  const phonesAnswer =
      'Na telefonach z Androidem 7.0 lub nowszym. Karta klienta przy połączeniu działa od Androida 11. Wersję na iPhone’a planujemy później.';
  const exportAnswer =
      'Tak: Więcej → Konto → Eksportuj dane. Dostaniesz plik ZIP z danymi konta. Potrzebny jest internet.';

  testComponents('S394 launched: the price and code questions replace the waitlist ones', (tester) async {
    tester.pumpComponent(const Launch(isLaunched: true, child: SupportPage()));

    for (final line in [
      'Krótkie odpowiedzi na pytania o aplikację.',
      ...launchedQuestions,
      'Aplikacja jest darmowa. Automatyczne SMS-y są darmowe przez 30 dni od założenia konta. Szczegóły: ',
      'Wyczyść dane aplikacji Rewizyta w ustawieniach telefonu i zaloguj się ponownie. Dane wczytają się z serwera. Zmiany, które nie zostały wysłane, przepadną.',
      'W aplikacji: Więcej → Pierwsze uruchomienie. SMS-y będą darmowe przez 90 dni od wpisania kodu. Kod działa raz, przez 12 miesięcy od startu aplikacji. Jeśli wypiszesz się z listy, potwierdzony kod zadziała jeszcze tylko przez 30 dni. Nie możesz go znaleźć? Napisz na ',
      ' z adresu podanego przy zapisie.',
      phonesAnswer,
      exportAnswer,
    ]) {
      expect(find.text(line), findsOneComponent, reason: line);
    }
    expect(find.descendant(of: linkTo('/#cennik'), matching: find.text('Ile to kosztuje')), findsOneComponent);
    // The intro and the code answer.
    expect(
      find.descendant(of: linkTo('mailto:$contactEmail'), matching: find.text(contactEmail)),
      findsNComponents(2),
    );
    for (final line in [waitlistIntro, ...waitlistQuestions]) {
      expect(find.text(line), findsNothing, reason: line);
    }
  });

  testComponents('S395 not launched: the waitlist intro and questions, not the launched ones', (tester) async {
    tester.pumpComponent(const Launch(isLaunched: false, child: SupportPage()));

    for (final line in [
      waitlistIntro,
      ...waitlistQuestions,
      'Sprawdź folder Spam i zakładkę Oferty. Kod był też na ekranie zaraz po zapisie, ale zadziała dopiero po potwierdzeniu adresu. Jeśli nic nie przyszło, napisz do nas z adresu podanego przy zapisie.',
      phonesAnswer,
      exportAnswer,
    ]) {
      expect(find.text(line), findsOneComponent, reason: line);
    }
    for (final line in launchedQuestions) {
      expect(find.text(line), findsNothing, reason: line);
    }
  });

  testComponents('S471 names what needs the internet, the oldest Android and when SMS go out', (tester) async {
    tester.pumpComponent(const SupportPage());

    for (final line in [
      'np. do logowania, wpisania kodu, eksportu danych i usunięcia konta.',
      'Androidem 7.0 lub nowszym.',
      'Wychodzą codziennie od 8:00, także w weekendy. Klient nie chce SMS-ów? Wyłącz je w jego danych.',
    ]) {
      expect(find.textContaining(line), findsOneComponent, reason: line);
    }
  });

  testComponents('S397 the export path uses the button names of the app', (tester) async {
    final arb = jsonDecode(
      File('../../packages/rewizyta_localization/lib/l10n/app_pl.arb').readAsStringSync(),
    ) as Map<String, dynamic>;
    tester.pumpComponent(const SupportPage());

    expect(
      find.text(
        'Tak: ${arb['moreTitle']} → ${arb['moreAccount']} → ${arb['accountExport']}. Dostaniesz plik ZIP z danymi konta. Potrzebny jest internet.',
      ),
      findsOneComponent,
    );
  });
}
