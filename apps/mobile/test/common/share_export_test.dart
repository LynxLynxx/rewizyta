import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rewizyta/common/share_export.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';

import '../helpers/fake_share.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final share = FakeShare();
  late Directory temporary;

  setUpAll(() => SharePlatform.instance = share);

  setUp(() {
    share.reset();
    temporary = Directory.systemTemp.createTempSync('share_export');
    messenger.setMockMethodCallHandler(pathProvider, (_) async => temporary.path);
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(pathProvider, null);
    temporary.deleteSync(recursive: true);
  });

  File left(String path) => File('${temporary.path}/$path')..createSync(recursive: true);

  String today() => DateTime.now().toIso8601String().substring(0, 10);

  test("S97: hands over one ZIP with today's name, and keeps it", () async {
    final before = today();

    await shareExport(Uint8List.fromList([80, 75, 3, 4]));

    final file = share.shared.single.files!.single;
    final path = '${temporary.path}/export/';
    expect(file.path, anyOf('${path}rewizyta-$before.zip', '${path}rewizyta-${today()}.zip'));
    expect(file.mimeType, 'application/zip');
    expect(share.contents.single, [80, 75, 3, 4]);
    expect(File(file.path).existsSync(), isTrue);
  });

  test("S435: one client's export is named for what it holds", () async {
    final before = today();

    await shareExport(Uint8List(1), isClient: true);

    final path = '${temporary.path}/export/rewizyta-klient-';
    expect(
      share.shared.single.files!.single.path,
      anyOf('$path$before.zip', '$path${today()}.zip'),
    );
  });

  test('removes an earlier export before writing the next one', () async {
    final old = left('export/rewizyta-2020-01-01.zip');
    final copy = left('share_plus/rewizyta-2020-01-01.zip');

    await shareExport(Uint8List(1));

    expect(old.existsSync(), isFalse);
    expect(copy.existsSync(), isFalse);
    expect(Directory('${temporary.path}/export').listSync(), hasLength(1));
  });

  test('S97: clearExports removes both folders and nothing else', () async {
    left('export/a.zip');
    left('share_plus/a.zip');
    final other = left('other.txt');

    await clearExports();

    expect(Directory('${temporary.path}/export').existsSync(), isFalse);
    expect(Directory('${temporary.path}/share_plus').existsSync(), isFalse);
    expect(other.existsSync(), isTrue);
  });

  test('S97: clearExports does not throw when the folders are missing', () async {
    await expectLater(clearExports(), completes);
  });

  test('clearExports does not throw without a temporary directory', () async {
    messenger.setMockMethodCallHandler(
      pathProvider,
      (_) async => throw PlatformException(code: 'no'),
    );

    await expectLater(clearExports(), completes);
  });

  test('S474: asked to rethrow, missing folders are still not a failure', () async {
    await expectLater(clearExports(rethrowFailure: true), completes);
  });

  test('S474: asked to rethrow, it tries both folders, then throws the failure', () async {
    final copy = left('share_plus/a.zip');
    var asked = 0;
    messenger.setMockMethodCallHandler(pathProvider, (_) async {
      if (asked++ == 0) throw PlatformException(code: 'no');
      return temporary.path;
    });

    await expectLater(clearExports(rethrowFailure: true), throwsA(isA<PlatformException>()));

    expect(copy.existsSync(), isFalse);
  });

  test('writes and shares nothing when the result is already dropped', () async {
    await shareExport(Uint8List(1), isDropped: () => true);

    expect(share.shared, isEmpty);
    expect(Directory('${temporary.path}/export').existsSync(), isFalse);
  });

  test('dropped while the file is written: nothing is shared and no file stays', () async {
    var asked = 0;

    await shareExport(Uint8List(1), isDropped: () => ++asked > 1);

    expect(asked, 2);
    expect(share.shared, isEmpty);
    expect(Directory('${temporary.path}/export').existsSync(), isFalse);
  });

  test('a share sheet that cannot open throws', () async {
    share.error = PlatformException(code: 'no');

    await expectLater(shareExport(Uint8List(1)), throwsA(isA<PlatformException>()));
  });
}
