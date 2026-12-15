import 'package:equatable/equatable.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_view_models/src/catalog/service_type_view_model.dart';
import 'package:rewizyta_view_models/src/formatters/date_formatter.dart';
import 'package:rewizyta_view_models/src/formatters/phone_formatter.dart';
import 'package:rewizyta_view_models/src/settings/sms_preview.dart';

/// What the SMS sheet on the client card starts from: the Ustawienia template
/// and the values its placeholders take for this client
/// (docs/plan/2026-12-14-feat-sms-sheet-home-location-plan.md, "Placeholders
/// on the phone").
final class const ClientSmsViewModel({
  required final String template,
  required final String clientName,

  /// The service of the equipment due soonest, null without one.
  final ServiceTypeViewModel? service,

  /// That equipment's next due date, `14.10.2026`.
  final String? dueLabel,
  final String? business,
  final String? phoneLabel,
}) with Equatable {
  /// [equipment] is the client's live equipment. Without a [profile] (before
  /// the first pull) the template is empty.
  factory fromDomain(
    Profile? profile, {
    required Client client,
    List<Equipment> equipment = const [],
    List<ServiceType> serviceTypes = const [],
  }) {
    final due = [
      for (final item in equipment)
        if (item.nextDueAt != null) item,
    ]..sort((a, b) => a.nextDueAt!.compareTo(b.nextDueAt!));
    final soonest = due.firstOrNull;
    final type = soonest == null
        ? null
        : serviceTypes.where((type) => type.id == soonest.serviceTypeId).firstOrNull;
    return ClientSmsViewModel(
      template: profile?.smsTemplate ?? '',
      clientName: client.name,
      service: type == null ? null : ServiceTypeViewModel.fromDomain(type),
      dueLabel: soonest == null ? null : formatDate(soonest.nextDueAt!),
      business: profile?.businessName,
      phoneLabel: profile?.phone == null ? null : formatPhone(profile!.phone!),
    );
  }

  /// The template filled for this client. A placeholder without a value stays
  /// as `{usluga}`, so the technician sees what to fill in.
  String text(AppLocalizations l10n) => fillSmsTemplate(template, {
    'imie': clientName,
    'usluga': service?.localizedName(l10n),
    'termin': dueLabel,
    'firma': business,
    'telefon': phoneLabel,
  });

  @override
  List<Object?> get props => [template, clientName, service, dueLabel, business, phoneLabel];
}
