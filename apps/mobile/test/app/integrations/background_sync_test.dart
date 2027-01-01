import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta/app/config/app_config.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/app/integrations/background_sync.dart';
import 'package:rewizyta/app/integrations/encrypted_database.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_repositories/rewizyta_repositories.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

class MockAuthApi() extends Mock implements AuthApi;

class MockSyncService() extends Mock implements SyncService;

/// A server whose push is held back by [hold] and can fail.
final class FakeSyncApi() implements SyncApi {
  final pushCalled = Completer<void>();
  Completer<void>? hold;
  bool fails = false;
  int pushes = 0;
  int pulls = 0;

  @override
  Future<SyncPushResponse> push(SyncChanges changes) async {
    pushes++;
    if (!pushCalled.isCompleted) pushCalled.complete();
    await hold?.future;
    if (fails) throw const SyncFailedException(SyncFailure.offline);
    return const SyncPushResponse();
  }

  @override
  Future<SyncPullResponse> pull(DateTime? since) async {
    pulls++;
    return SyncPullResponse(serverNow: DateTime.utc(2026, 12, 31, 10));
  }
}

/// The app as a test drives it: a port under the app's name that records what
/// it is asked and answers only when told.
final class FakeApp() {
  final asked = Completer<SendPort>();
  int asks = 0;
  final _port = ReceivePort();

  void register() {
    _port.listen((message) {
      if (message case ['ask', final SendPort reply]) {
        asks++;
        if (!asked.isCompleted) asked.complete(reply);
      }
    });
    IsolateNameServer.removePortNameMapping(appPortName);
    IsolateNameServer.registerPortWithName(_port.sendPort, appPortName);
  }

