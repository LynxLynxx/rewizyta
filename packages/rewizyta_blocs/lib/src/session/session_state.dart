import 'package:equatable/equatable.dart';

/// Where the router's gate sends the user.
enum SessionGate() {
  /// No session: Logowanie.
  signedOut,

  /// A session whose account's data the phone does not hold yet: the
  /// restore screen, until the first pull commits.
  restoring,

  /// A restored account that never had a catalogue: the first-run screen,
  /// until its trades are saved or skipped.
  onboarding,

  /// The app.
  ready,
}

/// What the router's gate reads.
final class const SessionState({required final SessionGate gate}) with Equatable {
  @override
  List<Object?> get props => [gate];
}
