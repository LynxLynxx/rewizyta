import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:url_launcher/url_launcher.dart';

/// Hands [uri] (`tel:`, `sms:`, a maps address) to another app on the phone,
/// with a snackbar ([failedMessage], else about the phone app) when nothing
/// takes it. Android throws when no app takes the
/// intent (a tablet without telephony), iOS returns false. Always an external
/// app: by default iOS would open an `https` maps link in an in-app browser.
Future<void> launchExternal(BuildContext context, Uri uri, {String? failedMessage}) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = failedMessage ?? context.l10n.clientLaunchFailed;
  final launched = await launchUrl(
    uri,
    mode: LaunchMode.externalApplication,
  ).onError<PlatformException>((_, _) => false);
  if (!launched) messenger.showSnackBar(SnackBar(content: Text(failed)));
}
