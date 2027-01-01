import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../components/text_page.dart';
import '../constants/site.dart';

/// `/usun-konto/`: how to delete the account in the app and by e-mail without
/// reinstalling it (the Play Data safety "Delete account URL"). What it
/// promises must match `docs/TRD.md`, "Account export and deletion".
class DeleteAccountPage extends StatelessComponent {
  const DeleteAccountPage({super.key});

  @override
  Component build(BuildContext context) {
    return TextPage(
      title: 'Usuwanie konta',
      description:
          'Jak usunąć konto w Rewizycie: w aplikacji albo e-mailem, bez instalowania jej ponownie. '
          'Co usuwamy, co zostaje i jak długo.',
      intro: [
        p([.text('Dotyczy konta w aplikacji Rewizyta, którą tworzy firma $controllerName.')]),
        p([
          .text(
            'Jesteś tylko na liście oczekujących? To nie konto: wypisz się linkiem z dowolnego e-maila od nas.',
          ),
        ]),
      ],
      sections: [
        textSection('Usuń konto w aplikacji', [
          p([.text('Więcej → Konto → Usuń konto. Potrzebny jest internet.')]),
          p([
            .text(
              'Aplikacja najpierw zaproponuje eksport danych, potem poprosi o hasło i wpisanie słowa USUŃ.',
            ),
          ]),
          p([.text('Konto usuwamy od razu i tego nie da się cofnąć, więc najpierw zrób eksport.')]),
        ]),
        textSection('Bez aplikacji: napisz do nas', [
          p([
            .text('Napisz na '),
            a(href: 'mailto:$contactEmail?subject=${Uri.encodeComponent('Usuń konto')}', [.text(contactEmail)]),
            .text(
              ' (temat: Usuń konto) i podaj adres e-mail, na który założone jest konto. '
              'Nie musisz instalować aplikacji.',
            ),
          ]),
          p([
            .text(
              'Żeby nikt nie usunął konta za Ciebie, wyślemy na adres konta prośbę o potwierdzenie. '
              'Nie prosimy o hasło ani dokumenty.',
            ),
          ]),
          p([
            .text(
              'Gdy odpowiesz z tego adresu, usuniemy konto tak samo jak aplikacja i napiszemy, że gotowe. '
              'Zrobimy to najpóźniej w ciągu miesiąca od Twojej wiadomości.',
            ),
          ]),
        ]),
        textSection('Co usuwamy', [
          ul([
            li([.text('Wszystkie dane konta: profil, klientów, urządzenia, wizyty, terminy wizyt i historię SMS-ów.')]),
            li([.text('Zaplanowane SMS-y: żaden już nie wyjdzie.')]),
            li([.text('Statystyki używania aplikacji, jeśli zgodziłeś się je wysyłać.')]),
            li([.text('Dane w telefonie, na którym usuwasz konto w aplikacji.')]),
          ]),
        ]),
        textSection('Co zostaje i jak długo', [
          ul([
            li([.text('Kopie zapasowe bazy: dane znikną z nich w ciągu 30 dni.')]),
            li([
              .text(
                'Zapis, że konto usunięto: daty i skrót identyfikatora konta, z którego nie da się odczytać, '
                'kim jesteś. Przechowujemy go bezterminowo.',
              ),
            ]),
            li([
              .text(
                'Dane na innych Twoich telefonach, a po usunięciu konta e-mailem na wszystkich: aplikacja się '
                'wyloguje, ale zaszyfrowane dane zostaną, dopóki jej nie odinstalujesz albo nie zaloguje się '
                'tam inne konto.',
              ),
            ]),
            li([.text('Raporty błędów aplikacji: nie są połączone z kontem i nie ma w nich danych klientów.')]),
            li([
              .text(
                'Operator SMS, firma SMSAPI, przechowuje własne zapisy doręczeń przez czas, który określa '
                'jego umowa z nami.',
              ),
            ]),
            li([
              .text(
                'Zapis na listę oczekujących: to osobna lista. Wypiszesz się z niej linkiem z dowolnego '
                'e-maila od nas.',
              ),
            ]),
            li([
              .text(
                'Supabase (serwer) i Brevo (e-maile) przechowują własne zapisy techniczne przez czas, '
                'który sami określają.',
              ),
            ]),
          ]),
        ]),
        textSection('Chcesz usunąć tylko część danych?', [
          p([
            .text(
              'Usuń klienta, urządzenie albo wizytę w aplikacji. Z serwera znikną po 30 dniach; tyle czasu '
              'dostają Twoje inne telefony, żeby się o tym dowiedzieć.',
            ),
          ]),
        ]),
      ],
    );
  }
}
