import 'package:equatable/equatable.dart';

/// Compile-time configuration. Values come from
/// `--dart-define-from-file=.env` (see .env.example); an empty value disables
/// the integration, so a self-hoster without PostHog builds the same
/// code with the no-op adapters.
final class const AppConfig({
  required final String supabaseUrl,

  /// Publishable key (`sb_publishable_…`) or the legacy anon JWT; both are
  /// safe to ship in the binary because RLS does the authorisation.
  required final String supabaseKey,
  required final String posthogApiKey,
  required final String posthogHost,
}) with Equatable {
  factory fromEnvironment() => const AppConfig(
    supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
    supabaseKey: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
    posthogApiKey: String.fromEnvironment('POSTHOG_API_KEY'),
    posthogHost: String.fromEnvironment('POSTHOG_HOST', defaultValue: 'https://eu.i.posthog.com'),
  );

  bool get hasSupabase => supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;

  /// An empty host would make the SDK fall back to its US one.
  bool get hasPosthog => posthogApiKey.isNotEmpty && posthogHost.trim().isNotEmpty;

  @override
  List<Object?> get props => [supabaseUrl, supabaseKey, posthogApiKey, posthogHost];
}
