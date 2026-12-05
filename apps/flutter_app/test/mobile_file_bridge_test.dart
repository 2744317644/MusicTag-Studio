import 'package:flutter_test/flutter_test.dart';
import 'package:music_tag_studio/core/platform/mobile_file_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const bridge = MethodChannelMobileFileBridge(isSupportedOverride: true);

  tearDown(() async {
    messenger.setMockMethodCallHandler(
      MethodChannelMobileFileBridge.channel,
      null,
    );
  });

  test('copyFiles passes document URIs and returns managed paths', () async {
    messenger.setMockMethodCallHandler(
      MethodChannelMobileFileBridge.channel,
      (call) async {
        expect(call.method, 'copyToManagedStorage');
        expect(call.arguments, {
          'uris': ['content://tree/1', 'content://tree/2'],
          'targetDir': '/data/app/imports',
        });
        return ['/data/app/imports/a.mp3', '/data/app/imports/b.flac'];
      },
    );

    final paths = await bridge.copyFiles(
      uris: [Uri.parse('content://tree/1'), Uri.parse('content://tree/2')],
      targetDir: '/data/app/imports',
    );

    expect(paths, ['/data/app/imports/a.mp3', '/data/app/imports/b.flac']);
  });

  test('copyDirectory passes the tree URI and returns copied files', () async {
    messenger.setMockMethodCallHandler(
      MethodChannelMobileFileBridge.channel,
      (call) async {
        expect(call.method, 'copyDirectoryToManagedStorage');
        expect(call.arguments, {
          'uri': 'content://tree/music',
          'targetDir': '/data/app/imports/folders/1',
        });
        return ['/data/app/imports/folders/1/Album/01.mp3'];
      },
    );

    final paths = await bridge.copyDirectory(
      uri: Uri.parse('content://tree/music'),
      targetDir: '/data/app/imports/folders/1',
    );

    expect(paths, ['/data/app/imports/folders/1/Album/01.mp3']);
  });

  test('unsupported platforms never call the native channel', () async {
    const desktop = MethodChannelMobileFileBridge(isSupportedOverride: false);
    messenger.setMockMethodCallHandler(
      MethodChannelMobileFileBridge.channel,
      (call) async => fail('the channel must not be invoked on desktop'),
    );

    expect(
      await desktop.copyFiles(
        uris: [Uri.parse('file:///music/a.mp3')],
        targetDir: '/tmp',
      ),
      isEmpty,
    );
    expect(
      await desktop.copyDirectory(
        uri: Uri.parse('file:///music'),
        targetDir: '/tmp',
      ),
      isEmpty,
    );
  });
}

