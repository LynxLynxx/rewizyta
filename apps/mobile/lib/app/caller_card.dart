import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:rewizyta/app/config/app_config.dart';
import 'package:rewizyta/app/dependency/dependencies.dart';
import 'package:rewizyta/app/integrations/secure_auth_storage.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Where `CallerLookup.kt` waits for the card of one call.
const _channel = MethodChannel('org.rsapps.rewizyta/caller_card');

/// Looks [number] up in the local database and sends one `answer`: the texts of
/// the card, or null for no card. Runs in its own engine while the phone rings,
/// so there is no bootstrap: no Supabase, no sync, no reporting.
Future<void> answerCallerCard(AppConfig config, String number) async {
  WidgetsFlutterBinding.ensureInitialized();
  Map<String, String>? card;
  try {
    try {
      card = await _lookUp(config, number);
    } finally {
      // Before the answer, so the card never holds up a write of the app.
      await Dependencies.instance.reset;
    }
  } on Object catch (error) {
    card = null;
    // The type only: an error's text can quote a number, a name or a token.
    debugPrint('Caller card lookup failed: ${error.runtimeType}');
  }
  try {
    await _channel.invokeMethod<void>('answer', card);
  } on Object catch (error) {
    // No second answer; Kotlin's time limit ends the engine.
    debugPrint('Caller card answer failed: ${error.runtimeType}');
  }
}

Future<Map<String, String>?> _lookUp(AppConfig config, String number) async {
  String? userId;
  if (config.hasSupabase) {
    final session = await const SecureAuthStorage().accessToken();
    if (session == null) return null;
    userId = switch (jsonDecode(session)) {
      {'user': {'id': final String id}} => id,
      _ => null,
    };
    if (userId == null) return null;
  }

  await Dependencies.instance.init(config: config, readOnly: true);
  // After a sign-out and another sign-in the rows stay the first account's
  // until the sync wipes them.
  if (config.hasSupabase && await Dependencies.instance.get<SyncOwnerService>().read() != userId) {
    return null;
  }
  final clients = await Dependencies.instance.get<ClientsService>().findByPhone(number);
  if (clients.isEmpty) return null;
  final today = calendarDay(DateTime.now());
  final l10n = lookupAppLocalizations(const Locale('pl'));
  if (clients.length > 1) return CallerViewModel.fromDomain(clients, today: today).toCard(l10n);
  final id = clients.single.id;
  return CallerViewModel.fromDomain(
    clients,
    equipment: await Dependencies.instance.get<EquipmentService>().findByClient(id),
    serviceTypes: await Dependencies.instance.get<CatalogService>().watchServiceTypes().first,
    visits: await Dependencies.instance.get<VisitsService>().watchByClient(id).first,
    today: today,
  ).toCard(l10n);
}
