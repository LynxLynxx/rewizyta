import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

enum ChangePasswordStatus() {
  editing,
  saving,
  saved,
}

/// The password change sheet. The two passwords hold what the technician typed,
/// [failure] why the last attempt failed.
final class const ChangePasswordState({
  final ChangePasswordStatus status = ChangePasswordStatus.editing,
  final String currentPassword = '',
  final String newPassword = '',
  final LocalizedException? failure,
}) with Equatable {
  /// The failure that belongs under the current password field.
  static bool isRefusedPassword(LocalizedException? failure) =>
      failure == const LocalizedAuthFailedException(AuthFailure.invalidCredentials);

  bool get isWrongPassword => isRefusedPassword(failure);

  bool get isEditing => status == ChangePasswordStatus.editing;

  bool get canSubmit =>
      isEditing && currentPassword.isNotEmpty && newPassword.length >= minPasswordLength;

  ChangePasswordState copyWith({
    ChangePasswordStatus? status,
    String? currentPassword,
    String? newPassword,
    Optional<LocalizedException>? failure,
  }) => ChangePasswordState(
    status: status ?? this.status,
    currentPassword: currentPassword ?? this.currentPassword,
    newPassword: newPassword ?? this.newPassword,
    failure: failure == null ? this.failure : failure.value,
  );

  @override
  List<Object?> get props => [status, currentPassword, newPassword, failure];

  /// Without what was typed: AppBlocObserver logs every state.
  @override
  String toString() => 'ChangePasswordState(status: $status, failure: ${failure?.runtimeType})';
}
