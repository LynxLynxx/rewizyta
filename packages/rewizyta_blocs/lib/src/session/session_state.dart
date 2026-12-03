import 'package:equatable/equatable.dart';

/// What the router's gate reads.
final class const SessionState({final bool isSignedIn = false}) with Equatable {
  @override
  List<Object?> get props => [isSignedIn];
}
