import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/src/auth/auth_api.dart';

/// A build without a backend: no session, ever. The router has no gate in
/// that build, so nothing calls the sign-in methods.
final class const NoopAuthApi() implements AuthApi {
  @override
  UserSession? get currentSession => null;

  @override
  String? get email => null;

  @override
  Stream<UserSession?> watchSession() => const Stream.empty();

  @override
  Future<void> signIn({required String email, required String password}) async {}

  @override
  Future<void> signUp({required String email, required String password}) async {}

  @override
  Future<void> confirmSignUp({required String email, required String code}) async {}

  @override
  Future<void> resendSignUpCode(String email) async {}

  @override
  Future<void> sendPasswordResetCode(String email) async {}

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {}

  @override
  Future<void> updatePassword(String newPassword) async {}

  @override
  Future<void> signOut() async {}
}
