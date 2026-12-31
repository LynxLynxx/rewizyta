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

  /// The switch is being written.
  final bool isSaving = false,
}) with Equatable {
  RemindersState copyWith({
    RemindersScreen? screen,
    Optional<RemindersSettingsViewModel>? settings,
    bool? isSaving,
  }) {
    return RemindersState(
      screen: screen ?? this.screen,
      settings: settings.dataOr(this.settings),
      isSaving: isSaving ?? this.isSaving,
    );
  }

  @override
  List<Object?> get props => [screen, settings, isSaving];

  @override
  String toString() =>
      'RemindersState(screen: $screen, status: ${settings?.status}, isSaving: $isSaving)';
}
