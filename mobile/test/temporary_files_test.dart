import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:p7m_gratis/core/temporary_files.dart';

void main() {
  test(
    'Pulizia limitata alle copie gestite: originali e recenti preservati',
    () async {
      final root = await Directory.systemTemp.createTemp('p7m-clean-test-');
      addTearDown(() => root.delete(recursive: true));
      final original = await File('${root.path}/originale.pdf')
          .writeAsString('originale');
      final exports = await Directory('${root.path}/p7m_exports').create();
      final old = await File('${exports.path}/vecchio.pdf')
          .writeAsString('vecchio');
      final recent = await File('${exports.path}/recente.pdf')
          .writeAsString('recente');
      final now = DateTime.now();
      await old.setLastModified(now.subtract(const Duration(hours: 25)));
      await TemporaryFiles.clean(root, now: now);
      expect(await old.exists(), false);
      expect(await recent.exists(), true);
      expect(await original.readAsString(), 'originale');
      await TemporaryFiles.clean(root, all: true);
      expect(await recent.exists(), false);
      expect(await original.exists(), true);
      expect(await root.exists(), true);
      await expectLater(
        TemporaryFiles.clean(root, all: true, folders: ['../']),
        throwsArgumentError,
      );
      expect(await original.exists(), true);
    },
  );

  group('Copie del selettore su iPhone', () {
    late Directory tmp;
    setUp(() async => tmp = await Directory.systemTemp.createTemp('p7m-tmp-'));
    tearDown(() => tmp.delete(recursive: true));

    test('La copia sparisce subito, il resto non si tocca', () async {
      final salvata = await File('${tmp.path}/copia.pdf').writeAsString('x');
      final altra = await File('${tmp.path}/altra.pdf').writeAsString('x');
      final cartella = await Directory('${tmp.path}/UUID').create();
      final scelta = await File('${cartella.path}/a.p7m').writeAsString('x');
      await TemporaryFiles.deletePickerCopy(salvata.path, tmp: tmp);
      await TemporaryFiles.deletePickerCopy(scelta.path, tmp: tmp);
      expect(await salvata.exists(), false);
      expect(await cartella.exists(), false);
      expect(await altra.exists(), true);
      expect(await tmp.exists(), true);
      // Già tolta: nessun errore.
      await TemporaryFiles.deletePickerCopy(salvata.path, tmp: tmp);
    });

    test('Un file fuori da tmp non si cancella mai', () async {
      final dentro = await Directory('${tmp.path}/tmp').create();
      final originale = await File('${tmp.path}/originale.pdf').writeAsString('x');
      await TemporaryFiles.deletePickerCopy(originale.path, tmp: dentro);
      await TemporaryFiles.deletePickerCopy(
        '${dentro.path}/../originale.pdf',
        tmp: dentro,
      );
      expect(await originale.exists(), true);
    });

    test('Avvio: via le copie di ieri, non quelle appena arrivate', () async {
      final vecchio = DateTime.now().subtract(const Duration(days: 900));
      final arrivata = await File('${tmp.path}/arrivata.pdf').writeAsString('x');
      await arrivata.setLastModified(vecchio);
      final cartella = await Directory('${tmp.path}/Inbox').create();
      await File('${cartella.path}/b.p7m').writeAsString('x');
      await TemporaryFiles.cleanPickerCopies(tmp);
      expect(await arrivata.exists(), true);
      expect(await cartella.exists(), true);
      await TemporaryFiles.cleanPickerCopies(
        tmp,
        now: DateTime.now().add(const Duration(hours: 25)),
      );
      expect(await tmp.list().isEmpty, true);
    });
  });

  test('Nomi esportati sicuri e limitati in byte mantenendo estensione', () {
    final name = '${List.filled(200, 'è').join()}.pdf';
    final safe = TemporaryFiles.exportName(name);
    expect(utf8.encode(safe).length, lessThanOrEqualTo(180));
    expect(safe.endsWith('.pdf'), true);
    expect(
      TemporaryFiles.exportName('../cartella/documento.pdf'),
      '.._cartella_documento.pdf',
    );
    expect(TemporaryFiles.exportName('..'), 'documento');
  });
}
