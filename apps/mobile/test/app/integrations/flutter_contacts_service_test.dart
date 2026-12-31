import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta/app/integrations/flutter_contacts_service.dart';
import 'package:rewizyta_models/rewizyta_models.dart';
import 'package:rewizyta_services/rewizyta_services.dart';

void main() {
  group('requestPermissionAgain', () {
    const channel = MethodChannel('flutter_contacts');
    final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    for (final (before, after, expected) in [
      // The last refusal, made in a dialog.
      ('denied', 'permanentlyDenied', ContactsPermission.refused),
      // No dialog any more.
      ('notDetermined', 'permanentlyDenied', ContactsPermission.blocked),
      ('notDetermined', 'denied', ContactsPermission.refused),
      ('denied', 'granted', ContactsPermission.granted),
    ]) {
      test('S383: $before then $after is ${expected.name}', () async {
        final calls = <String>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return call.method == 'permissions.check' ? before : after;
        });

        expect(await const FlutterContactsService().requestPermissionAgain(), expected);
        // Checked after the request, a refusal in a dialog would look like none.
        expect(calls, ['permissions.check', 'permissions.request']);
      });
    }

    test('S383: openPermissionSettings asks the plugin for the app page', () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return null;
      });

      await const FlutterContactsService().openPermissionSettings();

      expect(calls, ['permissions.openSettings']);
    });
  });

  group('pickedContactFrom', () {
    test('takes the mobile number over a home number listed first', () {
      const contact = Contact(
        displayName: 'Jan Kowalski',
        phones: [
          Phone(number: '600 000 000', label: Label(PhoneLabel.home)),
          Phone(number: '+48 601 234 567', label: Label(PhoneLabel.mobile)),
        ],
        addresses: [Address(street: 'ul. Leśna 12', postalCode: '48-300', city: 'Nysa')],
      );

      expect(
        pickedContactFrom(contact),
        const PickedContact(
          name: 'Jan Kowalski',
          phone: '+48 601 234 567',
          addressLine: 'ul. Leśna 12',
          postalCode: '48-300',
          town: 'Nysa',
        ),
      );
    });

    test('takes an iPhone or a work mobile number as the mobile one', () {
      for (final label in [PhoneLabel.iPhone, PhoneLabel.workMobile]) {
        final contact = Contact(
          displayName: 'Jan',
          phones: [
            const Phone(number: '600 000 000', label: Label(PhoneLabel.home)),
            Phone(number: '+48 601 234 567', label: Label(label)),
          ],
        );

        expect(pickedContactFrom(contact).phone, '+48 601 234 567', reason: label.name);
      }
    });

    test('without a mobile number takes the first one', () {
      const contact = Contact(
        displayName: 'Jan',
        phones: [
          Phone(number: '600 000 000', label: Label(PhoneLabel.home)),
          Phone(number: '+48 601 234 567', label: Label(PhoneLabel.work)),
        ],
      );

      expect(pickedContactFrom(contact).phone, '600 000 000');
    });

    test('an address typed as one block lands on one line', () {
      const formattedOnly = Contact(
        displayName: 'Jan',
        addresses: [Address(formatted: 'ul. Leśna 12\n48-300 Nysa')],
      );
      const inStreet = Contact(
        displayName: 'Jan',
        addresses: [Address(street: 'ul. Leśna 12\r\n48-300 Nysa ')],
      );

      for (final contact in [formattedOnly, inStreet]) {
        expect(
          pickedContactFrom(contact),
          const PickedContact(name: 'Jan', addressLine: 'ul. Leśna 12, 48-300 Nysa'),
        );
      }
    });

    test('a contact with only a name maps the rest to null', () {
      expect(
        pickedContactFrom(const Contact(displayName: 'Jan')),
        const PickedContact(name: 'Jan'),
      );
      expect(pickedContactFrom(const Contact()), const PickedContact(name: ''));
    });
  });
}
