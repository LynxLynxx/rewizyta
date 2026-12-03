/// The shortest new password. Kept in step with `minimum_password_length` in
/// `supabase/config.toml` and the hosted projects' auth settings. Only new
/// passwords are checked: sign-in takes whatever the account has.
const minPasswordLength = 8;

/// Digits in the code the auth mail carries: `otp_length` in
/// `supabase/config.toml` and the hosted projects.
const codeLength = 6;

final _emailShape = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// `x@y.z`, after trimming. The server checks the rest.
bool isEmailAddress(String email) => _emailShape.hasMatch(email.trim());

/// The digits of a typed or pasted code, so "123 456" reads as "123456".
String codeDigits(String code) => code.replaceAll(RegExp(r'\D'), '');
