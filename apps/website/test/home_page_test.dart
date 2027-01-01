import 'dart:io';

import 'package:jaspr/jaspr.dart';
import 'package:jaspr_test/jaspr_test.dart';
import 'package:rewizyta_website/components/launch.dart';
import 'package:rewizyta_website/pages/home/hero.dart';
import 'package:rewizyta_website/pages/home/home_page.dart';
import 'package:rewizyta_website/pages/home/pricing.dart';
import 'package:rewizyta_website/pages/not_found_page.dart';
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

  Finder linkWhere(bool Function(String href) test) => find.byComponentPredicate(
    (component) => component is DomComponent && component.tag == 'a' && test(component.attributes?['href'] ?? ''),
  );
  final signupLinks = linkWhere((href) => href.endsWith('#${SignupForm.sectionId}'));
  final playLinks = linkWhere((href) => href.contains('play.google.com'));
  final headerLink = find.ancestor(of: find.text('Zapisz się'), matching: find.tag('a'));
  final pricing = find.byType(Pricing);

  testComponents('S388 not launched: the form and the header link, no pricing, also with a playAppId', (tester) async {
    tester.pumpComponent(const Launch(isLaunched: false, playAppId: 'com.example.app', child: HomePage()));

    expect(find.byType(SignupForm), findsOneComponent);
    expect(headerLink, findsOneComponent);
    expect(signupLinks, findsNComponents(2)); // the header and the hero
    expect(pricing, findsNothing);
    expect(playLinks, findsNothing);
  });

  testComponents('S389 launched without a playAppId: play soon as text, pricing, no sign-up', (tester) async {
    tester.pumpComponent(const Launch(isLaunched: true, playAppId: '', child: HomePage()));

    expect(find.text('Wkrótce w Google Play'), findsOneComponent);
    expect(find.ancestor(of: find.text('Wkrótce w Google Play'), matching: find.tag('a')), findsNothing);
    expect(find.ancestor(of: find.text('Wkrótce w Google Play'), matching: find.tag('button')), findsNothing);
    expect(playLinks, findsNothing);
    expect(find.byType(SignupForm), findsNothing);
    expect(signupLinks, findsNothing);
    expect(find.textContaining('wiosna 2027'), findsNothing);
    expect(pricing, findsOneComponent);
    for (final line in [
      'Aplikacja jest darmowa. Przypomnienia SMS przez pierwsze 30 dni też. Na telefony z Androidem.',
      'Ile to kosztuje',
      'Aplikacja: za darmo',
      'Klienci i ich urządzenia, terminy przeglądów, wizyty, plan dnia z trasą, podsumowanie miesiąca i karta klienta, gdy dzwoni. SMS możesz też wysłać sam, ze swojego numeru.',
      'Automatyczne SMS-y: 30 dni za darmo',
      'Po 30 dniach SMS-y przestaną wychodzić, a reszta aplikacji dalej działa za darmo. Nic samo się nie naliczy. Płatne przypomnienia dodamy później, a cenę podamy na tej stronie.',
      'Masz kod z listy oczekujących? Wpisz go w aplikacji: Więcej → Pierwsze uruchomienie. SMS-y będą darmowe przez 90 dni od wpisania kodu.',
    ]) {
      expect(find.text(line), findsOneComponent, reason: line);
    }
  });

  testComponents('S460 pricing names the monthly and daily limits of claim_due_sms', (tester) async {
    final sql = File('../../supabase/schemas/synced/synced_functions.sql').readAsStringSync();
    String limit(String period) =>
        RegExp("date_trunc\\('$period', now\\(\\), 'Europe/Warsaw'\\)\\s*\\)\\s*< (\\d+)").firstMatch(sql)![1]!;

    tester.pumpComponent(const Launch(isLaunched: true, playAppId: '', child: HomePage()));

    expect(
      find.text(
        '30 dni liczymy od założenia konta. W tym czasie wyślemy do ${limit('month')} wiadomości miesięcznie, '
        'najwyżej ${limit('day')} dziennie, na polskie numery.',
      ),
      findsOneComponent,
    );
  });

  testComponents('S390 launched with a playAppId: the button links to Google Play', (tester) async {
    tester.pumpComponent(const Launch(isLaunched: true, playAppId: 'com.example.app', child: HomePage()));

    final href = 'https://play.google.com/store/apps/details?id=com.example.app';
    expect(
      find.descendant(of: linkWhere((h) => h == href), matching: find.text('Pobierz z Google Play')),
      findsOneComponent,
    );
    expect(find.text('Wkrótce w Google Play'), findsNothing);
  });

  testComponents('S391 the header of the not-found page links to the sign-up until the launch', (tester) async {
    tester.pumpComponent(const Launch(isLaunched: false, child: NotFoundPage()));
    expect(headerLink, findsOneComponent);
    expect(signupLinks, findsOneComponent);
  });

  testComponents('S391 the header of the not-found page has no sign-up link when launched', (tester) async {
    tester.pumpComponent(const Launch(isLaunched: true, child: NotFoundPage()));
    expect(headerLink, findsNothing);
    expect(signupLinks, findsNothing);
    // The logo still leads home.
    expect(
      find.ancestor(of: find.text('Rewizyta'), matching: linkWhere((href) => href == '/')),
      findsOneComponent,
    );
  });

  testComponents('S398 the footer has no account deletion link when not launched', (tester) async {
    tester.pumpComponent(const Launch(isLaunched: false, child: HomePage()));
    expect(linkWhere((href) => href == '/usun-konto/'), findsNothing);
  });

  testComponents('S398 the footer links to account deletion when launched', (tester) async {
    tester.pumpComponent(const Launch(isLaunched: true, child: HomePage()));
    expect(
      find.descendant(of: linkWhere((href) => href == '/usun-konto/'), matching: find.text('Usuwanie konta')),
      findsOneComponent,
    );
  });
}
