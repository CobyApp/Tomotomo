import 'dart:io';

import 'package:aichat/core/storage/app_image_path.dart';
import 'package:aichat/core/storage/orphan_image_pruner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const oldDocs = '/var/mobile/Containers/Data/Application/OLD-UUID/Documents';
  const newDocs = '/var/mobile/Containers/Data/Application/NEW-UUID/Documents';

  setUp(() => AppImagePath.documentsPath = newDocs);
  tearDown(() => AppImagePath.documentsPath = null);

  test('a photo saved before a reinstall opens from the new container', () {
    expect(
      AppImagePath.resolve('$oldDocs/avatars/avatar_1.jpg'),
      '$newDocs/avatars/avatar_1.jpg',
    );
    expect(
      AppImagePath.resolve('$oldDocs/chat_backgrounds/bg_1.png'),
      '$newDocs/chat_backgrounds/bg_1.png',
    );
    expect(AppImagePath.resolve('avatars/a.jpg'), '$newDocs/avatars/a.jpg');
  });

  test('web, asset and other paths are left alone', () {
    expect(
      AppImagePath.resolve('https://pbs.twimg.com/a.jpg'),
      'https://pbs.twimg.com/a.jpg',
    );
    expect(
      AppImagePath.resolve('assets/characters/yuna.png'),
      'assets/characters/yuna.png',
    );
    expect(AppImagePath.resolve('/tmp/other.jpg'), '/tmp/other.jpg');
  });

  test(
    'the startup sweep keeps photos stored under the old container',
    () async {
      final tmp = await Directory.systemTemp.createTemp('reinstall');
      addTearDown(() => tmp.delete(recursive: true));
      final avatars = await Directory('${tmp.path}/avatars').create();
      final kept = await File(
        '${avatars.path}/avatar_1.jpg',
      ).writeAsString('x');
      final orphan = await File(
        '${avatars.path}/avatar_2.jpg',
      ).writeAsString('x');

      final referenced = collectReferencedPaths(
        {'avatar_url': '$oldDocs/avatars/avatar_1.jpg'},
        ['${tmp.path}/avatars'],
      );
      final removed = await pruneOrphanImages(
        directories: [avatars],
        referenced: referenced,
      );

      expect(kept.existsSync(), isTrue, reason: 'the friend photo was deleted');
      expect(orphan.existsSync(), isFalse);
      expect(removed, 1);
    },
  );
}
