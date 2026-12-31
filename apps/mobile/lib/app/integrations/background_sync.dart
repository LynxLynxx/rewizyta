/// The periodic background sync (docs/TRD.md, "Platform notes"), and all the
/// use of `workmanager`.
///
/// WorkManager runs the task in an engine of its own, maybe in the process of a
/// running app, and only one of the two may sync: each engine has its own
/// streams, and a session is meant for one client. They find each other through
/// [IsolateNameServer], and both publish their port before they look for the
/// other's, so whatever the order, one of them sees the other. The app comes
/// first. The engines are separate isolate groups, so a message holds only
/// Strings, Lists and SendPorts.
library;

import 'dart:async';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:rewizyta/app/config/app_config.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/app/integrations/secure_auth_storage.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workmanager/workmanager.dart';

const appPortName = 'org.rsapps.rewizyta.sync.app';
const taskPortName = 'org.rsapps.rewizyta.sync.task';

/// The unique name of the periodic work, and its task name.
const _workName = 'org.rsapps.rewizyta.sync';

// App or task to the other: [_ask or _stop, the port to answer to].
const _ask = 'ask';
const _stop = 'stop';
// The answers.
const _alive = 'alive';
const _done = 'done';
const _stopped = 'stopped';

/// The app's half. Call it before Supabase or the database is used: it
/// publishes the app's port, then asks a running task to stop and waits at most
/// [stopWait] for it.
///
/// A task that asks the app is answered at once, then again when this app's own
/// [sync] has ended, which starts once [ready] completes. Returns the port, for
/// a test to close.
Future<ReceivePort> takeOverSync({
  required Future<void> ready,
  required Future<void> Function() sync,
  Duration stopWait = const Duration(seconds: 3),
}) async {
  final port = ReceivePort()
    ..listen((message) async {
      if (message case [_ask, final SendPort reply]) {
        reply.send(_alive);
        await ready;
        await sync();
        reply.send(_done);
      }
    });
  IsolateNameServer.removePortNameMapping(appPortName);
  IsolateNameServer.registerPortWithName(port.sendPort, appPortName);

  if (IsolateNameServer.lookupPortByName(taskPortName) case final task?) {
    final answer = ReceivePort();
    task.send([_stop, answer.sendPort]);
    await answer.first.timeout(
      stopWait,
      // The task's engine is gone, or too busy to answer: the next start must
      // not wait for it again. A newer task's port stays.
      onTimeout: () {
        if (IsolateNameServer.lookupPortByName(taskPortName) == task) {
          IsolateNameServer.removePortNameMapping(taskPortName);
        }
      },
    );
    answer.close();
  }
  return port;
}

/// Keeps the periodic task registered while somebody is signed in, on Android
/// in a build with a backend; elsewhere it does nothing and returns null.
/// [sessions] is `AuthService.watchSession`. One call at a time, so a quick
/// sign-out is not overtaken by the registration before it.
StreamSubscription<void>? scheduleBackgroundSync(
  Stream<UserSession?> sessions, {
  required AppConfig config,
  Future<void> Function() register = _registerPeriodicSync,
  Future<void> Function() cancel = _cancelPeriodicSync,
}) {
  if (!config.hasSupabase || defaultTargetPlatform != TargetPlatform.android) return null;
  return sessions
      .map((session) => session != null)
      .distinct()
      .asyncMap((isSignedIn) async {
        try {
          await (isSignedIn ? register() : cancel());
        } on Object catch (error) {
          debugPrint('Background sync scheduling failed: ${error.runtimeType}');
        }
      })
      .listen((_) {});
}

Future<void> _registerPeriodicSync() async {
  await Workmanager().initialize(backgroundSyncDispatcher);
  await Workmanager().registerPeriodicTask(
    _workName,
    _workName,
    frequency: const Duration(minutes: 15),
    constraints: Constraints(networkType: NetworkType.connected),
    // Takes a release's new settings without cancelling a run under way or
    // restarting the period at every app start.
    existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
  );
}

Future<void> _cancelPeriodicSync() => Workmanager().cancelByUniqueName(_workName);

/// What WorkManager runs in the task's engine.
@pragma('vm:entry-point')
void backgroundSyncDispatcher() {
  // The default printers would log an error's text, which can quote data.
  PlatformDispatcher.instance.onError = (error, _) {
    debugPrint('Background sync failed: ${error.runtimeType}');
    return true;
  };
  FlutterError.onError = (details) {
    debugPrint('Background sync failed: ${details.exception.runtimeType}');
  };

  final config = AppConfig.fromEnvironment();
  final task = BackgroundSyncTask(
    initSupabase: () async {
      DartPluginRegistrant.ensureInitialized();
      await Supabase.initialize(
        url: config.supabaseUrl,
        publishableKey: config.supabaseKey,
        authOptions: SecureAuthStorage.authOptions,
        debug: false,
      );
    },
    disposeSupabase: () => Supabase.instance.dispose(),
    initContainer: () => Dependencies.instance.init(config: config),
  );
  Workmanager().executeTask((_, _) => task.run(), onTaskStopped: (_, _) => task.stop());
}

