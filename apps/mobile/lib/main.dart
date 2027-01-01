import 'package:rewizyta/app/bootstrap.dart';
import 'package:rewizyta/app/caller_card.dart';
import 'package:rewizyta/app/config/app_config.dart';
import 'package:rewizyta/app/integrations/type_only_errors.dart';

/// Nothing but the config literal; the start-up sequence is in bootstrap().
Future<void> main() => bootstrap(AppConfig.fromEnvironment());

/// The headless engine `CallerLookup.kt` starts for a call, with the number as
/// its only argument.
@pragma('vm:entry-point')
Future<void> callerCard(List<String> args) {
  printErrorTypesOnly('Caller card failed');
  return answerCallerCard(AppConfig.fromEnvironment(), args.firstOrNull ?? '');
}