  void close() => _port.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const local = AppConfig(supabaseUrl: '', supabaseKey: '', posthogApiKey: '', posthogHost: '');
  const backend = AppConfig(
    supabaseUrl: 'https://backend.invalid',
    supabaseKey: 'sb_publishable_test',
    posthogApiKey: '',
    posthogHost: '',
  );
  const user = UserSession(userId: 'user-1');
  const short = Duration(milliseconds: 100);
  late Directory temp;
  late FakeSyncApi api;
  late MockAuthApi auth;
  late UserSession? session;
  late List<String> started;
  late bool isOpenAtSupabaseDispose;
  late List<FakeApp> apps;
  late List<ReceivePort> ports;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    temp = Directory.systemTemp.createTempSync('rewizyta_background_sync');
    FlutterSecureStorage.setMockInitialValues({});
    messenger.setMockMethodCallHandler(pathProvider, (call) async => temp.path);
    api = FakeSyncApi();
    auth = MockAuthApi();
    session = user;
    started = [];
    apps = [];
    ports = [];
    IsolateNameServer.removePortNameMapping(appPortName);
    IsolateNameServer.removePortNameMapping(taskPortName);
  });

  tearDown(() async {
    // A test that failed with a push held would hang the reset below.
    if (api.hold case final hold? when !hold.isCompleted) hold.complete();
    for (final app in apps) {
      app.close();
    }
    for (final port in ports) {
      port.close();
    }
    await Dependencies.instance.reset;
    messenger.setMockMethodCallHandler(pathProvider, null);
    temp.deleteSync(recursive: true);
  });

  FakeApp app() {
    final app = FakeApp();
    apps.add(app);
    return app;
  }

  /// The app's real half, as bootstrap calls it.
  Future<void> startApp({
    Future<void>? ready,
    Future<void> Function()? sync,
    Duration stopWait = const Duration(seconds: 30),
  }) async {
    ports.add(
      await takeOverSync(
        ready: ready ?? Future.value(),
        sync: sync ?? () async {},
        stopWait: stopWait,
      ),
    );
  }

  /// The task with the real container; only the server and the session are fake.
  BackgroundSyncTask task({
    Future<void> Function()? initSupabase,
    Future<void> Function()? beforeContainer,
    Future<void> Function()? afterContainer,
    Future<void> Function()? onSupabaseDispose,
    Duration appWait = short,
  }) => BackgroundSyncTask(
    initSupabase: () async {
      await initSupabase?.call();
      started.add('supabase');
    },
    disposeSupabase: () async {
      isOpenAtSupabaseDispose = Dependencies.instance.isInitialized;
      started.add('supabase disposed');
      await onSupabaseDispose?.call();
    },
    initContainer: () async {
      started.add('container');
      await beforeContainer?.call();
      await Dependencies.instance.init(config: local);
      when(() => auth.currentSession).thenReturn(session);
      when(auth.watchSession).thenAnswer((_) => const Stream.empty());
      // Lazy and without a dispose hook, so the order of disposal stays.
      await GetIt.instance.unregister<AuthApi>();
      await GetIt.instance.unregister<SyncApi>();
      GetIt.instance
        ..registerSingleton<AuthApi>(auth)
        ..registerSingleton<SyncApi>(api);
      await afterContainer?.call();
    },
    appWait: appWait,
  );

  /// One client saved offline, so the outbox has something to send.
  Future<void> addOfflineClient() async {
    await Dependencies.instance.init(config: local);
    await GetIt.instance<ClientsService>().saveClient(name: 'Jan', phone: '+48 601 234 567');
    await Dependencies.instance.reset;
  }

  /// The database as the next start of the app finds it.
  Future<({int pending, String? pulledAt, String? deletionSentFor})> stored() async {
    final db = AppDatabase(openEncryptedDatabase());
    final state = SyncStateRepositoryImpl(db);
    final result = (
      pending: (await SyncRepositoryImpl(db).pending(limit: 100)).length,
      pulledAt: await state.read(SyncStateKey.lastPulledAt),
      deletionSentFor: await state.read(SyncStateKey.deletionSentFor),
    );
    await db.close();
    return result;
  }

  bool taskPortIsGone() => IsolateNameServer.lookupPortByName(taskPortName) == null;

  group('the task', () {
    test('S177: without a session it ends without opening the database', () async {
      session = null;

      expect(await task().run(), isTrue);

      expect(started, ['supabase', 'container', 'supabase disposed']);
      expect(temp.listSync(), isEmpty);
      expect(api.pushes + api.pulls, 0);
      expect(taskPortIsGone(), isTrue);
    });

    test('S178: when the app answers it waits for the second answer and opens nothing', () async {
      final running = app()..register();
      var isOver = false;
      final run = task().run().whenComplete(() => isOver = true);

      final reply = await running.asked.future;
      reply.send('alive');
      await Future<void>.delayed(short * 3);
      expect(isOver, isFalse);
      reply.send('done');

      expect(await run, isTrue);
      expect(started, isEmpty);
      expect(temp.listSync(), isEmpty);
      expect(taskPortIsGone(), isTrue);
    });

    test('S179: a port that nobody answers: it runs by itself after the waiting time', () async {
      await addOfflineClient();
      final dead = ReceivePort();
      IsolateNameServer.registerPortWithName(dead.sendPort, appPortName);
      dead.close();
      final watch = Stopwatch()..start();

      expect(await task().run(), isTrue);

      expect(watch.elapsed, greaterThanOrEqualTo(short));
      // A normal end closes the database first.
      expect(isOpenAtSupabaseDispose, isFalse);
      expect((api.pushes, api.pulls), (1, 1));
      expect((await stored()).pending, 0);
      expect(started, ['supabase', 'container', 'supabase disposed']);
      expect(taskPortIsGone(), isTrue);
    });

    test(
      'an app that registers during the wait after a stale port is asked, and left to it',
      () async {
        final dead = ReceivePort();
        IsolateNameServer.registerPortWithName(dead.sendPort, appPortName);
        dead.close();
        final run = task().run();
        var syncs = 0;
        // It finds no task yet: only the task's second look can bring them together.
        await startApp(sync: () async => syncs++);

        expect(await run, isTrue);
        expect(syncs, 1);
        expect(started, isEmpty);
      },
    );

    test(
      'an app that registers after the first look found none is asked, and left to it',
      () async {
        final late = app();
        var looks = 0;
        var isPublished = false;
        final run = BackgroundSyncTask(
          initSupabase: () async => started.add('supabase'),
          disposeSupabase: () async {},
          initContainer: () async => started.add('container'),
          appWait: short,
          lookupPort: (name) {
            if (looks++ > 0) {
              // Or an app starting right after this look would not find the task.
              isPublished = !taskPortIsGone();
              return IsolateNameServer.lookupPortByName(name);
            }
            late.register();
            return null;
          },
        ).run();

        (await late.asked.future)
          ..send('alive')
          ..send('done');

        expect(await run, isTrue);
        expect(late.asks, 1);
        expect(isPublished, isTrue);
        expect(started, isEmpty);
      },
    );

    test('an answer that arrives after the wait stops its own run before the sync', () async {
      await addOfflineClient();
      final slow = app()..register();
      final supabase = Completer<void>();
      final run = task(initSupabase: () => supabase.future).run();

      final reply = await slow.asked.future;
      await Future<void>.delayed(short * 3);
      reply.send('alive');
      await Future<void>.delayed(short);
      supabase.complete();

      expect(await run, isTrue);
      expect(started, ['supabase', 'supabase disposed']);
      expect(api.pushes, 0);
    });

    test('a first answer that arrives during the second wait is enough', () async {
      final slow = app()..register();
      final silent = app();
      final run = task().run();

      final reply = await slow.asked.future;
      silent.register();
      await silent.asked.future;
      reply
        ..send('alive')
        ..send('done');

      expect(await run, isTrue);
      expect(started, isEmpty);
    });

    test(
      'an app that starts during the start-up: no sync, nothing opened after the answer',
      () async {
        await addOfflineClient();
        final supabase = Completer<void>();
        final entered = Completer<void>();
        final run = task(
          initSupabase: () {
            entered.complete();
            return supabase.future;
          },
        ).run();
        await entered.future;

        var isAnswered = false;
        final appStart = startApp().then((_) => isAnswered = true);
        await Future<void>.delayed(short);
        expect(isAnswered, isFalse);
        supabase.complete();
        await appStart;

        expect(started, ['supabase', 'supabase disposed']);
        expect(await run, isTrue);
        expect(api.pushes, 0);
        expect(taskPortIsGone(), isTrue);
      },
    );

    test('S180: a stop during a sync closes the database before the answer, and nothing is '
        'stored after it', () async {
      await addOfflineClient();
      api.hold = Completer<void>();
      final run = task().run();
      await api.pushCalled.future;
      final db = GetIt.instance<AppDatabase>();

      var isAnswered = false;
      final appStart = startApp().then((_) => isAnswered = true);
      await Future<void>.delayed(short);
      // The request is still out.
      expect(isAnswered, isFalse);
      // A stop closes Supabase without waiting for it.
      expect(isOpenAtSupabaseDispose, isTrue);
      api.hold!.complete();
      await appStart;

      expect(Dependencies.instance.isInitialized, isFalse);
      await expectLater(db.customSelect('SELECT 1').get(), throwsA(anything));
      expect(started.last, 'supabase disposed');
      expect(await run, isTrue);
      final after = await stored();
      expect(after.pending, greaterThan(0));
      expect(after.pulledAt, isNull);
      expect(api.pulls, 0);
    });

    test('S180: a push that fails after a stop leaves the outbox, and nothing is pulled', () async {
      await addOfflineClient();
      final before = (await stored()).pending;
      api
        ..hold = Completer<void>()
        ..fails = true;
      final run = task().run();
      await api.pushCalled.future;
      final db = GetIt.instance<AppDatabase>();

      final appStart = startApp();
      await Future<void>.delayed(short);
      api.hold!.complete();
      await appStart;

      await expectLater(db.customSelect('SELECT 1').get(), throwsA(anything));
      expect(await run, isTrue);
      expect((await stored()).pending, before);
      expect(api.pulls, 0);
    });

    test('S180: a Supabase that fails to close is not answered before the database is', () async {
      await addOfflineClient();
      api.hold = Completer<void>();
      final run = task(onSupabaseDispose: () async => throw StateError('no')).run();
      await api.pushCalled.future;

      var isAnswered = false;
      final appStart = startApp().then((_) => isAnswered = true);
      await Future<void>.delayed(short);
      expect(isAnswered, isFalse);
      api.hold!.complete();
      await appStart;

      expect(Dependencies.instance.isInitialized, isFalse);
      expect(await run, isTrue);
    });

    test('S180: an answer that lands while Supabase closes is dropped', () async {
      await addOfflineClient();
      final before = (await stored()).pending;
      api.hold = Completer<void>();
      final background = task(
        onSupabaseDispose: () async {
          api.hold!.complete();
          await Future<void>.delayed(short);
        },
      );
      final run = background.run();
      await api.pushCalled.future;

      await background.stop();

      expect(await run, isTrue);
      expect((await stored()).pending, before);
      expect(api.pulls, 0);
    });

    test('every stop asked for during a run is answered', () async {
      await addOfflineClient();
      api.hold = Completer<void>();
      final run = task().run();
      await api.pushCalled.future;
      final port = IsolateNameServer.lookupPortByName(taskPortName)!;
      final answers = [ReceivePort(), ReceivePort()];
      ports.addAll(answers);
      final stopped = [for (final answer in answers) answer.first];

      for (final answer in answers) {
        port.send(['stop', answer.sendPort]);
      }
      await Future<void>.delayed(short);
      api.hold!.complete();

      expect(await Future.wait(stopped).timeout(const Duration(seconds: 5)), [
        'stopped',
        'stopped',
      ]);
      expect(await run, isTrue);
    });

    test('S180: a late push answer after the app marked a deletion leaves the mark', () async {
      await addOfflineClient();
      api.hold = Completer<void>();
      final run = task().run();
      await api.pushCalled.future;

      // The request hangs, so the app goes on without the answer.
      await startApp(stopWait: short);
      final db = AppDatabase(openEncryptedDatabase());
      await SyncStateRepositoryImpl(db).write(SyncStateKey.deletionSentFor, user.userId);
      await db.close();
      api.hold!.complete();

      expect(await run, isTrue);
      final after = await stored();
      expect(after.deletionSentFor, user.userId);
      expect(after.pending, greaterThan(0));
      expect(api.pulls, 0);
    });

    test('S181: a failed sync still reports success, and the outbox keeps its entries', () async {
      await addOfflineClient();
      final before = (await stored()).pending;
      api.fails = true;

      expect(await task().run(), isTrue);

      expect(api.pushes, 1);
      expect(before, greaterThan(0));
      expect((await stored()).pending, before);
    });

    test('a start-up that throws still reports success and removes its port', () async {
      expect(await task(initSupabase: () async => throw StateError('no')).run(), isTrue);

      expect(started, isEmpty);
      expect(taskPortIsGone(), isTrue);
    });

    test('onTaskStopped during a sync ends the run', () async {
      await addOfflineClient();
      api.hold = Completer<void>();
      final running = task();
      final run = running.run();
      await api.pushCalled.future;

      final stop = running.stop();
      api.hold!.complete();
      await stop;

      expect(Dependencies.instance.isInitialized, isFalse);
      expect(started.last, 'supabase disposed');
      expect(taskPortIsGone(), isTrue);
      expect(await run, isTrue);
      expect(api.pulls, 0);
    });

    test('onTaskStopped while it only waits for the app ends the wait', () async {
      final running = app()..register();
      final background = task();
      final run = background.run();
      (await running.asked.future).send('alive');
      // Delivered, so it now waits for the second answer.
      await Future<void>.delayed(short);

      await background.stop();

      expect(await run.timeout(const Duration(seconds: 5)), isTrue);
      expect(started, isEmpty);
    });

    test('a stop during the container start waits for it, then starts nothing more', () async {
      final container = Completer<void>();
      final entered = Completer<void>();
      final background = task(
        beforeContainer: () {
          entered.complete();
          return container.future;
        },
      );
      final run = background.run();
      await entered.future;

      var isStopped = false;
      final stop = background.stop().then((_) => isStopped = true);
      await Future<void>.delayed(short);
      expect(isStopped, isFalse);
      container.complete();
      await stop;

      expect(await run, isTrue);
      expect(Dependencies.instance.isInitialized, isFalse);
      verifyNever(() => auth.currentSession);
      expect(api.pushes, 0);
    });

    test('a container that fails halfway is still reset', () async {
      expect(await task(afterContainer: () async => throw StateError('no')).run(), isTrue);

      expect(Dependencies.instance.isInitialized, isFalse);
      expect(started.last, 'supabase disposed');
    });

    test('S437: a database it starts anew leaves the notice to the app', () async {
      await addOfflineClient();
      await const FlutterSecureStorage().delete(key: databaseKeyName);

      await task().run();

      expect(await const FlutterSecureStorage().read(key: databaseResetKey), isNotNull);
      expect((await stored()).pending, 0);
    });

    test('it runs the sync and never SyncService.init', () async {
      final sync = MockSyncService();
      when(sync.sync).thenAnswer((_) async {});

      await task(
        afterContainer: () async {
          await GetIt.instance.unregister<SyncService>();
          GetIt.instance.registerSingleton<SyncService>(sync);
        },
      ).run();

      verify(sync.sync).called(1);
      verifyNever(sync.init);
    });

    test('it takes the name over from a task that left its port behind', () async {
      session = null;
      final stale = ReceivePort();
      ports.add(stale);
      IsolateNameServer.registerPortWithName(stale.sendPort, taskPortName);
      SendPort? published;

      await task(
        initSupabase: () async => published = IsolateNameServer.lookupPortByName(taskPortName),
      ).run();

      expect(published, isNot(stale.sendPort));
      expect(taskPortIsGone(), isTrue);
    });

    test('a stop that arrives together with the normal end is answered', () async {
      session = null;
      late Future<void> appStart;
      final background = BackgroundSyncTask(
        initSupabase: () async {},
        // The last step of the teardown.
        disposeSupabase: () async {
          appStart = startApp();
          await Future<void>.delayed(short);
        },
        initContainer: () async {
          await Dependencies.instance.init(config: local);
        },
        appWait: short,
      );

      expect(await background.run(), isTrue);
      await appStart.timeout(const Duration(seconds: 5));

      expect(taskPortIsGone(), isTrue);
    });

    test('a stop that reaches it after its end is answered too', () async {
      session = null;
      late SendPort port;
      await task(
        initSupabase: () async => port = IsolateNameServer.lookupPortByName(taskPortName)!,
      ).run();
      final answer = ReceivePort();

      port.send(['stop', answer.sendPort]);

      expect(await answer.first.timeout(const Duration(seconds: 5)), 'stopped');
    });

    test('it leaves a task port that is not its own', () async {
      session = null;
      final other = ReceivePort();
      ports.add(other);

      await task(
        initSupabase: () async {
          IsolateNameServer.removePortNameMapping(taskPortName);
          IsolateNameServer.registerPortWithName(other.sendPort, taskPortName);
        },
      ).run();

      expect(IsolateNameServer.lookupPortByName(taskPortName), other.sendPort);
    });
  });

  group('the app', () {
    /// A task's port that answers only when told.
    Future<SendPort> askedToStop(ReceivePort port) async =>
        ((await port.first) as List<Object?>)[1]! as SendPort;

    test('asks the task to stop, and goes on to Supabase only after its answer', () async {
      final running = ReceivePort();
      IsolateNameServer.registerPortWithName(running.sendPort, taskPortName);
      final old = app()..register();
      var goesOn = false;
      final appStart = startApp().then((_) => goesOn = true);

      final reply = await askedToStop(running);
      // Its own port is out before it looks for the task, in place of an old one.
      final own = IsolateNameServer.lookupPortByName(appPortName);
      expect(own, isNotNull);
      await Future<void>.delayed(short);
      expect(goesOn, isFalse);
      expect(old.asks, 0);
      reply.send('stopped');
      await appStart;

      expect(own, ports.single.sendPort);
    });

    test('S180: without an answer it goes on after three seconds', () async {
      final dead = ReceivePort();
      IsolateNameServer.registerPortWithName(dead.sendPort, taskPortName);
      dead.close();
      final watch = Stopwatch()..start();

      ports.add(await takeOverSync(ready: Future.value(), sync: () async {}));

      expect(watch.elapsed, greaterThanOrEqualTo(const Duration(seconds: 3)));
      expect(watch.elapsed, lessThan(const Duration(seconds: 6)));
      // The next start does not wait for it again.
      expect(IsolateNameServer.lookupPortByName(taskPortName), isNull);
    });

    test('the port of a newer task stays when the wait for the old one ends', () async {
      final old = ReceivePort();
      final newer = ReceivePort();
      ports.addAll([old, newer]);
      IsolateNameServer.registerPortWithName(old.sendPort, taskPortName);

      final appStart = startApp(stopWait: short);
      IsolateNameServer.removePortNameMapping(taskPortName);
      IsolateNameServer.registerPortWithName(newer.sendPort, taskPortName);
      await appStart;

      expect(IsolateNameServer.lookupPortByName(taskPortName), newer.sendPort);
    });

    test('answers a task at once, and again only after its own sync has ended', () async {
      final ready = Completer<void>();
      final sync = Completer<void>();
      var syncs = 0;
      await startApp(
        ready: ready.future,
        sync: () {
          syncs++;
          return sync.future;
        },
      );
      final answers = <Object?>[];
      final reply = ReceivePort()..listen(answers.add);
      ports.add(reply);

      IsolateNameServer.lookupPortByName(appPortName)!.send(['ask', reply.sendPort]);
      await Future<void>.delayed(short);
      expect(answers, ['alive']);
      expect(syncs, 0);
      ready.complete();
      await Future<void>.delayed(short);
      expect(answers, ['alive']);
      expect(syncs, 1);
      sync.complete();
      await Future<void>.delayed(short);

      expect(answers, ['alive', 'done']);
    });
  });

  group('the schedule', () {
    late StreamController<UserSession?> sessions;
    late List<String> calls;

    setUp(() {
      sessions = StreamController<UserSession?>();
      calls = [];
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      return sessions.close();
    });

    StreamSubscription<void>? schedule({
      AppConfig config = backend,
      Future<void> Function()? register,
    }) => scheduleBackgroundSync(
      sessions.stream,
      config: config,
      register: register ?? () async => calls.add('register'),
      cancel: () async => calls.add('cancel'),
    );

    test('S182: a sign-in registers the task once, a sign-out cancels it', () async {
      schedule();

      sessions
        ..add(null)
        ..add(user)
        ..add(const UserSession(userId: 'user-2'))
        ..add(null);
      await pumpEventQueue();

      expect(calls, ['cancel', 'register', 'cancel']);
    });

    test('S182: iOS registers and cancels nothing', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      expect(schedule(), isNull);
      sessions.stream.listen((_) {});
      sessions.add(user);
      await pumpEventQueue();

      expect(calls, isEmpty);
    });

    test('S182: a build without a backend registers and cancels nothing', () async {
      expect(schedule(config: local), isNull);
      sessions.stream.listen((_) {});
      sessions.add(user);
      await pumpEventQueue();

      expect(calls, isEmpty);
    });

    test('a sign-out waits for the registration before it', () async {
      final registered = Completer<void>();
      schedule(
        register: () async {
          await registered.future;
          calls.add('register');
        },
      );

      sessions
        ..add(user)
        ..add(null);
      await pumpEventQueue();
      expect(calls, isEmpty);
      registered.complete();
      await pumpEventQueue();

      expect(calls, ['register', 'cancel']);
    });

    test('a failed registration stops neither the start nor the next call', () async {
      schedule(register: () async => throw PlatformException(code: 'no'));

      sessions
        ..add(user)
        ..add(null);
      await pumpEventQueue();

      expect(calls, ['cancel']);
    });
  });
}
