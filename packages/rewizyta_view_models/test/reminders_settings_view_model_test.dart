import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

void main() {
  final today = DateTime.utc(2026, 11, 4);
  final stamp = DateTime.utc(2026);

  Profile profile({
    bool enabled = true,
    String? businessName = 'Kominy Nowak',
    String? phone = '+48601234567',
    DateTime? paidUntil,
    bool paid = true,
    List<int> offsets = const [14, 3],
  }) => Profile(
    userId: 'u1',
    businessName: businessName,
    phone: phone,
    smsTemplate: 'Przegląd: {firma} {telefon}',
    reminderOffsetsDays: offsets,
    remindersEnabled: enabled,
    paidUntil: paid ? paidUntil ?? today : null,
    smsBalance: 0,
    timezone: 'Europe/Warsaw',
    workStart: '08:00:00',
    workEnd: '16:00:00',
    slotsPerDay: 6,
    slotMinutes: 60,
    travelSpeedKmh: 40,
    routeMode: RouteMode.nearestNeighbour,
    createdAt: stamp,
    updatedAt: stamp,
  );

  RemindersStatus statusOf(Profile profile) =>
      RemindersSettingsViewModel.fromDomain(profile, today: today).status;

  test('S235: active when on, filled in and paid', () {
    final viewModel = RemindersSettingsViewModel.fromDomain(profile(), today: today);

    expect(viewModel.status, RemindersStatus.active);
    expect(viewModel.isOn, isTrue);
    expect(viewModel.paidUntil, today);
  });

  test('S235: off wins over missing details and an ended period', () {
    final viewModel = RemindersSettingsViewModel.fromDomain(
      profile(enabled: false, businessName: null, paid: false),
      today: today,
    );

    expect(viewModel.status, RemindersStatus.off);
    expect(viewModel.isOn, isFalse);
  });

  test('S235: missing details win over an ended period, and the switch stays on', () {
    final viewModel = RemindersSettingsViewModel.fromDomain(
      profile(phone: null, paid: false),
      today: today,
    );

    expect(viewModel.status, RemindersStatus.missingDetails);
    expect(viewModel.isOn, isTrue);
  });

  test('S235: a null or blank name or phone is missing, one or both', () {
    for (final (name, phone, expectedName, expectedPhone) in [
      (null, '+48601234567', '', '601 234 567'),
      ('  ', '+48601234567', '', '601 234 567'),
      ('Kominy', null, 'Kominy', ''),
      ('Kominy', ' ', 'Kominy', ''),
      (null, null, '', ''),
    ]) {
      final viewModel = RemindersSettingsViewModel.fromDomain(
        profile(businessName: name, phone: phone),
        today: today,
      );

      expect(viewModel.status, RemindersStatus.missingDetails);
      expect(viewModel.businessName, expectedName);
      expect(viewModel.phone, expectedPhone);
      expect(viewModel.isBusinessNameMissing, expectedName.isEmpty);
      expect(viewModel.isPhoneMissing, expectedPhone.isEmpty);
    }
  });

  test('S235: the paid period ends after its last day', () {
    expect(statusOf(profile(paid: false)), RemindersStatus.periodEnded);
    expect(statusOf(profile(paidUntil: DateTime.utc(2026, 11, 3))), RemindersStatus.periodEnded);
    expect(statusOf(profile(paidUntil: today)), RemindersStatus.active);
    expect(statusOf(profile(paidUntil: DateTime.utc(2026, 11, 5))), RemindersStatus.active);
  });

  test('the earliest reminder comes first', () {
    final viewModel = RemindersSettingsViewModel.fromDomain(
      profile(offsets: const [3, 14]),
      today: today,
    );

    expect(viewModel.offsetsDays, [14, 3]);
  });
}
