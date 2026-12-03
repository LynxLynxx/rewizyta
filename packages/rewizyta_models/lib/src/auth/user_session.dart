import 'package:equatable/equatable.dart';

/// A signed-in account on this phone. Only a real auth user: a build without
/// a backend has no session at all, so [userId] is always the `auth.uid()`
/// that keys the user's rows on the server.
final class const UserSession({required final String userId}) with Equatable {
  @override
  List<Object?> get props => [userId];
}
