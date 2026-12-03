import 'package:connectivity_plus/connectivity_plus.dart';

/// connectivity_plus's changes as `SyncService` reads them: online while any
/// network is up. A network without internet still counts; the sync's own
/// call finds that out.
Stream<bool> isOnline(Stream<List<ConnectivityResult>> changes) =>
    changes.map((results) => results.any((result) => result != ConnectivityResult.none));
