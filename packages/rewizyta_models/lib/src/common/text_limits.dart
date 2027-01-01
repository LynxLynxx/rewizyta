/// The longest texts the app takes, in characters as the server counts them
/// (code points). The fields enforce them; the contact import cuts to them. A
/// text that is already longer is never cut.
abstract final class TextLimits() {
  static const note = 2000;
  static const address = 300;

  /// Names and titles, and the client search that matches them.
  static const name = 200;

  static const smsTemplate = 1000;

  /// The SMS sheet's text, handed to the phone's messaging app.
  static const smsText = 1000;

  static const email = 254;

  /// Far above what the server takes, so a pasted password is never shortened.
  static const password = 256;

  /// A number with its spaces and brackets.
  static const phone = 32;

  static const promoCode = 32;

  /// A code, a date, an hour, a number, a price, a postal code or the word
  /// that confirms a deletion.
  static const shortValue = 16;
}

/// [text], or its first [limit] code points.
String cutToLength(String text, int limit) =>
    text.length <= limit ? text : String.fromCharCodes(text.runes.take(limit));
