import 'package:equatable/equatable.dart';

/// How many characters of an SMS a reminder takes and how many SMS the gateway
/// sends for it.
final class const SmsLength({required final int characters, required final int segments})
    with Equatable {
  /// Plain ASCII goes in the 160-character GSM alphabet (153 per part of a
  /// longer message), where each of `^ { } [ ] \ ~ |` takes two characters; one
  /// other character, a Polish diacritic included, turns
  /// the whole message to UCS-2: 70 per SMS, 67 per part. Zero characters is
  /// zero SMS.
  factory of(String text) {
    final isPlain = text.runes.every((rune) => rune < 0x7F);
    final characters = text.runes.length + (isPlain ? _twoPlaces.allMatches(text).length : 0);
    final (single, part) = isPlain ? (160, 153) : (70, 67);
    final segments = characters == 0 ? 0 : (characters <= single ? 1 : (characters / part).ceil());
    return SmsLength(characters: characters, segments: segments);
  }

  static final _twoPlaces = RegExp(r'[\^{}\[\]\\~|]');

  /// The server does not send a reminder that needs more SMS than this.
  static const maxSegments = 3;

  bool get isTooLong => segments > maxSegments;

  @override
  List<Object?> get props => [characters, segments];
}
