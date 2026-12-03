import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:test/test.dart';

void main() {
  const user = UserSession(userId: 'user-1');
  late UserSessionObserverImpl observer;

  setUp(() => observer = UserSessionObserverImpl());
  tearDown(() => observer.dispose());

  test('starts with no session', () {
    expect(observer.session, isNull);
  });

  test('watchSession replays the current session, then every change', () async {
    observer.session = user;
    final seen = <UserSession?>[];
    final subscription = observer.watchSession().listen(seen.add);
    await pumpEventQueue();

    observer.session = null;
    await pumpEventQueue();
    await subscription.cancel();

    expect(seen, [user, null]);
  });

  test('an equal session is not a change', () async {
    observer.session = user;
    final seen = <UserSession?>[];
    final subscription = observer.watchSession().listen(seen.add);
    await pumpEventQueue();

    observer.session = const UserSession(userId: 'user-1');
    await pumpEventQueue();
    await subscription.cancel();

    expect(seen, [user]);
  });
}
