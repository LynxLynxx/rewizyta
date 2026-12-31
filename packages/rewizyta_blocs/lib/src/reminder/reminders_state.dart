import 'package:equatable/equatable.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// What fills the reminders screen.
enum RemindersScreen() {
  loading,
  failed,

  /// The profile has not reached the phone yet.
  noProfile,
  ready,
}

final class const RemindersState({
  final RemindersScreen screen = RemindersScreen.loading,

  /// Set while [screen] is [RemindersScreen.ready].
  final RemindersSettingsViewModel? settings,

  /// Planned and pending SMS, soonest first.
  final List<ReminderListItemViewModel> upcoming = const [],

  /// Sent, delivered and failed ones, newest first.
  final List<ReminderListItemViewModel> recent = const [],

  /// The switch is being written.
  final bool isSaving = false,
}) with Equatable {
  RemindersState copyWith({
    RemindersScreen? screen,
    Optional<RemindersSettingsViewModel>? settings,
    List<ReminderListItemViewModel>? upcoming,
    List<ReminderListItemViewModel>? recent,
    bool? isSaving,
  }) {
    return RemindersState(
      screen: screen ?? this.screen,
      settings: settings.dataOr(this.settings),
      upcoming: upcoming ?? this.upcoming,
      recent: recent ?? this.recent,
      isSaving: isSaving ?? this.isSaving,
    );
  }

  @override
  List<Object?> get props => [screen, settings, upcoming, recent, isSaving];

  @override
  String toString() =>
      'RemindersState(screen: $screen, status: ${settings?.status}, '
      'upcoming: ${upcoming.length}, recent: ${recent.length}, isSaving: $isSaving)';
}
