import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta/app/integrations/android_caller_card_role_service.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('org.rsapps.rewizyta/caller_card_role');
  const service = AndroidCallerCardRoleService();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<String> calls;

  void answer(Object? Function() reply) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return reply();
    });
  }

  setUp(() => calls = []);

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  for (final access in CallerCardAccess.values) {
    test('S283: ${access.name} from the channel', () async {
      answer(() => access.name);

      expect(await service.access(), access);
      expect(await service.request(), access);
      expect(calls, ['access', 'request']);
    });
  }

  for (final (name, reply) in [
    ('an unknown name', () => 'granted'),
    ('no name', () => null),
    ('a PlatformException', () => throw PlatformException(code: 'x')),
  ]) {
    test('S283: $name counts as unsupported', () async {
      answer(reply);

      expect(await service.access(), CallerCardAccess.unsupported);
      expect(await service.request(), CallerCardAccess.unsupported);
    });
  }

  test('S283: openSettings calls the channel', () async {
    answer(() => null);

    await service.openSettings();

    expect(calls, ['openSettings']);
  });

  test('S283: a failing openSettings is swallowed', () async {
    answer(() => throw PlatformException(code: 'x'));

    await expectLater(service.openSettings(), completes);
  });
}
