import 'package:equatable/equatable.dart';

/// What the router's gate reads.
final class const SessionState({required final bool isSignedIn}) with Equatable {
  @override
  List<Object?> get props => [isSignedIn];
}
