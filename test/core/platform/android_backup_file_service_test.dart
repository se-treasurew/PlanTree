import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/platform/android_backup_file_service.dart';

void main() {
  final TestDefaultBinaryMessenger messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const MethodChannel channel = MethodChannel('com.plantree.app/backup');
  const AndroidBackupFileService service = AndroidBackupFileService();

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('exports JSON to the document chosen by Android', () async {
    const String uri = 'content://documents/plantree_backup.json';
    const String json = '{"title":"目标 🌱"}';
    final List<MethodCall> calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      return call.method == 'pick' ? uri : null;
    });

    final String? destination = await service.pickSaveJsonPath(
      suggestedFileName: 'plantree_backup.json',
    );
    expect(destination, uri);
    await service.writeUtf8File(destination!, json);

    expect(calls.map((MethodCall call) => call.method), <String>[
      'pick',
      'write',
    ]);
    expect(calls.first.arguments, <String, String>{
      'name': 'plantree_backup.json',
    });
    expect(calls.last.arguments, <String, String>{'uri': uri, 'content': json});
  });

  test('passes picker cancellation and write failures to the caller', () async {
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      if (call.method == 'pick') return null;
      throw PlatformException(code: 'backup_invalid_uri');
    });

    expect(
      await service.pickSaveJsonPath(suggestedFileName: 'backup.json'),
      isNull,
    );
    await expectLater(
      service.writeUtf8File('content://documents/unselected.json', '{}'),
      throwsA(
        isA<PlatformException>().having(
          (PlatformException error) => error.code,
          'code',
          'backup_invalid_uri',
        ),
      ),
    );
  });
}
