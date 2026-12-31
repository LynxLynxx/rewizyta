import 'package:equatable/equatable.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_shared/rewizyta_shared.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

enum DeleteAccountStatus() {
  editing,
  deleting,
  deleted,
}

/// The account deletion sheet. [password] and [word] hold what the technician
/// typed, [expectedWord] what the sheet asks them to type, and [failure] why the
/// last attempt failed.
final class const DeleteAccountState({
  final DeleteAccountStatus status = DeleteAccountStatus.editing,
  final String password = '',
  final String word = '',
  final String expectedWord = '',
  final LocalizedException? failure,
}) with Equatable {
  /// The failure that belongs under the password field.
  static bool isRefusedPassword(LocalizedException? failure) =>
      failure == const LocalizedAuthFailedException(AuthFailure.invalidCredentials);

  bool get isWrongPassword => isRefusedPassword(failure);

  bool get isEditing => status == DeleteAccountStatus.editing;

  /// Never before [expectedWord] is known.
  bool get canSubmit =>
      isEditing &&
      password.isNotEmpty &&
      expectedWord.isNotEmpty &&
      _fold(word) == _fold(expectedWord);

  static String _fold(String value) => foldPolish(value.trim());

  DeleteAccountState copyWith({
    DeleteAccountStatus? status,
    String? password,
    String? word,
    String? expectedWord,
    Optional<LocalizedException>? failure,
  }) => DeleteAccountState(
    status: status ?? this.status,
    password: password ?? this.password,
    word: word ?? this.word,
    expectedWord: expectedWord ?? this.expectedWord,
    failure: failure == null ? this.failure : failure.value,
  );

  @override
  List<Object?> get props => [status, password, word, expectedWord, failure];

  /// Without what was typed: AppBlocObserver logs every state.
  @override
  String toString() => 'DeleteAccountState(status: $status, failure: ${failure?.runtimeType})';
}
