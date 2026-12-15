import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

/// The phone's own geocoder through the geocoding plugin: Google's on Android,
/// Apple's on iOS. Only the address string it is given leaves the phone.
final class PlatformGeocodingService() implements GeocodingService {
  /// Built on first use, since the constructor needs the registered plugin.
  /// Polish results; `pl`, not `pl_PL`: Android reads the tag with
  /// `Locale.forLanguageTag`, which does not take an underscore.
  late final _geocoding = Geocoding(locale: const Locale('pl'));

  @override
  Future<LatLng?> locate(String address) async {
    // No implementation registered for this platform: `Geocoding()` would
    // fail its null check with an Error.
    if (GeocodingPlatformFactory.instance == null) {
      throw const GeocoderUnavailableException();
    }
    return await locationFrom(() => _geocoding.locationFromAddress(address));
  }
}

/// The first location [lookUp] returns, null for none, and
/// [GeocoderUnavailableException] for anything that kept the geocoder from
/// answering: a `PlatformException`, a `MissingPluginException` or no answer
/// within [timeout]. The timeout is load-bearing: on Android 13+ the plugin
/// (5.1.0) drops the geocoder's error callback, so a failed lookup never
/// completes on its own. On iOS an address with no match is not null but
/// unavailable: geocoding_darwin (1.0.3) reports every CLGeocoder error,
/// "no result" included, as the same `GeocodeAddressError` and hands Dart no
/// error code, so it cannot be told from a failed lookup.
@visibleForTesting
Future<LatLng?> locationFrom(
  Future<List<Location>> Function() lookUp, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  try {
    final first = (await lookUp().timeout(timeout)).firstOrNull;
    return first == null ? null : (lat: first.latitude, lng: first.longitude);
  } on Exception {
    throw const GeocoderUnavailableException();
  }
}
