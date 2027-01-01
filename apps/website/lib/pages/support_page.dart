import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../components/launch.dart';
import '../components/text_page.dart';
import '../constants/site.dart';
import 'home/pricing.dart';

/// `/pomoc/`: the FAQ and the contact address (the App Store "Support URL").
class SupportPage extends StatelessComponent {
  const SupportPage({super.key});

  @override
  Component build(BuildContext context) {
    final isLaunched = Launch.of(context).isLaunched;
    return TextPage(
      title: 'Pomoc',
      description: 'Odpowiedzi na częste pytania o Rewizytę i adres, pod który możesz napisać.',
      intro: [
        p([
          .text(
            isLaunched
                ? 'Krótkie odpowiedzi na pytania o aplikację.'
                : 'Aplikacja jeszcze nie wystartowała, więc odpowiadamy tu na pytania o listę oczekujących '
                      'i o to, jak Rewizyta będzie działać.',
          ),
        ]),
        p([
          .text('Pytanie, problem albo pomysł? Napisz na '),
          a(href: 'mailto:$contactEmail', [.text(contactEmail)]),
          .text('.'),
        ]),
      ],
      sections: [
        if (isLaunched) ...[
          textSection('Ile kosztuje Rewizyta?', [
            p([
              .text(
                'Aplikacja jest darmowa. Automatyczne SMS-y są darmowe przez 30 dni od założenia konta. '
                'Szczegóły: ',
              ),
              a(href: '/#${Pricing.sectionId}', [.text('Ile to kosztuje')]),
              .text('.'),
            ]),
          ]),
          textSection('Aplikacja nie otwiera się po zalogowaniu', [
            p([
              .text(
                'Wyczyść dane aplikacji Rewizyta w ustawieniach telefonu i zaloguj się ponownie. Dane '
                'wczytają się z serwera. Zmiany, które nie zostały wysłane, przepadną.',
              ),
            ]),
          ]),
          textSection('Gdzie wpisać kod z listy oczekujących?', [
            p([
              .text(
                'W aplikacji: Więcej → Pierwsze uruchomienie. SMS-y będą darmowe przez 90 dni od wpisania kodu. '
                'Kod działa raz, przez 12 miesięcy od startu aplikacji. Jeśli wypiszesz się z listy, potwierdzony kod zadziała jeszcze tylko przez 30 dni. '
                'Nie możesz go znaleźć? Napisz na ',
              ),
              a(href: 'mailto:$contactEmail', [.text(contactEmail)]),
              .text(' z adresu podanego przy zapisie.'),
            ]),
          ]),
        ] else ...[
          textSection('Kiedy aplikacja będzie dostępna?', [
            p([
              .text(
                'Start planujemy wiosną 2027. Jeśli zapisałeś się na listę, dostaniesz wtedy jeden e-mail. '
                'Bez newslettera.',
              ),
            ]),
          ]),
          textSection('Nie dostałem e-maila z linkiem albo kodem', [
            p([
              .text(
                'Sprawdź folder Spam i zakładkę Oferty. Kod był też na ekranie zaraz po zapisie, ale zadziała '
                'dopiero po potwierdzeniu adresu. Jeśli nic nie przyszło, napisz do nas z adresu podanego '
                'przy zapisie.',
              ),
            ]),
          ]),
          textSection('Jak wypisać się z listy?', [
            p([
              .text(
                'Kliknij link „Wypisz się” w dowolnym e-mailu od nas albo napisz do nas. Twoje dane '
                'usuniemy po 30 dniach; zostanie tylko skrót adresu, dzięki któremu nie napiszemy '
                'do Ciebie ponownie.',
              ),
            ]),
          ]),
        ],
        textSection('Czy Rewizyta działa bez zasięgu?', [
          p([
            .text(
              'Tak, także w kotłowni i w piwnicy. Wszystko zapisuje się w telefonie, a gdy wróci zasięg, '
              'aplikacja sama wyśle zmiany. Internetu potrzeba tylko do kilku rzeczy, np. do logowania, '
              'wpisania kodu, eksportu danych i usunięcia konta.',
            ),
          ]),
        ]),
        textSection('Kiedy klient dostaje SMS?', [
          p([
            .text(
              'Domyślnie 30 i 7 dni przed terminem przeglądu (możesz to zmienić), z Twoim numerem '
              'w treści, więc klient dzwoni prosto '
              'do Ciebie. SMS-y wysyła nasz serwer, więc wychodzą też wtedy, gdy Twój telefon jest '
              'wyłączony. Wychodzą codziennie od 8:00, także w weekendy. Klient nie chce SMS-ów? '
              'Wyłącz je w jego danych.',
            ),
          ]),
        ]),
        textSection('Na jakich telefonach działa?', [
          p([
            .text(
              'Na telefonach z Androidem 7.0 lub nowszym. Karta klienta przy połączeniu działa od Androida 11. Wersję na '
              'iPhone’a planujemy później.',
            ),
          ]),
        ]),
        textSection('Czy mogę wyeksportować klientów?', [
          p([
            .text(
              'Tak: Więcej → Konto → Eksportuj dane. Dostaniesz plik ZIP z danymi konta. Potrzebny jest '
              'internet.',
            ),
          ]),
        ]),
        textSection('Czy mogę postawić Rewizytę na własnym serwerze?', [
          p([.text('Tak. Kod jest otwarty; możesz uruchomić własny serwer i nie korzystać z naszego.')]),
        ]),
        textSection('Jak usunąć konto?', [
          p([
            .text('W aplikacji albo e-mailem, bez instalowania jej ponownie. Wszystko opisujemy na stronie '),
            a(href: '/usun-konto/', [.text('Usuwanie konta')]),
            .text('.'),
          ]),
        ]),
      ],
    );
  }
}
