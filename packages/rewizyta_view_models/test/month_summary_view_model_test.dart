import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  final now = DateTime.utc(2026);
  final september = DateTime.utc(2026, 9);
  final today = DateTime.utc(2026, 9, 15);

  Visit visit(String id, DateTime doneAt, {int? price}) => Visit(
    id: id,
    clientId: 'c1',
    doneAt: doneAt,
    priceGrosze: price,
    createdAt: now,
    updatedAt: now,
  );
  VisitItem item(String id, String visitId, String equipmentId) => VisitItem(
    id: id,
    visitId: visitId,
    equipmentId: equipmentId,
    createdAt: now,
    updatedAt: now,
  );
  Equipment equipment(String id, String serviceTypeId) => Equipment(
    id: id,
    clientId: 'c1',
    serviceTypeId: serviceTypeId,
    createdAt: now,
    updatedAt: now,
  );
  ServiceType type(String id) =>
      ServiceType(id: id, cycleMonths: 12, name: 'Usługa $id', createdAt: now, updatedAt: now);

  MonthSummaryViewModel build({
    DateTime? month,
    List<Visit> visits = const [],
    List<VisitItem> items = const [],
  }) => MonthSummaryViewModel.from(
    month: month ?? september,
    today: today,
    visits: visits,
    items: items,
    equipment: [equipment('e1', 's1'), equipment('e2', 's2')],
    serviceTypes: [type('s1'), type('s2')],
  );

  test('counts the visits of the month and the one before it', () {
    final summary = build(
      visits: [
        visit('a', DateTime.utc(2026, 9, 3)),
        visit('b', DateTime.utc(2026, 9, 30)),
        visit('c', DateTime.utc(2026, 8, 31)),
        visit('d', DateTime.utc(2026, 7)),
        visit('e', DateTime.utc(2026, 10)),
      ],
    );

    expect(summary.visits, 2);
    expect(summary.previousVisits, 1);
    expect(summary.hasEarlierVisits, isTrue);
    expect(summary.isEmpty, isFalse);
  });

  test('a month without visits is empty, with no average', () {
    final summary = build();

    expect(summary.isEmpty, isTrue);
    expect(summary.totalGrosze, 0);
    expect(summary.averageGrosze, isNull);
    expect(summary.hasEarlierVisits, isFalse);
  });

  test('adds the prices in grosze and averages over the priced visits', () {
    final summary = build(
      visits: [
        visit('a', DateTime.utc(2026, 9, 3), price: 18000),
        visit('b', DateTime.utc(2026, 9, 4), price: 15001),
        visit('c', DateTime.utc(2026, 9, 5)),
      ],
    );

    expect(summary.visits, 3);
    expect(summary.totalGrosze, 33001);
    expect(summary.averageGrosze, 16501);
  });

  test('cuts the weeks Monday to Sunday at the month ends', () {
    final summary = build(
      visits: [
        visit('a', DateTime.utc(2026, 9)),
        visit('b', DateTime.utc(2026, 9, 6)),
        visit('c', DateTime.utc(2026, 9, 7)),
        visit('d', DateTime.utc(2026, 9, 30)),
      ],
    );

    expect(summary.weeks.map((w) => w.label), ['1–6', '7–13', '14–20', '21–27', '28–30']);
    expect(summary.weeks.map((w) => w.visits), [2, 1, 0, 0, 1]);
    expect(summary.weeks.map((w) => w.isCurrent), [false, false, true, false, false]);
  });

  test('no week is current in another month', () {
    final summary = build(month: DateTime.utc(2026, 8));

    expect(summary.weeks.any((w) => w.isCurrent), isFalse);
  });

  test('counts the serviced equipment per service type, most first', () {
    final summary = build(
      visits: [visit('a', DateTime.utc(2026, 9, 3)), visit('b', DateTime.utc(2026, 8, 3))],
      items: [
        item('i1', 'a', 'e1'),
        item('i2', 'a', 'e2'),
        item('i3', 'b', 'e1'),
        item('i4', 'a', 'unknown'),
      ],
    );

    expect(summary.services.map((s) => (s.type.id, s.count)), [('s1', 1), ('s2', 1)]);
  });

  test('orders the services by count, then by id', () {
    final summary = build(
      visits: [visit('a', DateTime.utc(2026, 9, 3)), visit('b', DateTime.utc(2026, 9, 4))],
      items: [item('i1', 'a', 'e2'), item('i2', 'b', 'e2'), item('i3', 'a', 'e1')],
    );

    expect(summary.services.map((s) => (s.type.id, s.count)), [('s2', 2), ('s1', 1)]);
  });

  group('copy', () {
    final l10n = lookupAppLocalizations(const Locale('pl'));

    test('labels the month in Polish', () {
      expect(build().label(l10n), 'Wrzesień 2026');
      expect(build(month: DateTime.utc(2026, 12)).label(l10n), 'Grudzień 2026');
    });

    test('says the first month when nothing came before', () {
      expect(build(visits: [visit('a', DateTime.utc(2026, 9, 3))]).delta(l10n), 'pierwszy miesiąc');
    });

    test('shows the change on the month before with its sign', () {
      final august = [visit('x', DateTime.utc(2026, 8, 2)), visit('y', DateTime.utc(2026, 8, 3))];
      final up = build(
        visits: [
          visit('a', DateTime.utc(2026, 9, 3)),
          visit('b', DateTime.utc(2026, 9, 4)),
          visit('c', DateTime.utc(2026, 9, 5)),
          august.first,
          august.last,
        ],
      );
      final down = build(visits: august);
      final same = build(
        visits: [visit('a', DateTime.utc(2026, 9, 3)), visit('z', DateTime.utc(2026, 8, 3))],
      );

      expect(up.delta(l10n), '+1 wobec poprz.');
      expect(down.delta(l10n), '−2 wobec poprz.');
      expect(same.delta(l10n), '+0 wobec poprz.');
    });
  });
}
