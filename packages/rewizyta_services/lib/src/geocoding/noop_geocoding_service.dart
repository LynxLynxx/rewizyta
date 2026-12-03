import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/src/geocoding/geocoding_service.dart';

final class const NoopGeocodingService() implements GeocodingService {
  @override
  Future<LatLng?> locate(String address) async => null;
}
