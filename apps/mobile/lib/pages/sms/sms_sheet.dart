import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rewizyta/common/launch_external.dart';
import 'package:rewizyta_localization/rewizyta_localization.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_widgets/rewizyta_widgets.dart';

/// The link that hands [phone] and [body] to the messaging app. The body is
/// percent-encoded: `queryParameters` would turn spaces into `+`, which some
/// messaging apps show as they are. iOS reads the body after `&`, Android
/// after `?`. A blank body opens the bare thread.
Uri smsUri(String phone, String body, TargetPlatform platform) {
  if (body.trim().isEmpty) return Uri.parse('sms:$phone');
  final separator = platform == TargetPlatform.iOS ? '&' : '?';
  return Uri.parse('sms:$phone${separator}body=${Uri.encodeComponent(body)}');
}

/// "SMS": a bottom sheet over the client card with [text], the Ustawienia
/// template filled for the client, to edit before it goes. The app never
/// sends it: "Otwórz w Wiadomościach" hands it to the phone's messaging app
/// (hard rule 6 keeps sending on the server). No cubit: the text is the
/// sheet's own.
class const SmsSheet({super.key, required final String phone, required final String text})
    extends StatefulWidget {
  static Future<void> show(BuildContext context, {required String phone, required String text}) {
    return showAppSheet<void>(
      context,
      builder: (context) => KeyboardInset(
        child: SmsSheet(phone: phone, text: text),
      ),
    );
  }

  @override
  State<SmsSheet> createState() => _SmsSheetState();
}

class _SmsSheetState() extends State<SmsSheet> {
  late final _controller = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Closes the sheet, so a snackbar shows on the card below.
    void open() {
      launchExternal(context, smsUri(widget.phone, _controller.text, defaultTargetPlatform));
      Navigator.of(context).pop();
    }

    return AppSheetBody(
      children: [
        Text(l10n.clientSms, style: context.textTheme.headlineSmall),
        const SizedBox(height: AppSpacing.md),
        LimitedField(
          label: l10n.smsText,
          limit: TextLimits.smsText,
          controller: _controller,
          builder: (controller, formatters) => TextField(
            controller: controller,
            inputFormatters: formatters,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            minLines: 3,
            maxLines: 8,
          ),
        ),
        ListenableBuilder(
          listenable: _controller,
          builder: (context, _) => _Footer(text: _controller.text, onOpen: open),
        ),
      ],
    );
  }
}

/// The length the text costs, the note on who sends it and the hand-off,
/// rebuilt per keystroke on their own.
class const _Footer({required final String text, required final VoidCallback onOpen})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final length = SmsLength.of(text);
    final secondary = context.textTheme.bodySmall?.copyWith(color: context.appColors.text2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.settingsSmsCount(length.characters, length.segments), style: secondary),
        const SizedBox(height: AppSpacing.xs),
        Text(l10n.smsSentFromPhone, style: secondary),
        const SizedBox(height: AppSpacing.md),
        // Enabled when blank too: without a template (no profile yet) it still
        // opens the thread with the client.
        FilledButton(onPressed: onOpen, child: Text(l10n.smsOpenMessages)),
      ],
    );
  }
}
