import 'package:rewizyta_models/rewizyta_models.dart';

/// Address → coordinates through the phone's own geocoder (Google's on
/// Android, Apple's on iOS); no paid API and no account.
abstract interface class GeocodingService() {
  /// The first match for [address], or null when nothing matches. Throws
  /// [GeocoderUnavailableException] when the geocoder can't answer: offline,
  /// none on the device, or no answer within the timeout.
  Future<LatLng?> locate(String address);
}
