import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

void main() {
  test('S283: the no-op says unsupported, before and after asking', () async {
    const service = NoopCallerCardRoleService();

    expect(await service.access(), CallerCardAccess.unsupported);
    expect(await service.request(), CallerCardAccess.unsupported);
    await service.openSettings();
  });
}