/// The task's half: one run, in an engine of its own. When the app answers,
/// it only waits for the app's sync. Otherwise it starts what a sync needs and
/// runs one, without `SyncService.init` (which would start a second run) and
/// without PostHog, whose services do nothing before `init`.
final class BackgroundSyncTask({
  required final Future<void> Function() initSupabase,
  required final Future<void> Function() disposeSupabase,
  required final Future<void> Function() initContainer,
  final Duration appWait = const Duration(seconds: 2),

  /// A test's way to start an app between the first look and the second.
  final SendPort? Function(String name) lookupPort = IsolateNameServer.lookupPortByName,
}) {
  final _replies = ReceivePort();
  final _appAlive = Completer<void>();
  final _appDone = Completer<void>();
  final _stopRequested = Completer<void>();
  final _stopReplies = <SendPort>[];

  /// The start-up step under way; the teardown waits for it.
  Future<void> _step = Future.value();
  Future<void>? _ending;
  ReceivePort? _port;
  SyncService? _sync;
  bool _isAlone = false;
  bool _hasEnded = false;
  bool _hasSupabase = false;
  bool _hasContainer = false;

  bool get _isStopped => _stopRequested.isCompleted;

  /// Always true: the next period is the retry, and the outbox keeps what was
  /// not sent.
  Future<bool> run() async {
    _replies.listen((message) {
      if (message == _alive && !_appAlive.isCompleted) {
        _appAlive.complete();
        // Too late to leave the run to the app, so this one gets out of its way.
        if (_isAlone) unawaited(stop());
      }
      if (message == _done && !_appDone.isCompleted) _appDone.complete();
    });
    try {
      await _run();
    } on Object catch (error) {
      // The type only: an error's text can quote data or a token.
      debugPrint('Background sync failed: ${error.runtimeType}');
    } finally {
      await _end();
    }
    return true;
  }

  /// Ends the run: nothing more is started or stored. Completes when the
  /// database is closed. Called for the app's request and by WorkManager
  /// (`onTaskStopped`), after which it destroys the engine.
  Future<void> stop() {
    if (!_isStopped) _stopRequested.complete();
    return _end();
  }

  Future<void> _run() async {
    final first = lookupPort(appPortName);
    if (first != null) await _askApp(first);
    if (!_appAlive.isCompleted && !_isStopped) {
      _publishPort();
      // Again, now that an app starting from here on finds this task.
      final second = lookupPort(appPortName);
      if (second != null && second != first) await _askApp(second);
    }
    if (_appAlive.isCompleted) {
      await Future.any([_appDone.future, _stopRequested.future]);
      return;
    }

    _isAlone = true;
    final started =
        await _start(() async {
          await initSupabase();
          _hasSupabase = true;
        }) &&
        await _start(() {
          // Before the call: one that fails halfway is reset too.
          _hasContainer = true;
          return initContainer();
        });
    if (!started) return;
    final auth = Dependencies.instance.get<AuthService>()..init();
    // Before the database is touched: it opens on first use.
    if (auth.session == null) return;
    await (_sync = Dependencies.instance.get<SyncService>()).sync();
  }

  Future<void> _askApp(SendPort app) async {
    app.send([_ask, _replies.sendPort]);
    await Future.any([
      _appAlive.future,
      _stopRequested.future,
    ]).timeout(appWait, onTimeout: () {});
  }

  void _publishPort() {
    final port = ReceivePort()
      ..listen((message) {
        if (message case [_stop, final SendPort reply]) {
          if (_hasEnded) {
            reply.send(_stopped);
          } else {
            _stopReplies.add(reply);
            unawaited(stop());
          }
        }
      });
    IsolateNameServer.removePortNameMapping(taskPortName);
    IsolateNameServer.registerPortWithName(port.sendPort, taskPortName);
    _port = port;
  }

  /// False when stopped, before [step] or during it.
  Future<bool> _start(Future<void> Function() step) async {
    if (_isStopped) return false;
    await (_step = step());
    return !_isStopped;
  }

  /// One teardown, for a stop and for a normal end.
  Future<void> _end() => _ending ??= _tearDown();

  Future<void> _tearDown() async {
    try {
      // So that nothing is started behind the reset.
      await _step.then((_) {}, onError: (Object _) {});
      if (_isStopped && _hasSupabase) {
        // Supabase cannot wait for the run here: a token refresh answered after
        // the app signed out, or in as somebody else, would be written over the
        // app's session. SyncService goes first, so it stores nothing from here
        // on; the reset below waits for its run.
        unawaited(_sync?.dispose());
        try {
          await disposeSupabase();
        } finally {
          await _resetContainer();
        }
      } else {
        await _resetContainer();
        if (_hasSupabase) await disposeSupabase();
      }
    } on Object catch (error) {
      debugPrint('Background sync teardown failed: ${error.runtimeType}');
    } finally {
      if (IsolateNameServer.lookupPortByName(taskPortName) == _port?.sendPort) {
        IsolateNameServer.removePortNameMapping(taskPortName);
      }
      _hasEnded = true;
      for (final reply in _stopReplies) {
        reply.send(_stopped);
      }
      // The port stays open: a stop already on its way is answered too.
      _replies.close();
    }
  }

  /// Disposes SyncService first, which drops what the server answers from then
  /// on and waits for the run; then closes the database.
  Future<void> _resetContainer() async {
    if (_hasContainer) await Dependencies.instance.reset;
  }
}
