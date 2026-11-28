// Fatture elettroniche e notifiche SdI: esempi ufficiali fatturapa.gov.it,
// fatture realistiche validate con lo schema 1.2.4 / semplificata 1.0.3,
// firmate con openssl in P7M (DER e Base64).
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:p7m_gratis/core/fatturapa.dart';
import 'package:p7m_gratis/core/p7m.dart';

Uint8List fx(String name) =>
    File('test/fixtures/fatturapa/$name').readAsBytesSync();

FatturaElettronica fattura(String name) {
  final content = parseXmlContent(fx(name));
  expect(content.error, isNull, reason: name);
  expect(content.fattura, isNotNull, reason: name);
  return content.fattura!;
}

NotificaSdi notifica(String name) {
  final content = parseXmlContent(fx(name));
  expect(content.notifica, isNotNull, reason: name);
  return content.notifica!;
}

void main() {
  group('Esempi ufficiali FatturaPA 1.2', () {
    test('FPA01: fattura verso PA, una riga', () {
      final f = fattura('IT01234567890_FPA01.xml');
      expect(f.versione, 'FPA12');
      expect(f.versoPa, isTrue);
      expect(f.cedente.denominazione, 'ALPHA SRL');
      expect(f.cessionario.denominazione, 'AMMINISTRAZIONE BETA');
      final c = f.corpi.single;
      expect(c.tipoDocumento, 'TD01');
      expect(c.tipoDescrizione, 'Fattura');
      expect(c.numero, '123');
      expect(c.righe, hasLength(1));
      expect(c.totaleImponibile.format(), '5,00');
      expect(c.totaleImposta.format(), '1,10');
      // Nessun ImportoTotaleDocumento: totale calcolato imponibile + IVA.
      expect(c.totaleCalcolato, isTrue);
      expect(c.totale!.format(), '6,10');
    });
    test('FPR02: più righe, causale lunga su due elementi, pagamento', () {
      final f = fattura('IT01234567890_FPR02.xml');
      expect(f.versoPa, isFalse);
      expect(f.pecDestinatario, 'betagamma@pec.it');
      expect(f.cessionario.codiceFiscale, '09876543210');
      final c = f.corpi.single;
      expect(c.righe, hasLength(2));
      expect(c.causali, hasLength(2));
      expect(c.riepilogo.single.esigibilita, 'D');
      expect(c.totale!.format(), '32,95');
      expect(c.pagamenti.single.dettagli.single.modalita, 'MP01');
      expect(c.daPagare!.format(), '32,95');
      expect(c.riferimenti.single.tipo, 'Ordine d’acquisto');
      expect(c.trasporto.join(), contains('Trasporto spa'));
    });
    for (final name in ['IT01234567890_FPA03.xml', 'IT01234567890_FPR03.xml']) {
      test('$name: lotto di 2 fatture', () {
        final f = fattura(name);
        expect(f.lotto, isTrue);
        expect(f.corpi.map((c) => c.numero), [name.contains('FPA') ? '12' : '123', '456']);
        expect(f.corpi.last.totale!.format(), '2.440,00');
      });
    }
    for (final name in [
      'IT01234567890_FPA01.xml',
      'IT01234567890_FPA02.xml',
      'IT01234567890_FPR01.xml',
    ]) {
      test('$name si apre come XML in chiaro senza scheda firme', () {
        final doc = decodeDocument((fx(name), name));
        expect(doc.isPlainFile, isTrue);
        expect(doc.isPlainPdf, isFalse);
        expect(doc.signers, isEmpty);
        expect(doc.name, name);
      });
    }
  });

  group('Fatture realistiche (schema 1.2.4 dal 2027)', () {
    test('Arredi: 5 righe, 2 rate, IBAN, 2 allegati (PDF e immagine senza estensione)', () {
      final f = fattura('IT01234567890_A1B2C.xml');
      expect(f.cedente.denominazione, 'Officine Lombarde Arredi S.r.l.');
      expect(f.cedente.partitaIva, 'IT01234567890');
      expect(f.cedente.rea, 'MI 1234567');
      expect(f.cedente.indirizzo, 'Via dei Mestieri 18 – 20121 Milano (MI)');
      expect(f.cessionario.denominazione, 'Studio Tecnico Valtorta & Associati');
      final c = f.corpi.single;
      expect(c.numero, '2026/0147');
      expect(c.righe, hasLength(5));
      expect(c.righe.first.codiciArticolo.single, 'INTERNO SCR-160');
      expect(formatQuantita(c.righe.first.quantita), '4');
      expect(formatMoney(c.righe.first.prezzoUnitario), '320,00 €');
      expect(c.righe.first.iva, '22%');
      expect(c.totale!.format(), '3.782,00');
      expect(c.totaleCalcolato, isFalse);
      expect(c.pagamenti.single.dettagli, hasLength(2));
      expect(formatIban(c.pagamenti.single.dettagli.first.iban!),
          'IT60 X054 2811 1010 0000 0123 456');
      expect(c.ddt.single, 'DDT n. 412 del 10/10/2026');
      expect(c.allegati, hasLength(2));
      final pdf = c.allegati.first;
      expect(pdf.isPdf, isTrue);
      expect(pdf.nomeFile, 'Fattura_2026-0147.pdf');
      expect(String.fromCharCodes(pdf.bytes.take(5)), '%PDF-');
      final foto = c.allegati.last;
      expect(foto.isImage, isTrue);
      expect(foto.nomeFile, 'Foto_montaggio.png');
    });
    test('Parcella TD06 con cassa, ritenuta, CIG/CUP e periodo', () {
      final f = fattura('IT01234567890_PRC58.xml');
      expect(f.cedente.denominazione, 'Ing. Laura Ferretti');
      expect(f.cedente.codiceFiscale, 'FRRLRA80A41F205X');
      final c = f.corpi.single;
      expect(c.tipoDescrizione, 'Parcella');
      expect(c.ritenute.single, contains('Ritenuta d’acconto persone fisiche'));
      expect(c.ritenute.single, contains('400,00 €'));
      expect(c.casse.single, contains('Inarcassa'));
      expect(c.riferimenti.single.testo, contains('CUP J41B26000010001'));
      expect(c.righe.last.periodo, 'dal 01/09/2026 al 31/10/2026');
      expect(c.totale!.format(), '2.537,60');
      expect(c.daPagare!.format(), '2.137,60');
    });
    test('Nota di credito verso PA con split payment e fattura collegata', () {
      final f = fattura('IT01234567890_NC012.xml');
      expect(f.versoPa, isTrue);
      expect(f.codiceDestinatario, 'UF1234');
      final c = f.corpi.single;
      expect(c.notaCredito, isTrue);
      expect(c.tipoDescrizione, 'Nota di credito');
      expect(c.riepilogo.single.esigibilita, 'S');
      expect(esigibilitaIva['S'], contains('split payment'));
      expect(c.riferimenti.single.tipo, 'Fattura collegata');
    });
    test('RF21 (nuovo 1.2.4), natura N2.2, file ISO-8859-1 con accenti', () {
      final f = fattura('IT01234567890_RF21A.xml');
      expect(f.cedente.denominazione, 'Associazione Città Aperta APS');
      expect(regimiFiscali[f.cedente.regimeFiscale], contains('Terzo settore'));
      final c = f.corpi.single;
      expect(c.righe.first.iva, 'N2.2');
      expect(formatMoney(c.righe.first.prezzoUnitario), '80,00 €');
      expect(c.righe.last.quantita, isNull);
      expect(c.bollo.single, 'Bollo virtuale: 2,00 €');
      expect(c.totale!.format(), '437,50');
      expect(c.causali.single, contains('più servizi'));
    });
    test('UTF-8 con BOM', () {
      final f = fattura('IT01234567890_BOM01.xml');
      expect(f.cedente.denominazione, 'Associazione Città Aperta APS');
    });
    test('Semplificata TD07: importi IVA inclusa e riepilogo ricavato', () {
      final f = fattura('IT01234567890_S0001.xml');
      expect(f.semplificata, isTrue);
      expect(f.cedente.denominazione, 'Bar Centrale di Rossi Paolo');
      expect(f.cessionario.partitaIva, 'IT09876543210');
      final c = f.corpi.single;
      expect(c.tipoDescrizione, 'Fattura semplificata');
      expect(c.righe, hasLength(2));
      expect(c.totale!.format(), '78,20');
      expect(c.totaleImposta.format(), '8,20');
      expect(c.totaleImponibile.format(), '70,00');
    });
    test('Codici futuri sconosciuti restano leggibili', () {
      expect(describe(tipiDocumento, 'TD99'), 'TD99');
      expect(describe(nature, 'N3.5'), contains('dichiarazione d’intento'));
      expect(const CorpoFattura(tipoDocumento: 'TD99').tipoDescrizione,
          'TD99 (tipo non noto)');
    });
  });

  group('P7M di fatture', () {
    test('XML firmato DER: firma integra, fattura riconosciuta', () {
      final doc = decodeDocument((
        fx('IT01234567890_A1B2C.xml.p7m'),
        'IT01234567890_A1B2C.xml.p7m',
      ));
      expect(doc.name, 'IT01234567890_A1B2C.xml');
      expect(doc.isPlainFile, isFalse);
      expect(doc.signers.single.integrity, isTrue);
      expect(doc.signers.single.name, contains('LAURA FERRETTI'));
      expect(detectXmlKind(doc.bytes), XmlKind.fattura);
      expect(parseXmlContent(doc.bytes).fattura!.corpi.single.allegati, hasLength(2));
    });
    test('P7M in Base64 (come da PEC)', () {
      final doc = decodeDocument((
        fx('IT01234567890_PRC58.xml.p7m'),
        'IT01234567890_PRC58.xml.p7m',
      ));
      expect(doc.signers.single.integrity, isTrue);
      expect(parseXmlContent(doc.bytes).fattura!.corpi.single.numero, '58');
    });
    test('Lotto firmato', () {
      final doc = decodeDocument((
        fx('IT01234567890_FPA03.xml.p7m'),
        'IT01234567890_FPA03.xml.p7m',
      ));
      expect(parseXmlContent(doc.bytes).fattura!.corpi, hasLength(2));
    });
    test('Ricevuta SdI firmata in P7M', () {
      final doc = decodeDocument((
        fx('IT01234567890_11111_RC_001.xml.p7m'),
        'IT01234567890_11111_RC_001.xml.p7m',
      ));
      expect(parseXmlContent(doc.bytes).notifica!.tipo.sigla, 'RC');
    });
  });

  group('Notifiche SdI', () {
    const attese = {
      'RC': ('RicevutaConsegna', true),
      'NS': ('NotificaScarto', false),
      'MC': ('NotificaMancataConsegna', null),
      'NE': ('NotificaEsito', true), // EC01 accettazione
      'DT': ('NotificaDecorrenzaTermini', null),
      'AT': ('AttestazioneTrasmissioneFattura', null),
      'EC': ('NotificaEsitoCommittente', true),
      'SE': ('ScartoEsitoCommittente', false),
      'MT': ('MetadatiInvioFile', null),
    };
    for (final entry in attese.entries) {
      test('${entry.key}: esempio ufficiale spiegato', () {
        final name = 'IT01234567890_11111_${entry.key}_001.xml';
        expect(sdiFileName.hasMatch(name), isTrue);
        final n = notifica(name);
        expect(n.radice, entry.value.$1);
        expect(n.tipo.sigla, entry.key);
        expect(n.tipo.spiegazione, isNotEmpty);
        expect(n.buonEsito, entry.value.$2);
        expect(n.identificativoSdi, '111');
        final doc = decodeDocument((fx(name), name));
        expect(doc.isPlainFile, isTrue);
      });
    }
    test('RC: destinatario e date leggibili', () {
      final n = notifica('IT01234567890_11111_RC_001.xml');
      expect(n.destinatario, 'Amministrazione di prova (codice AAA111)');
      expect(formatData(n.consegna), '06/06/2013 12:01');
      expect(n.firmata, isTrue);
    });
    test('NS reale con più errori: spiegazioni semplici e codice sconosciuto', () {
      final n = notifica('IT01234567890_A1B2C_NS_001.xml');
      expect(n.errori, hasLength(3));
      expect(n.errori.first.spiegazione, contains('partita IVA del cliente'));
      expect(n.errori.first.suggerimento, contains('Verificare'));
      expect(n.errori[1].spiegazione, contains('quantità × prezzo'));
      expect(n.errori.last.spiegazione, isNull);
      expect(n.tipo.spiegazione, contains('5 giorni'));
    });
    test('NE con rifiuto della PA', () {
      final n = notifica('IT01234567890_NC012_NE_001.xml');
      expect(n.esito, 'EC02');
      expect(n.buonEsito, isFalse);
      expect(n.descrizione, 'Manca il codice CIG');
      expect(n.riferimentoFattura, 'n. NC-12 anno 2026');
    });
  });

  group('File non validi', () {
    test('XML troncato: errore chiaro, nessun crash', () {
      final content = parseXmlContent(fx('IT01234567890_ROTTA.xml'));
      expect(content.recognised, isFalse);
      expect(content.error, contains('fattura elettronica'));
    });
    test('XML generico: aperto come testo', () {
      final bytes = fx('ordine_generico.xml');
      expect(detectXmlKind(bytes), XmlKind.altro);
      expect(parseXmlContent(bytes).recognised, isFalse);
      final doc = decodeDocument((bytes, 'ordine_generico.xml'));
      expect(doc.isPlainFile, isTrue);
    });
    test('Entità esterne non risolte (XXE)', () {
      final bytes = Uint8List.fromList(
        '<?xml version="1.0"?><!DOCTYPE x [<!ENTITY e SYSTEM "file:///etc/passwd">]>'
                '<p:FatturaElettronica xmlns:p="x" versione="FPR12"><FatturaElettronicaHeader/>'
                '<FatturaElettronicaBody><DatiGenerali><DatiGeneraliDocumento><Numero>&e;</Numero>'
                '</DatiGeneraliDocumento></DatiGenerali></FatturaElettronicaBody></p:FatturaElettronica>'
            .codeUnits,
      );
      final content = parseXmlContent(bytes);
      final numero = content.fattura?.corpi.single.numero ?? '';
      expect(numero, isNot(contains('root:')));
    });
    test('Importi esatti senza errori di arrotondamento', () {
      final a = Importo.tryParse('0.10')! + Importo.tryParse('0.20')!;
      expect(a.format(), '0,30');
      expect(Importo.tryParse('-1234567.5')!.format(), '-1.234.567,50');
      expect(formatAliquota('22.00'), '22%');
      expect(formatAliquota('4.50'), '4,5%');
      expect(formatMoney('10.00', 'USD'), '10,00 USD');
    });
  });
}
