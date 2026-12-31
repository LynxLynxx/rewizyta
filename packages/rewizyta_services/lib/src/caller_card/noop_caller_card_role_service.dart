import 'package:rewizyta_services/src/caller_card/caller_card_role_service.dart';

final class const NoopCallerCardRoleService() implements CallerCardRoleService {
  @override
  Future<CallerCardAccess> access() async => CallerCardAccess.unsupported;

  @override
  Future<CallerCardAccess> request() async => CallerCardAccess.unsupported;

  @override
  Future<void> openSettings() async {}
}
