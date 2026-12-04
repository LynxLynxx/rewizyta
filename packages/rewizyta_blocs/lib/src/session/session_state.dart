import 'package:equatable/equatable.dart';

/// Where the router's gate sends the user. The onboarding gate (M7) adds a
/// stage between [restoring] and [ready].
enum SessionGate() {
  /// No session: Logowanie.
  signedOut,

  /// A session whose account's data the phone does not hold yet: the
  /// restore screen, until the first pull commits.
  restoring,

  /// The app.
  ready,
}

/// What the router's gate reads.
final class const SessionState({required final SessionGate gate}) with Equatable {
  @override
  List<Object?> get props => [gate];
}
