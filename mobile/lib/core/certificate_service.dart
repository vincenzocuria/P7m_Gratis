import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pkcs7/pkcs7.dart' show X509;
import 'package:pointycastle/asn1.dart';

import 'p7m.dart';
import 'revocation.dart';

class CertificateAssessment {
  final bool? trusted;
  final String detail;
  final List<Uint8List> chain;
  final RevocationStatus revocation;
  final String revocationDetail;
  const CertificateAssessment({
    this.trusted,
    this.detail = 'Certificato non verificato',
    this.chain = const [],
    this.revocation = RevocationStatus.unknown,
    this.revocationDetail = 'Revoca non controllata: usa il controllo online',
  });
  CertificateAssessment withRevocation(
    RevocationStatus status,
    String message,
  ) => CertificateAssessment(
    trusted: trusted,
    detail: detail,
    chain: chain,
    revocation: status,
    revocationDetail: message,
  );
}

class CertificateService {
  static const _channel = MethodChannel('app.vcuria.p7m/files');
  static Future<CertificateAssessment> assess(
    SignerResult signer, {
    DateTime? at,
  }) async {
    final leaf = signer.certificate;
    if (leaf == null) {
      return const CertificateAssessment(
        detail: 'Certificato del firmatario assente',
      );
    }
    try {
      final cert = X509.fromDer(leaf);
      final now = at ?? DateTime.now();
      if (cert.notBefore.isAfter(now) || cert.notAfter.isBefore(now)) {
        return const CertificateAssessment(
          trusted: false,
          detail: 'Certificato scaduto o non ancora valido alla data odierna',
        );
      }
      final usage = certificateExtensions(cert)['2.5.29.15'];
      if (usage != null &&
          ((ASN1Parser(usage).nextObject() as ASN1BitString)
                      .stringValues!
                      .first &
                  0xc0) ==
              0) {
        return const CertificateAssessment(
          trusted: false,
          detail: 'Certificato non abilitato alla firma di documenti',
        );
      }
      final answer = await _channel
          .invokeMapMethod<String, dynamic>('verifyTrust', {
            'leaf': leaf,
            'certificates': signer.certificates,
            'time': now.millisecondsSinceEpoch,
          })
          .timeout(const Duration(seconds: 15));
      return CertificateAssessment(
        trusted: answer?['trusted'] as bool?,
        detail: answer?['detail'] as String? ?? 'Validazione non completata',
        chain: (answer?['chain'] as List? ?? []).cast<Uint8List>(),
      );
    } catch (_) {
      return const CertificateAssessment(
        detail: 'Verifica della catena non disponibile',
      );
    }
  }

  /// Sostituisce il controllo di rete nei test dell'interfaccia.
  @visibleForTesting
  static Future<CertificateAssessment> Function(
    SignerResult signer,
    CertificateAssessment current,
  )? debugRevocation;

  /// Controllo di revoca usato dall'interfaccia.
  static Future<CertificateAssessment> checkRevocation(
    SignerResult signer,
    CertificateAssessment current,
  ) => (debugRevocation ?? revocation)(signer, current);

