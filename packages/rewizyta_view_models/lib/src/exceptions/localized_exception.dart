import 'package:equatable/equatable.dart';
import 'package:flutter/widgets.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';

/// Turns a typed domain exception into user-facing text. Cubits call
/// [LocalizedException.create] at the catch site and push the result through
/// the error side-channel; the page renders it as a snackbar.
///
/// When a new typed exception is added to rewizyta_models, add its localized
/// counterpart and a branch in `LocalizedException.create` in the same change.
abstract base class const LocalizedException() with Equatable implements Exception {
  factory create(Object error) {
    if (error is LocalizedException) return error;
    if (error is AccountFailedException) return LocalizedAccountFailedException(error.failure);
    if (error is AppointmentNotFoundException) {
      return const LocalizedAppointmentNotFoundException();
    }
    if (error is AppointmentValidationException) {
      return switch (error.error) {
        AppointmentValidationError.inPast => const LocalizedAppointmentInPastException(),
      };
    }
    if (error is AuthFailedException) return LocalizedAuthFailedException(error.failure);
    if (error is CatalogNotSyncedException) return const LocalizedCatalogNotSyncedException();
    if (error is ClientNotFoundException) return const LocalizedClientNotFoundException();
    if (error is DeletionUnconfirmedException) {
      return const LocalizedDeletionUnconfirmedException();
    }
    if (error is EquipmentNotFoundException) return const LocalizedEquipmentNotFoundException();
    if (error is GeocoderUnavailableException) {
      return const LocalizedGeocoderUnavailableException();
    }
    if (error is ProfileNotFoundException) return const LocalizedProfileNotFoundException();
    if (error is ServiceTypeNotFoundException) {
      return const LocalizedServiceTypeNotFoundException();
    }
    return LocalizedUnknownException(cause: error);
  }

  String message(BuildContext context);

  String title(BuildContext context) => context.l10n.errorGenericTitle;

  @override
  List<Object?> get props => const [];

  @override
  String toString() {
    final fields = props.where((p) => p != null).join(', ');
    return fields.isEmpty ? '$runtimeType' : '$runtimeType($fields)';
  }
}

/// Export and deletion failures.
final class const LocalizedAccountFailedException(final AccountFailure failure)
    extends LocalizedException {
  @override
  String message(BuildContext context) {
    final l10n = context.l10n;
    return switch (failure) {
      AccountFailure.offline => l10n.errorOffline,
      AccountFailure.unauthorized ||
      AccountFailure.reauthenticationRequired => l10n.errorSessionExpired,
      AccountFailure.notFound => l10n.errorClientNotFound,
      AccountFailure.server => l10n.errorAuthUnknown,
    };
  }

  @override
  List<Object?> get props => [failure];
}

final class const LocalizedAppointmentInPastException() extends LocalizedException {
  @override
  String message(BuildContext context) => context.l10n.errorAppointmentInPast;
}

final class const LocalizedAppointmentNotFoundException() extends LocalizedException {
  @override
  String message(BuildContext context) => context.l10n.errorAppointmentNotFound;
}

/// Sign-in, sign-up and password failures. Every value has a message, so a
/// button on Logowanie never fails silently.
final class const LocalizedAuthFailedException(final AuthFailure failure)
    extends LocalizedException {
  @override
  String message(BuildContext context) {
    final l10n = context.l10n;
    return switch (failure) {
      AuthFailure.invalidCredentials => l10n.errorAuthInvalidCredentials,
      AuthFailure.emailNotConfirmed => l10n.errorAuthEmailNotConfirmed,
      AuthFailure.emailTaken => l10n.errorAuthEmailTaken,
      AuthFailure.invalidEmail => l10n.errorAuthInvalidEmail,
      AuthFailure.weakPassword => l10n.errorAuthWeakPassword,
      AuthFailure.invalidCode => l10n.errorAuthInvalidCode,
      AuthFailure.resetIncomplete => l10n.errorAuthResetIncomplete,
      AuthFailure.passwordUnconfirmed => l10n.errorAuthPasswordUnconfirmed,
      AuthFailure.rateLimited => l10n.errorAuthRateLimited,
      AuthFailure.offline => l10n.errorOffline,
      AuthFailure.unknown => l10n.errorAuthUnknown,
    };
  }

  @override
  List<Object?> get props => [failure];
}

final class const LocalizedCatalogNotSyncedException() extends LocalizedException {
  @override
  String message(BuildContext context) => context.l10n.errorCatalogNotSynced;
}

final class const LocalizedClientNotFoundException() extends LocalizedException {
  @override
  String message(BuildContext context) => context.l10n.errorClientNotFound;
}

final class const LocalizedDeletionUnconfirmedException() extends LocalizedException {
  @override
  String message(BuildContext context) => context.l10n.errorDeletionUnconfirmed;
}

final class const LocalizedGeocoderUnavailableException() extends LocalizedException {
  @override
  String message(BuildContext context) => context.l10n.errorGeocoderUnavailable;
}

final class const LocalizedProfileNotFoundException() extends LocalizedException {
  @override
  String message(BuildContext context) => context.l10n.errorProfileNotFound;
}

final class const LocalizedContactsPermissionDeniedException() extends LocalizedException {
  @override
  String message(BuildContext context) => context.l10n.errorContactsPermissionDenied;
}

final class const LocalizedEquipmentNotFoundException() extends LocalizedException {
  @override
  String message(BuildContext context) => context.l10n.errorEquipmentNotFound;
}

final class const LocalizedServiceTypeNotFoundException() extends LocalizedException {
  @override
  String message(BuildContext context) => context.l10n.errorServiceTypeNotFound;
}

/// Fallback. The page swallows it (logged and reported instead of shown), so
/// every intentional error path needs a real subclass above.
final class const LocalizedUnknownException({required final Object cause})
    extends LocalizedException {
  @override
  String message(BuildContext context) => context.l10n.errorGenericTitle;

  @override
  List<Object?> get props => [cause];
}
