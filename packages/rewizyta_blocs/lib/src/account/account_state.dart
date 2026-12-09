import 'package:equatable/equatable.dart';

/// Konto: how many local changes still wait to reach the server.
final class const AccountState({final int pendingCount = 0}) with Equatable {
  /// Signing out now would leave changes only on this phone.
  bool get hasUnsent => pendingCount > 0;

  @override
  List<Object?> get props => [pendingCount];
}
