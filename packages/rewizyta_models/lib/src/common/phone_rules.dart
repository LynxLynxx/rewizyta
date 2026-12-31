final _e164 = RegExp(r'^\+[1-9]\d{6,14}$');
final _separators = RegExp(r'[\s().\p{Cf}-]', unicode: true);
final _nationalNumber = RegExp(r'^\d{9}$');

/// Whether [phone] is E.164: `+`, a country code that does not start with 0,
/// 7 to 15 digits in all.
bool isE164(String phone) => _e164.hasMatch(phone);

/// Drops separators, and the invisible direction marks a number copied from a
/// messenger carries (`\p{Cf}`), and reads a bare nine-digit number as
/// Polish. Anything else is returned as typed, for [isE164] to reject. Null
/// for blank text.
String? normalizePhone(String? phone) {
  final compact = phone?.trim().replaceAll(_separators, '');
  if (compact == null || compact.isEmpty) return null;
  if (compact.startsWith('00')) return '+${compact.substring(2)}';
  if (_nationalNumber.hasMatch(compact)) return '+48$compact';
  return compact;
}

final _polishNumber = RegExp(r'^\+48[0-9]{9}$');

/// Whether the SMS job sends to [e164]: `+48` and nine digits, as
/// `claim_due_sms` checks it.
bool isPolishNumber(String e164) => _polishNumber.hasMatch(e164);
