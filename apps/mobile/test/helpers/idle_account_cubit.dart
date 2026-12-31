import 'package:bloc_test/bloc_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';

class _MockAccountCubit() extends MockCubit<AccountState> implements AccountCubit;

/// The export cubit of the client card, for tests that do not export.
AccountCubit idleAccountCubit() {
  final cubit = _MockAccountCubit();
  when(() => cubit.state).thenReturn(const AccountState());
  when(() => cubit.errorStream).thenAnswer((_) => const Stream.empty());
  when(() => cubit.signalStream).thenAnswer((_) => const Stream.empty());
  return cubit;
}
