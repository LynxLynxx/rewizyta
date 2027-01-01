import 'package:equatable/equatable.dart';

/// What the shell says above the tab.
enum ConnectionBanner() {
  none,

  /// The phone has no connection; this comes before [refused].
  offline,

  /// The server refused a change in two answers in a row.
  refused,
}

/// What the shell's banner and the confirmations read. `AppConnectionState`
/// because Flutter already has a `ConnectionState`.
final class const AppConnectionState({
  final ConnectionBanner banner = ConnectionBanner.none,

  /// Local changes that still wait to reach the server.
  final int pendingCount = 0,
}) with Equatable {
  bool get isOffline => banner == ConnectionBanner.offline;

  @override
  List<Object?> get props => [banner, pendingCount];
}
