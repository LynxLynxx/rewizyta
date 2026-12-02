import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart';
import 'package:rewizyta/app/integrations/platform_geocoding_service.dart';
import 'package:rewizyta_models/rewizyta_models.dart';

void main() {
  group('locationFrom', () {
    test('takes the first location', () async {
      final location = await locationFrom(
        () async => const [
          Location(latitude: 50.07, longitude: 22.24),
          Location(latitude: 52.1, longitude: 21),
        ],
      );

      expect(location, (lat: 50.07, lng: 22.24));
    });

    test('is null when nothing matches', () async {
      expect(await locationFrom(() async => const []), isNull);
    });

    test('a platform error or a missing plugin means the geocoder is unavailable', () async {
      for (final error in [
        PlatformException(code: 'GeocodeAddressError'),
        MissingPluginException(),
      ]) {
        await expectLater(
          locationFrom(() async => throw error),
          throwsA(isA<GeocoderUnavailableException>()),
          reason: '$error',
        );
      }
    });

    test('no answer in time means the geocoder is unavailable', () async {
      final never = Completer<List<Location>>();

      await expectLater(
        locationFrom(() => never.future, timeout: const Duration(milliseconds: 10)),
        throwsA(isA<GeocoderUnavailableException>()),
      );
    });
  });
}
