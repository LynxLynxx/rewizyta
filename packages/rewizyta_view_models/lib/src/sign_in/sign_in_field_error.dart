import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';

/// What is wrong with a typed e-mail or code on Logowanie, named under the
/// field. The rules are `auth_rules.dart`; the wording is here.
enum SignInFieldError() {
  emailInvalid,
  codeInvalid;

  String localizedMessage(AppLocalizations l10n) => switch (this) {
    SignInFieldError.emailInvalid => l10n.signInEmailInvalid,
    SignInFieldError.codeInvalid => l10n.signInCodeInvalid(codeLength),
  };
}
