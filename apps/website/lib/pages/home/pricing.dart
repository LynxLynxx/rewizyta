import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../../constants/theme.dart';

/// What is free and what stops after the trial. Shown from the launch.
class Pricing extends StatelessComponent {
  const Pricing({super.key});

  /// Other pages link to the section by this.
  static const sectionId = 'cennik';

  @override
  Component build(BuildContext context) {
    return section(id: sectionId, classes: 'section container pricing', [
      // Not `@css`: Jaspr would put those rules on every page, the waitlist build included.
      Document.head(children: [Style(styles: _styles)]),
      h2(classes: 'section-title', [.text('Ile to kosztuje')]),
      div(classes: 'pricing-offers', [
        for (final (title, text) in [
          (
            'Aplikacja: za darmo',
            'Klienci i ich urządzenia, terminy przeglądów, wizyty, plan dnia z trasą, podsumowanie miesiąca '
                'i karta klienta, gdy dzwoni. SMS możesz też wysłać sam, ze swojego numeru.',
          ),
          (
            'Automatyczne SMS-y: 30 dni za darmo',
            '30 dni liczymy od założenia konta. W tym czasie wyślemy do 300 wiadomości miesięcznie, '
                'najwyżej 50 dziennie, na polskie numery.',
          ),
        ])
          div(classes: 'pricing-offer', [
            h3([.text(title)]),
            p([.text(text)]),
          ]),
      ]),
      p(classes: 'pricing-note', [
        .text(
          'Po 30 dniach SMS-y przestaną wychodzić, a reszta aplikacji dalej działa za darmo. Nic samo się '
          'nie naliczy. Płatne przypomnienia dodamy później, a cenę podamy na tej stronie.',
        ),
      ]),
      p(classes: 'pricing-note', [
        .text(
          'Masz kod z listy oczekujących? Wpisz go w aplikacji: Więcej → Pierwsze uruchomienie. SMS-y będą '
          'darmowe przez 90 dni od wpisania kodu.',
        ),
      ]),
    ]);
  }

  static List<StyleRule> get _styles => [
    // Without the sign-up section the last section would touch the footer's line.
    css('main > .section:last-child').styles(padding: .only(bottom: 56.px)),
    css('.pricing-offers').styles(
      display: .grid,
      gap: Gap(row: 12.px, column: 12.px),
      raw: {'grid-template-columns': 'repeat(auto-fit, minmax(min(100%, 300px), 1fr))'},
    ),
    css('.pricing-offer', [
      css('&').styles(
        padding: .all(24.px),
        border: .all(color: Palette.line, width: 1.px, style: .solid),
        radius: .circular(14.px),
        backgroundColor: Palette.white,
      ),
      css('h3').styles(
        margin: .only(top: .zero, bottom: 10.px),
        fontSize: 20.px,
        fontWeight: .w700,
        lineHeight: 1.25.em,
      ),
      css('p').styles(
        margin: .zero,
        color: Palette.text2,
        fontSize: 16.px,
        lineHeight: 1.55.em,
        raw: {'text-wrap': 'pretty'},
      ),
    ]),
    css('.pricing-note').styles(
      maxWidth: 44.em,
      margin: .zero,
      color: Palette.text2,
      fontSize: 17.px,
      lineHeight: 1.55.em,
      raw: {'text-wrap': 'pretty'},
    ),
  ];
}
