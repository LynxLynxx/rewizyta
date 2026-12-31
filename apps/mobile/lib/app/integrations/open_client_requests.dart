import 'dart:async';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/pages/clients/open_client_card.dart';
import 'package:rewizyta/router/routes/routing/clients_route.dart';
import 'package:rewizyta_blocs/rewizyta_blocs.dart';
import 'package:rewizyta_services/rewizyta_services.dart';
import 'package:rewizyta_view_models/rewizyta_view_models.dart';

/// Where `OpenClient.kt` asks for a client to be opened.
const _channel = MethodChannel('org.rsapps.rewizyta/open_client');

final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);

/// Opens the client another part of the phone asks for, such as the button of
/// the incoming-call card. A request only shows a screen, and only while the
/// session gate is open: otherwise it is dropped, never kept for later. The id
/// is never logged.
final class OpenClientRequests({
  required final GoRouter router,

  /// Null in a build without a backend, which has no gate.
  required final SessionCubit? session,
  required final ClientsService clients,
}) {
  /// Listens for `open` and takes the request the app was started with.
  Future<void> start() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open') _open(call.arguments);
    });
    // The start screen first, so that back from the client leads to it.
    await WidgetsBinding.instance.endOfFrame;
    try {
      _open(await _channel.invokeMethod<Object?>('take'));
    } on Exception catch (error) {
      debugPrint('Open client request failed: ${error.runtimeType}');
    }
  }

  void _open(Object? id) {
    if (id is! String || !_uuid.hasMatch(id)) return;
    if (session case final session? when session.state.gate != SessionGate.ready) return;
    final context = router.routerDelegate.navigatorKey.currentContext;
    if (context == null) return;
    if (router.state.uri.path == ClientDetailRoute(id: id).location) return;
    unawaited(openClientCard(context, id, onUndo: () => unawaited(_restore(id))));
  }

  /// The "Cofnij" after the client was deleted on the card opened here.
  Future<void> _restore(String id) async {
    try {
      await clients.restoreClient(id);
    } on Exception catch (error) {
      final context = router.routerDelegate.navigatorKey.currentContext;
      final localized = LocalizedException.create(error);
      if (context == null || !context.mounted || localized is LocalizedUnknownException) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(localized.message(context))),
      );
    }
  }
}
