import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kanzul_iman_flutter/services/offline_tafsir.dart';

void main() {
  test('Arabic Ibn Kathir reads and downloads use resource 14', () async {
    final root = await Directory.systemTemp.createTemp('arabic-tafsir-');
    addTearDown(() => root.delete(recursive: true));
    const passage = '<p lang="ar">تفسير الآية</p>';
    final paths = <String>[];
    final tafsir = OfflineTafsir(
      directory: () async => root.path,
      fetch: (url, {client}) async {
        paths.add(url.path);
        if (url.path.contains('by_ayah')) {
          return {
            'tafsir': {'text': passage},
          };
        }
        return {
          'tafsirs': [
            {'verse_key': '1:1', 'text': passage},
          ],
          'pagination': {'next_page': null},
        };
      },
    );
    addTearDown(tafsir.dispose);
    const ar = TafsirEdition.arabic;
    expect(await tafsir.read(ar, 1, 1), (text: 'تفسير الآية', offline: false));
    await tafsir.download(ar, 1, {1});
    expect(await tafsir.read(ar, 1, 1), (text: 'تفسير الآية', offline: true));
    expect(paths, [
      '/api/v4/tafsirs/14/by_ayah/1:1',
      '/api/v4/tafsirs/14/by_chapter/1',
    ]);
  });

  test(
    'saves and reopens a grouped Tafsir passage for each covered Ayah',
    () async {
      final root = await Directory.systemTemp.createTemp('surah-tafsir-');
      addTearDown(() => root.delete(recursive: true));
      final requested = <String>[];
      final tafsir = OfflineTafsir(
        directory: () async => root.path,
        fetch: (url, {client}) async {
          requested.add(url.path);
          if (url.path.endsWith('by_chapter/114')) {
            return {
              'tafsirs': [
                {'verse_key': '114:1', 'text': '<p>Shared explanation</p>'},
                {'verse_key': '114:2', 'text': ''},
              ],
              'pagination': {'next_page': null},
            };
          }
          expect(url.path, endsWith('by_ayah/114:2'));
          return {
            'tafsir': {
              'text': '<p>Shared explanation</p>',
              'verses': {'114:1': {}, '114:2': {}, '114:3': {}},
            },
          };
        },
      );
      addTearDown(tafsir.dispose);
      const edition = TafsirEdition.english;
      const ayahs = {1, 2, 3};
      await tafsir.download(edition, 114, ayahs);
      expect(requested, [
        '/api/v4/tafsirs/169/by_chapter/114',
        '/api/v4/tafsirs/169/by_ayah/114:2',
      ]);
      expect(tafsir.progress(edition, 114)?.percent, 100);

      final offline = OfflineTafsir(
        directory: () async => root.path,
        fetch: (url, {client}) async => throw const SocketException('Offline'),
      );
      addTearDown(offline.dispose);
      await offline.inspect(edition, 114, ayahs);
      expect(offline.progress(edition, 114)?.percent, 100);
      for (final ayah in ayahs) {
        expect(await offline.read(edition, 114, ayah), (
          text: 'Shared explanation',
          offline: true,
        ));
      }
      await expectLater(
        offline.read(TafsirEdition.urdu, 114, 1),
        throwsA(isA<SocketException>()),
      );
      await offline.remove(edition, 114);
      await expectLater(
        offline.read(edition, 114, 1),
        throwsA(isA<SocketException>()),
      );
    },
  );
}
