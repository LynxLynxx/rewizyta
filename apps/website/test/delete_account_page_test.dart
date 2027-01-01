import 'dart:convert';
import 'dart:io';

import 'package:jaspr_test/jaspr_test.dart';
import 'package:rewizyta_website/components/launch.dart';
import 'package:rewizyta_website/constants/site.dart';
import 'package:rewizyta_website/pages/delete_account_page.dart';

void main() {
  testComponents('covers what the Play deletion URL asks for', (tester) async {
    tester.pumpComponent(const DeleteAccountPage());

    expect(find.descendant(of: find.tag('h1'), matching: find.text('Usuwanie konta')), findsOneComponent);
    for (final heading in [
      'Usuń konto w aplikacji',
      'Bez aplikacji: napisz do nas',
      'Co usuwamy',
      'Co zostaje i jak długo',
      'Chcesz usunąć tylko część danych?',
    ]) {
      expect(find.text(heading), findsOneComponent, reason: heading);
    }
  });

  testComponents('names the developer and how to ask by e-mail', (tester) async {
    tester.pumpComponent(const DeleteAccountPage());

    expect(find.textContaining(controllerName), findsOneComponent);
    expect(find.ancestor(of: find.text(contactEmail), matching: find.tag('a')), findsOneComponent);
  });

  testComponents('states how long deletion and backups take', (tester) async {
    tester.pumpComponent(const DeleteAccountPage());

    expect(find.textContaining('w ciągu miesiąca'), findsOneComponent);
    // Backups and the partial deletion.
    expect(find.textContaining('30 dni'), findsNComponents(2));
  });

  for (final isLaunched in [false, true]) {
    testComponents('S396 S470 says what the app and the server delete and keep, launched: $isLaunched', (tester) async {
      tester.pumpComponent(Launch(isLaunched: isLaunched, child: const DeleteAccountPage()));

      for (final line in [
        'Więcej → Konto → Usuń konto. Potrzebny jest internet.',
        'Aplikacja najpierw zaproponuje eksport danych, potem poprosi o hasło i wpisanie słowa USUŃ.',
        'Statystyki używania aplikacji, jeśli zgodziłeś się je wysyłać.',
        'Dane w telefonie, na którym usuwasz konto w aplikacji.',
        'Dane na innych Twoich telefonach, a po usunięciu konta e-mailem na wszystkich: aplikacja się wyloguje, ale zaszyfrowane dane zostaną, dopóki jej nie odinstalujesz albo nie zaloguje się tam inne konto.',
        'Raporty błędów aplikacji: nie są połączone z kontem i nie ma w nich danych klientów.',
        'Operator SMS, firma SMSAPI, przechowuje własne zapisy doręczeń przez czas, który określa jego umowa z nami.',
        'Jesteś tylko na liście oczekujących? To nie konto: wypisz się linkiem z dowolnego e-maila od nas.',
        'Zapis, że konto usunięto: daty i skrót identyfikatora konta, z którego nie da się odczytać, kim jesteś. Przechowujemy go bezterminowo.',
        'Zapis na listę oczekujących: to osobna lista. Wypiszesz się z niej linkiem z dowolnego e-maila od nas.',
        'Supabase (serwer) i Brevo (e-maile) przechowują własne zapisy techniczne przez czas, który sami określają.',
      ]) {
        expect(find.text(line), findsOneComponent, reason: line);
      }
      expect(find.textContaining('nie ma kont'), findsNothing);
    });
  }

  testComponents('S397 the deletion steps use the names in the app', (tester) async {
    final arb = jsonDecode(
      File('../../packages/rewizyta_localization/lib/l10n/app_pl.arb').readAsStringSync(),
    ) as Map<String, dynamic>;
    tester.pumpComponent(const DeleteAccountPage());

    for (final line in [
      '${arb['moreTitle']} → ${arb['moreAccount']} → ${arb['accountDelete']}. Potrzebny jest internet.',
      'Aplikacja najpierw zaproponuje eksport danych, potem poprosi o hasło i wpisanie słowa ${arb['accountDeleteWord']}.',
    ]) {
      expect(find.text(line), findsOneComponent, reason: line);
    }
  });
}
