import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('pl'));
  final stamp = DateTime.utc(2026);
  final client = Client(id: 'c1', name: 'Jan Kowalski', createdAt: stamp, updatedAt: stamp);
  final profile = Profile(
    userId: 'u1',
    businessName: 'Kominiarstwo Nowak',
    phone: '+48601234567',
    smsTemplate: 'Dzień dobry {imie}, {usluga} – {termin}. Tel. {telefon}. {firma}',
    reminderOffsetsDays: const [30, 7],
    smsBalance: 0,
    timezone: 'Europe/Warsaw',
    workStart: '08:00:00',
    workEnd: '16:00:00',
    slotsPerDay: 8,
    slotMinutes: 60,
    travelSpeedKmh: 40,
    routeMode: RouteMode.nearestNeighbour,
    createdAt: stamp,
    updatedAt: stamp,
  );
  ServiceType type(String id, String name) =>
      ServiceType(id: id, name: name, cycleMonths: 12, createdAt: stamp, updatedAt: stamp);
  Equipment item(String id, String typeId, DateTime? nextDueAt) => Equipment(
    id: id,
    clientId: 'c1',
    serviceTypeId: typeId,
    nextDueAt: nextDueAt,
    createdAt: stamp,
    updatedAt: stamp,
  );

  test('fills the template with the client, the equipment due soonest and the profile', () {
    final sms = ClientSmsViewModel.fromDomain(
      profile,
      client: client,
      equipment: [
        item('e1', 's1', DateTime.utc(2027, 3)),
        item('e2', 's2', DateTime.utc(2026, 12, 20)),
        item('e3', 's1', null),
      ],
      serviceTypes: [type('s1', 'Kocioł'), type('s2', 'Komin')],
    );

    expect(
      sms.text(l10n),
      'Dzień dobry Jan Kowalski, Komin – 20.12.2026. Tel. 601 234 567. Kominiarstwo Nowak',
    );
  });

  test('leaves {usluga}, {termin}, {firma} and {telefon} without a value to fill in', () {
    final sms = ClientSmsViewModel.fromDomain(
      Profile(
        userId: 'u1',
        smsTemplate: profile.smsTemplate,
        reminderOffsetsDays: const [7],
        smsBalance: 0,
        timezone: 'Europe/Warsaw',
        workStart: '08:00:00',
        workEnd: '16:00:00',
        slotsPerDay: 8,
        slotMinutes: 60,
        travelSpeedKmh: 40,
        routeMode: RouteMode.nearestNeighbour,
        createdAt: stamp,
        updatedAt: stamp,
      ),
      client: client,
    );

    expect(
      sms.text(l10n),
      'Dzień dobry Jan Kowalski, {usluga} – {termin}. Tel. {telefon}. {firma}',
    );
  });

  test('a due date on a deleted service type leaves {usluga} but fills {termin}', () {
    final sms = ClientSmsViewModel.fromDomain(
      profile,
      client: client,
      equipment: [item('e1', 'gone', DateTime.utc(2027))],
    );

    expect(sms.service, isNull);
    expect(sms.dueLabel, '01.01.2027');
  });

  test('starts empty before the profile is pulled', () {
    expect(ClientSmsViewModel.fromDomain(null, client: client).text(l10n), isEmpty);
  });

  test('fillSmsTemplate keeps a placeholder without a value', () {
    expect(fillSmsTemplate('{a} {b} {c}', {'a': 'x', 'b': null}), 'x {b} {c}');
  });
}
