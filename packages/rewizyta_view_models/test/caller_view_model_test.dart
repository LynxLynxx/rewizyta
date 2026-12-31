import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  final today = DateTime.utc(2026, 11, 4);
  final l10n = lookupAppLocalizations(const Locale('pl'));

  Client client({String name = 'Jan', String? addressLine, String? postalCode, String? town}) =>
      Client(
        id: name,
        name: name,
        addressLine: addressLine,
        postalCode: postalCode,
        town: town,
        createdAt: today,
        updatedAt: today,
      );
  Equipment item(
    String id, {
    String serviceTypeId = 's',
    String? label,
    DateTime? nextDueAt,
    DateTime? deletedAt,
    DateTime? createdAt,
  }) => Equipment(
    id: id,
    clientId: 'Jan',
    serviceTypeId: serviceTypeId,
    label: label,
    nextDueAt: nextDueAt,
    createdAt: createdAt ?? today,
    updatedAt: today,
    deletedAt: deletedAt,
  );
  Visit visit(DateTime doneAt, {DateTime? deletedAt}) => Visit(
    id: '$doneAt',
    clientId: 'Jan',
    doneAt: doneAt,
    createdAt: today,
    updatedAt: today,
    deletedAt: deletedAt,
  );
  final chimney = ServiceType(
    id: 's',
    name: 'Chimney',
    cycleMonths: 12,
    createdAt: today,
    updatedAt: today,
  );

  test('S277: a client with everything gives every key', () {
    final card = CallerViewModel.fromDomain(
      [client(addressLine: 'ul. Leśna 12', postalCode: '34-400', town: 'Nowy Targ')],
      serviceTypes: [chimney],
      equipment: [
        item('none', label: 'Stove'),
        item('later', label: 'Kitchen', nextDueAt: DateTime.utc(2027)),
        item('unlabelled', nextDueAt: DateTime.utc(2026, 11)),
        item('twin', label: 'Kitchen', nextDueAt: DateTime.utc(2027, 2)),
        item('gone', label: 'Deleted', nextDueAt: DateTime.utc(2020), deletedAt: today),
      ],
      visits: [
        visit(DateTime.utc(2024, 3, 5)),
        visit(DateTime.utc(2025, 11)),
        visit(DateTime.utc(2026, 5), deletedAt: today),
      ],
      today: today,
    ).toCard(l10n);

    expect(card, {
      'name': 'Jan',
      'status': l10n.dueOverdue(3),
      'tag': 'overdue',
      'equipment': 'Chimney, Kitchen, Stove',
      'lastVisitLabel': l10n.clientFormLastVisit,
      'lastVisit': '01.11.2025',
      'address': 'ul. Leśna 12, 34-400 Nowy Targ',
      'clientId': 'Jan',
      'openLabel': l10n.callerCardOpen,
    });
  });

  test('S277: rows due the same day, and rows never due, keep one order', () {
    final rows = [
      item('b', label: 'B', nextDueAt: today),
      item('d', label: 'D'),
      item('a', label: 'A', nextDueAt: today),
      item('c', label: 'C'),
      // Added earlier than the others, so it goes before them whatever its id.
      item('e', label: 'E', createdAt: DateTime.utc(2025)),
    ];

    for (final equipment in [rows, rows.reversed.toList()]) {
      final card = CallerViewModel.fromDomain([client()], equipment: equipment, today: today);
      expect(card.toCard(l10n)['equipment'], 'A, B, E, C, D');
    }
  });

  test('S278: each status gives its text and tag', () {
    for (final (days, text, tag) in [
      (-1, l10n.dueOverdue(1), 'overdue'),
      (0, l10n.dueToday, 'soon'),
      (30, l10n.dueInDays(30), 'soon'),
      (90, l10n.dueInMonths(3), 'later'),
      (null, l10n.dueNone, 'later'),
    ]) {
      final card = CallerViewModel.fromDomain(
        [client()],
        equipment: [item('e', nextDueAt: days == null ? null : today.add(Duration(days: days)))],
        today: today,
      ).toCard(l10n);

      expect((card['status'], card['tag']), (text, tag), reason: '$days days');
    }
  });

  test('S279: a client with nothing but a name gives the name alone', () {
    expect(CallerViewModel.fromDomain([client()], today: today).toCard(l10n), {
      'name': 'Jan',
      'clientId': 'Jan',
      'openLabel': l10n.callerCardOpen,
    });
  });

  test('S279: equipment with neither a label nor a service type has no line', () {
    final card = CallerViewModel.fromDomain(
      [client()],
      serviceTypes: [chimney],
      equipment: [item('e', serviceTypeId: 'deleted')],
      today: today,
    ).toCard(l10n);

    expect(card, {
      'name': 'Jan',
      'status': l10n.dueNone,
      'tag': 'later',
      'clientId': 'Jan',
      'openLabel': l10n.callerCardOpen,
    });
  });

  test('S279: two clients give only their names, in the given order', () {
    final card = CallerViewModel.fromDomain(
      [client(name: 'Adam', town: 'Nowy Targ'), client()],
      serviceTypes: [chimney],
      equipment: [item('e')],
      visits: [visit(today)],
      today: today,
    ).toCard(l10n);

    expect(card, {'name': 'Adam, Jan'});
  });
}
