import 'dart:convert';

import '../models/begunstigde.dart';
import '../models/event.dart';
import 'payment_identifier_validator.dart';

/// Builds the EPC069-12 version 3.1 SEPA Credit Transfer QR payload.
///
/// The event communication is placed in the unstructured remittance field.
/// This is intentional: a Belgian structured communication such as
/// `+++123/4567/89012+++` is not an ISO 11649 RF creditor reference.
class EpcQrPayload {
  EpcQrPayload._();

  static const int maxPayloadBytes = 331;
  static const int maxBeneficiaryNameCharacters = 70;
  static const int maxRemittanceCharacters = 140;
  static const int maxAmountCents = 99999999999;

  static String build({
    required Begunstigde begunstigde,
    required Event event,
    required int amountCents,
  }) {
    final String name = begunstigde.naam.trim();
    final String iban = PaymentIdentifierValidator.normalize(
      begunstigde.iban ?? '',
    );
    final String bic = PaymentIdentifierValidator.normalize(
      begunstigde.bic ?? '',
    );
    final String remittance = event.mededeling.trim();

    if (name.isEmpty) {
      throw const FormatException('De naam van de begunstigde ontbreekt.');
    }
    if (RegExp(r'[\r\n\x00-\x1F\x7F]').hasMatch(name)) {
      throw const FormatException(
        'De naam van de begunstigde mag geen regeleinden of controletekens bevatten.',
      );
    }
    if (name.runes.length > maxBeneficiaryNameCharacters) {
      throw const FormatException(
        'De naam van de begunstigde mag maximaal 70 tekens bevatten voor de QR-code.',
      );
    }

    final String? ibanError = PaymentIdentifierValidator.validateIban(iban);
    if (ibanError != null) {
      throw FormatException('Het IBAN is ongeldig: $ibanError');
    }

    final String? bicError = PaymentIdentifierValidator.validateBic(bic);
    if (bicError != null) {
      throw FormatException('De BIC is ongeldig: $bicError');
    }

    if (amountCents < 1 || amountCents > maxAmountCents) {
      throw const FormatException(
        'Het totaalbedrag moet tussen €0,01 en €999.999.999,99 liggen.',
      );
    }

    if (remittance.runes.length > maxRemittanceCharacters) {
      throw const FormatException(
        'De mededeling mag maximaal 140 tekens bevatten voor de QR-code.',
      );
    }
    if (RegExp(r'[\r\n\x00-\x1F\x7F]').hasMatch(remittance)) {
      throw const FormatException(
        'De mededeling mag geen regeleinden of controletekens bevatten.',
      );
    }

    final int euros = amountCents ~/ 100;
    final int cents = amountCents % 100;
    final String amount = 'EUR$euros.${cents.toString().padLeft(2, '0')}';

    // EPC069-12 V2 data elements:
    // BCD / 002 / 1 (UTF-8) / SCT / BIC / name / IBAN / amount /
    // purpose / structured remittance / unstructured remittance / info.
    // Keep the BIC, purpose and structured-remittance positions even when
    // empty. The unstructured remittance carries the event's communication.
    final List<String> fields = <String>[
      'BCD',
      '002',
      '1',
      'SCT',
      bic,
      name,
      iban,
      amount,
      '',
      '',
      remittance,
    ];

    while (fields.isNotEmpty && fields.last.isEmpty) {
      fields.removeLast();
    }

    final String payload = fields.join('\n');
    final int payloadBytes = utf8.encode(payload).length;
    if (payloadBytes > maxPayloadBytes) {
      throw const FormatException(
        'De betaalgegevens zijn te lang voor een EPC QR-code. Verkort de naam of mededeling.',
      );
    }

    return payload;
  }
}
