import 'package:rewizyta_models/rewizyta_models.dart';

/// The account's settings: who the reminders come from, what they say, when
/// they go out and how the day planner counts. The row comes from the server
/// at sign-up; the phone only edits it.
abstract interface class ProfileService() {
  /// The profile on subscribe, then every change; null until the first pull
  /// brings it.
  Stream<Profile?> watch();

  /// Where [address] is, through the phone's geocoder, for the home the day
  /// starts and ends at. Only the address goes to the geocoder; nothing is
  /// written. Throws [ProfileValidationException] with
  /// [ProfileValidationError.homeNotFound] when nothing in Poland matches and
  /// [GeocoderUnavailableException] when the geocoder can't answer (offline).
  Future<LatLng> locateHome(String address);

  /// Turns the server's automatic reminders on or off. Works offline: the
  /// change is queued like every other setting. Writes nothing when the
  /// value is already [enabled]. Throws [ProfileNotFoundException] when the
  /// profile is not on the phone.
  Future<void> setRemindersEnabled({required bool enabled});

  /// Writes the editable settings in one outbox transaction. [home] replaces
  /// the stored one; null clears it. Names are
  /// trimmed (blank clears one), [phone] is normalised to E.164 (blank clears
  /// it), [reminderOffsetsDays] is deduplicated and sorted descending, and
  /// [workStart] and [workEnd] are `HH:MM`. Throws [ProfileNotFoundException]
  /// when the profile is not on the phone and [ProfileValidationException]
  /// for the first field that breaks its rule.
  Future<Profile> save({
    String? businessName,
    String? ownerName,
    String? phone,
    required String smsTemplate,
    required List<int> reminderOffsetsDays,
    required String workStart,
    required String workEnd,
    required int slotsPerDay,
    required int slotMinutes,
    required int travelSpeedKmh,
    required LatLng? home,
  });
}
