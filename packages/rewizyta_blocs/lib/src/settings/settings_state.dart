import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';

/// Ustawienia. Every field holds what the user typed; the service trims,
/// normalises and validates on save, and its verdict is [error]. The getters
/// read the numbers the way the service will, so a save it could never take is
/// not offered.
final class const SettingsState({
  final bool isLoading = true,

  /// False when the profile has not reached the phone (the first pull has not
  /// run): there is nothing to edit.
  final bool hasProfile = false,
  final bool isSaving = false,
  final String businessName = '',
  final String ownerName = '',
  final String phone = '',
  final String template = '',

  /// Days before the due date, most first.
  final List<int> offsets = const [],
  final String workStart = '',
  final String workEnd = '',
  final String slotsPerDay = '',
  final String slotMinutes = '',
  final String travelSpeed = '',

  /// Where the day starts and ends; null starts it at the first stop. Saved
  /// with the rest.
  final LatLng? home,

  /// An address typed to become the [home], until "Ustaw" locates it.
  final String homeAddress = '',
  final bool isLocatingHome = false,

  /// Bumped when a lookup empties [homeAddress], so the address field alone
  /// reads its value again; re-keying the whole form would scroll it to the
  /// top.
  final int homeFieldVersion = 0,

  /// The service's verdict on the last save; cleared by the next edit.
  final ProfileValidationError? error,

  /// Bumped when the cubit replaces what was typed (a placeholder added to
  /// the template), so the page rebuilds its text fields, which read their
  /// value only once.
  final int fieldsVersion = 0,
}) with Equatable {
  int? get slotsPerDayNumber => int.tryParse(slotsPerDay.trim());

  int? get slotMinutesNumber => int.tryParse(slotMinutes.trim());

  int? get travelSpeedNumber => int.tryParse(travelSpeed.trim());

  bool get canLocateHome => !isSaving && !isLocatingHome && homeAddress.trim().isNotEmpty;

  bool get canSave =>
      hasProfile &&
      !isSaving &&
      !isLocatingHome &&
      template.trim().isNotEmpty &&
      offsets.isNotEmpty &&
      slotsPerDayNumber != null &&
      slotMinutesNumber != null &&
      travelSpeedNumber != null;

  SettingsState copyWith({
    bool? isLoading,
    bool? hasProfile,
    bool? isSaving,
    String? businessName,
    String? ownerName,
    String? phone,
    String? template,
    List<int>? offsets,
    String? workStart,
    String? workEnd,
    String? slotsPerDay,
    String? slotMinutes,
    String? travelSpeed,
    Optional<LatLng>? home,
    String? homeAddress,
    bool? isLocatingHome,
    int? homeFieldVersion,
    Optional<ProfileValidationError>? error,
    int? fieldsVersion,
  }) {
    return SettingsState(
      isLoading: isLoading ?? this.isLoading,
      hasProfile: hasProfile ?? this.hasProfile,
      isSaving: isSaving ?? this.isSaving,
      businessName: businessName ?? this.businessName,
      ownerName: ownerName ?? this.ownerName,
      phone: phone ?? this.phone,
      template: template ?? this.template,
      offsets: offsets ?? this.offsets,
      workStart: workStart ?? this.workStart,
      workEnd: workEnd ?? this.workEnd,
      slotsPerDay: slotsPerDay ?? this.slotsPerDay,
      slotMinutes: slotMinutes ?? this.slotMinutes,
      travelSpeed: travelSpeed ?? this.travelSpeed,
      home: home.dataOr(this.home),
      homeAddress: homeAddress ?? this.homeAddress,
      isLocatingHome: isLocatingHome ?? this.isLocatingHome,
      homeFieldVersion: homeFieldVersion ?? this.homeFieldVersion,
      error: error.dataOr(this.error),
      fieldsVersion: fieldsVersion ?? this.fieldsVersion,
    );
  }

  @override
  List<Object?> get props => [
    isLoading,
    hasProfile,
    isSaving,
    businessName,
    ownerName,
    phone,
    template,
    offsets,
    workStart,
    workEnd,
    slotsPerDay,
    slotMinutes,
    travelSpeed,
    home,
    homeAddress,
    isLocatingHome,
    homeFieldVersion,
    error,
    fieldsVersion,
  ];
}

enum SettingsSignal() {
  /// The settings were written; the screen closes.
  saved,
}
