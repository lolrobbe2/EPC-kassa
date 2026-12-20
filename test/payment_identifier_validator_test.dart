import 'package:flutter_test/flutter_test.dart';

import 'package:epc_qr_code/models/begunstigde.dart';
import 'package:epc_qr_code/models/event.dart';
import 'package:epc_qr_code/utils/payment_identifier_validator.dart';

void main() {
  group('PaymentIdentifierValidator IBAN', () {
    test('accepts a Belgian IBAN with valid IBAN and BBAN checks', () {
      expect(
        PaymentIdentifierValidator.validateIban('BE71 0961 2345 6769'),
        isNull,
      );
    });

    test('rejects an invalid MOD-97 checksum', () {
      expect(
        PaymentIdentifierValidator.validateIban('BE71 0961 2345 6760'),
        isNotNull,
      );
    });

    test('rejects an invalid Belgian BBAN check even with valid IBAN MOD-97', () {
      // This number has a valid international MOD-97 checksum, but the
      // Belgian account's local check digits should be 69, not 68.
      expect(
        PaymentIdentifierValidator.validateIban('BE98 0961 2345 6768'),
        contains('Belgische rekeningcontrole'),
      );
    });

    test('rejects an incorrect Belgian BBAN format', () {
      expect(
        PaymentIdentifierValidator.validateIban('BE710961234567A9'),
        isNotNull,
      );
    });

    test('rejects a country-specific length mismatch', () {
      expect(
        PaymentIdentifierValidator.validateIban('BE710961234567'),
        isNotNull,
      );
    });

    test('rejects an unknown country code', () {
      expect(
        PaymentIdentifierValidator.validateIban('ZZ71096123456769'),
        isNotNull,
      );
    });
  });

  group('PaymentIdentifierValidator BIC', () {
    test('accepts an 8-character BIC structure', () {
      expect(PaymentIdentifierValidator.validateBic('GEBABEBB'), isNull);
    });

    test('accepts an 11-character BIC structure', () {
      expect(PaymentIdentifierValidator.validateBic('NWBKGB2LXXX'), isNull);
    });

    test('rejects an incorrect BIC length or structure', () {
      expect(PaymentIdentifierValidator.validateBic('GEBABEB'), isNotNull);
    });

    test('rejects an unknown BIC country code', () {
      expect(PaymentIdentifierValidator.validateBic('GEBAZZBB'), isNotNull);
    });

    test('allows an omitted optional BIC', () {
      expect(PaymentIdentifierValidator.validateBic('   '), isNull);
    });
  });

  test('normalizes pasted values by removing spaces and uppercasing', () {
    expect(
      PaymentIdentifierValidator.normalize(' be71 0961 2345 6769 '),
      'BE71096123456769',
    );
  });

  test('normalizes an event beneficiary IBAN for matching', () {
    final Event event = Event.fromJson(
      <String, dynamic>{
        'id': 'event-1',
        'begunstigdeIban': ' be71 0961 2345 6769 ',
        'naam': 'Test event',
        'mededeling': '+++123/4567/89012+++',
        'createdAt': '2026-01-01T10:00:00.000',
      },
    );

    expect(event.begunstigdeIban, 'BE71096123456769');
  });

  test('reads earlier BIC-only beneficiary records without treating BIC as IBAN', () {
    final Begunstigde beneficiary = Begunstigde.fromJson(
      <String, dynamic>{
        'id': 'legacy-1',
        'naam': 'Legacy beneficiary',
        'rootIdentifier': 'GEBABEBB',
        'identifierType': 'bic',
      },
    );

    expect(beneficiary.iban, isNull);
    expect(beneficiary.bic, 'GEBABEBB');
  });
}