  /// Esito leggibile del controllo di revoca, con il motivo quando non è accertato.
  static Future<CertificateAssessment> revocation(
    SignerResult signer,
    CertificateAssessment current,
  ) async {
    try {
      if (signer.certificate == null) {
        return current.withRevocation(
          RevocationStatus.unknown,
          'Revoca non accertata: il certificato del firmatario non è nella firma',
        );
      }
      var chain = current.chain.map(X509.fromDer).toList();
      final deadline = DateTime.now().add(const Duration(seconds: 35));
      final reasons = <String>{};
      if (chain.length < 2) {
        final leaf = X509.fromDer(signer.certificate!);
        var issuers = signer.certificates
            .map(X509.fromDer)
            .where((c) => !same(c.der, leaf.der) && directlyIssued(leaf, c))
            .toList();
        if (issuers.isEmpty) {
          // Molte firme PAdES contengono solo il certificato del firmatario:
          // l'emittente si scarica dall'indirizzo caIssuers e si verifica
          // crittograficamente prima di usarlo.
          issuers = await _downloadIssuer(leaf, deadline, reasons);
        }
        if (issuers.length != 1) {
          return current.withRevocation(
            RevocationStatus.unknown,
            'Revoca non accertata: ${reasons.isEmpty ? 'certificato dell’emittente non disponibile' : reasons.first}',
          );
        }
        chain = [leaf, issuers.single];
      }
      final statuses = <RevocationStatus>[];
      for (var i = 0; i < chain.length - 1; i++) {
        statuses.add(await _check(chain[i], chain[i + 1], deadline, reasons));
        if (statuses.last == RevocationStatus.revoked) {
          return current.withRevocation(
            RevocationStatus.revoked,
            'REVOCATO: il certificato del firmatario o della catena risulta revocato (risposta firmata verificata)',
          );
        }
      }
      final allGood =
          statuses.isNotEmpty && statuses.every((s) => s == RevocationStatus.good);
      if (allGood && current.trusted == true) {
        return current.withRevocation(
          RevocationStatus.good,
          'Non revocato: risposte firmate e aggiornate per tutta la catena',
        );
      }
      if (allGood) {
        return current.withRevocation(
          RevocationStatus.unknown,
          'Non revocato secondo l’emittente (risposta firmata valida). La catena non è riconosciuta dalle radici del dispositivo: esito complessivo non accertato',
        );
      }
      if (statuses.isNotEmpty && statuses.first == RevocationStatus.good) {
        return current.withRevocation(
          RevocationStatus.unknown,
          'Firmatario non revocato; revoca della catena superiore non accertata${reasons.isEmpty ? '' : ': ${reasons.first}'}',
        );
      }
      return current.withRevocation(
        RevocationStatus.unknown,
        'Revoca non accertata: ${reasons.isEmpty ? 'nessuna risposta verificabile' : reasons.first}',
      );
    } catch (_) {
      return current.withRevocation(
        RevocationStatus.unknown,
        'Revoca non accertata: errore durante il controllo',
      );
    }
  }

  static Future<List<X509>> _downloadIssuer(
    X509 leaf,
    DateTime deadline,
    Set<String> reasons,
  ) async {
    final urls = issuerUrls(leaf);
    if (urls.isEmpty) {
      reasons.add('il certificato non indica dove scaricare l’emittente');
      return const [];
    }
    for (final url in urls) {
      try {
        final bytes = await fetchRevocation(url, null, deadline);
        final found = parseCertificates(bytes)
            .where((c) => !same(c.der, leaf.der) && directlyIssued(leaf, c))
            .toList();
        if (found.isNotEmpty) return [found.first];
        reasons.add('certificato dell’emittente scaricato ma non corrispondente');
      } catch (e) {
        reasons.add(_reason(e));
      }
    }
    return const [];
  }

  static String _reason(Object e) {
    if (e is SocketException) return 'rete non disponibile o emittente non raggiungibile';
    if (e is TimeoutException) return 'l’emittente non ha risposto in tempo';
    if (e is HttpException) return 'servizio dell’emittente non disponibile';
    if (e is FormatException) return e.message;
    return 'risposta dell’emittente non utilizzabile';
  }

  static Future<RevocationStatus> _check(
    X509 leaf,
    X509 issuer,
    DateTime deadline,
    Set<String> reasons,
  ) async {
    var any = false;
    for (final ocsp in [true, false]) {
      for (final url in endpoints(leaf, ocsp)) {
        any = true;
        if (DateTime.now().isAfter(deadline)) {
          reasons.add('tempo massimo del controllo superato');
          return RevocationStatus.unknown;
        }
        try {
          final response = await fetchRevocation(
            url,
            ocsp ? ocspRequest(leaf, issuer) : null,
            deadline,
          );
          final status = await compute(validateRevocationResponse, (
            response,
            leaf.der,
            issuer.der,
            ocsp,
          ));
          if (status != RevocationStatus.unknown) return status;
          reasons.add('risposta dell’emittente non verificabile');
        } catch (e) {
          reasons.add(_reason(e));
        }
      }
    }
    if (!any) reasons.add('il certificato non indica servizi OCSP o CRL');
    return RevocationStatus.unknown;
  }
}