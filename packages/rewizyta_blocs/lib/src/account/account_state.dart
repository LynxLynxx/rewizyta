import 'package:equatable/equatable.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

enum AccountExportStatus() {
  idle,
  running,
}

/// Account screen: how many local changes still wait to reach the server, and the
/// account's answer about analytics, whether an export is running and the
/// account's [email], null without a session.
final class const AccountState({
  final int pendingCount = 0,
  final AnalyticsConsent consent = AnalyticsConsent.unavailable,
  final AccountExportStatus exportStatus = AccountExportStatus.idle,
  final String? email,
}) with Equatable {
  /// Signing out now would leave changes only on this phone.
  bool get hasUnsent => pendingCount > 0;

  /// The session can send usage statistics, so there is an answer to change.
  bool get canChooseAnalytics => consent != AnalyticsConsent.unavailable;

  bool get isAnalyticsGranted => consent == AnalyticsConsent.granted;

  bool get isExporting => exportStatus == AccountExportStatus.running;

  AccountState copyWith({
    int? pendingCount,
    AnalyticsConsent? consent,
    AccountExportStatus? exportStatus,
  }) => AccountState(
    pendingCount: pendingCount ?? this.pendingCount,
    consent: consent ?? this.consent,
    exportStatus: exportStatus ?? this.exportStatus,
    email: email,
  );

  @override
  List<Object?> get props => [pendingCount, consent, exportStatus, email];

  /// Without the address: AppBlocObserver logs every state.
  @override
  String toString() =>
      'AccountState(pendingCount: $pendingCount, consent: $consent, exportStatus: $exportStatus)';
}
