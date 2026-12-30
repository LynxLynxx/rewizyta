import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/src/common/clean_text.dart';
import 'package:rewizyta_services/src/geocoding/geocoding_service.dart';
import 'package:rewizyta_services/src/profile/profile_service.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';

final class ProfileServiceImpl(
  final ProfilesRepository _repository,
  final GeocodingService _geocoding, {
  DateTime Function()? now,
}) implements ProfileService {
  static final _time = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$');

  final DateTime Function() _now = now ?? DateTime.timestamp;

  @override
  Stream<Profile?> watch() => _repository.watch();

  @override
  Future<LatLng> locateHome(String address) async {
    final query = cleanText(address);
    final location = query == null ? null : await _geocoding.locate(query);
    if (location == null || !isInPoland(location)) {
      throw const ProfileValidationException(ProfileValidationError.homeNotFound);
    }
    return location;
  }

  @override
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
  }) async {
    final profile = await _repository.watch().first;
    if (profile == null) throw const ProfileNotFoundException();

    final cleanPhone = normalizePhone(phone);
    if (cleanPhone != null && !isE164(cleanPhone)) {
      throw const ProfileValidationException(ProfileValidationError.phoneInvalid);
    }
    final template = smsTemplate.trim();
    if (template.isEmpty || template.length > Profile.maxTemplateLength) {
      throw const ProfileValidationException(ProfileValidationError.templateInvalid);
    }
    final offsets = {...reminderOffsetsDays}.toList()..sort((a, b) => b.compareTo(a));
    if (offsets.isEmpty || offsets.any((days) => days < 1 || days > Profile.maxOffsetDays)) {
      throw const ProfileValidationException(ProfileValidationError.offsetsInvalid);
    }
    final start = _minutes(workStart);
    final end = _minutes(workEnd);
    if (start == null || end == null || end <= start) {
      throw const ProfileValidationException(ProfileValidationError.hoursInvalid);
    }
    if (slotsPerDay < 1 || slotsPerDay > Profile.maxSlotsPerDay) {
      throw const ProfileValidationException(ProfileValidationError.slotsPerDayInvalid);
    }
    if (slotMinutes < 5 || slotMinutes > Profile.maxSlotMinutes) {
      throw const ProfileValidationException(ProfileValidationError.slotMinutesInvalid);
    }
    if (travelSpeedKmh < 5 || travelSpeedKmh > Profile.maxTravelSpeedKmh) {
      throw const ProfileValidationException(ProfileValidationError.travelSpeedInvalid);
    }

    final saved = profile.copyWith(
      businessName: Optional(cleanText(businessName)),
      ownerName: Optional(cleanText(ownerName)),
      phone: Optional(cleanPhone),
      smsTemplate: template,
      reminderOffsetsDays: offsets,
      workStart: _clock(start),
      workEnd: _clock(end),
      slotsPerDay: slotsPerDay,
      slotMinutes: slotMinutes,
      travelSpeedKmh: travelSpeedKmh,
      homeLat: Optional(home?.lat),
      homeLng: Optional(home?.lng),
      updatedAt: _now(),
    );
    await _repository.upsert(saved);
    return saved;
  }

  @override
  Future<void> setRemindersEnabled({required bool enabled}) async {
    final profile = await _repository.watch().first;
    if (profile == null) throw const ProfileNotFoundException();
    if (profile.remindersEnabled == enabled) return;

    // sync_push applies only a strictly newer updated_at, and the row may be ahead of this clock.
    final now = _now();
    final updatedAt = now.isAfter(profile.updatedAt)
        ? now
        : profile.updatedAt.add(const Duration(microseconds: 1));
    await _repository.upsert(profile.copyWith(remindersEnabled: enabled, updatedAt: updatedAt));
  }

  /// Minutes since midnight of an `HH:MM`, or null.
  static int? _minutes(String text) {
    final match = _time.firstMatch(text.trim());
    return match == null ? null : int.parse(match[1]!) * 60 + int.parse(match[2]!);
  }

  /// The Postgres `time` text the pull sends: `08:00:00`.
  static String _clock(int minutes) {
    String two(int part) => '$part'.padLeft(2, '0');
    return '${two(minutes ~/ 60)}:${two(minutes % 60)}:00';
  }
}
