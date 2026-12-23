import 'package:equatable/equatable.dart';

/// What the offline banner and the confirmations read. `AppConnectionState`
/// because Flutter already has a `ConnectionState`.
final class const AppConnectionState({
  final bool isOffline = false,

  /// Local changes that still wait to reach the server.
  final int pendingCount = 0,
}) with Equatable {
  @override
  List<Object?> get props => [isOffline, pendingCount];
}
