/// Validates the syntax of an IBAN or BIC without contacting a bank directory.
///
/// IBAN validation checks the registered country length and MOD-97 checksum.
/// Belgian IBANs also receive their country-specific numeric BBAN check.
/// BIC validation checks the ISO 9362 8/11-character structure. Neither check
/// proves that an account exists or that a BIC is currently active.
class PaymentIdentifierValidator {
  PaymentIdentifierValidator._();

  /// Fixed IBAN lengths from the ISO 13616 registry.
  static const Set<String> _isoCountryCodes = <String>{
    'AD', 'AE', 'AF', 'AG', 'AI', 'AL', 'AM', 'AO', 'AQ', 'AR', 'AS', 'AT',
    'AU', 'AW', 'AX', 'AZ', 'BA', 'BB', 'BD', 'BE', 'BF', 'BG', 'BH', 'BI',
    'BJ', 'BL', 'BM', 'BN', 'BO', 'BQ', 'BR', 'BS', 'BT', 'BV', 'BW', 'BY',
    'BZ', 'CA', 'CC', 'CD', 'CF', 'CG', 'CH', 'CI', 'CK', 'CL', 'CM', 'CN',
    'CO', 'CR', 'CU', 'CV', 'CW', 'CX', 'CY', 'CZ', 'DE', 'DJ', 'DK', 'DM',
    'DO', 'DZ', 'EC', 'EE', 'EG', 'EH', 'ER', 'ES', 'ET', 'FI', 'FJ', 'FK',
    'FM', 'FO', 'FR', 'GA', 'GB', 'GD', 'GE', 'GF', 'GG', 'GH', 'GI', 'GL',
    'GM', 'GN', 'GP', 'GQ', 'GR', 'GS', 'GT', 'GU', 'GW', 'GY', 'HK', 'HM',
    'HN', 'HR', 'HT', 'HU', 'ID', 'IE', 'IL', 'IM', 'IN', 'IO', 'IQ', 'IR',
    'IS', 'IT', 'JE', 'JM', 'JO', 'JP', 'KE', 'KG', 'KH', 'KI', 'KM', 'KN',
    'KP', 'KR', 'KW', 'KY', 'KZ', 'LA', 'LB', 'LC', 'LI', 'LK', 'LR', 'LS',
    'LT', 'LU', 'LV', 'LY', 'MA', 'MC', 'MD', 'ME', 'MF', 'MG', 'MH', 'MK',
    'ML', 'MM', 'MN', 'MO', 'MP', 'MQ', 'MR', 'MS', 'MT', 'MU', 'MV', 'MW',
    'MX', 'MY', 'MZ', 'NA', 'NC', 'NE', 'NF', 'NG', 'NI', 'NL', 'NO', 'NP',
    'NR', 'NU', 'NZ', 'OM', 'PA', 'PE', 'PF', 'PG', 'PH', 'PK', 'PL', 'PM',
    'PN', 'PR', 'PS', 'PT', 'PW', 'PY', 'QA', 'RE', 'RO', 'RS', 'RU', 'RW',
    'SA', 'SB', 'SC', 'SD', 'SE', 'SG', 'SH', 'SI', 'SJ', 'SK', 'SL', 'SM',
    'SN', 'SO', 'SR', 'SS', 'ST', 'SV', 'SX', 'SY', 'SZ', 'TC', 'TD', 'TF',
    'TG', 'TH', 'TJ', 'TK', 'TL', 'TM', 'TN', 'TO', 'TR', 'TT', 'TV', 'TW',
    'TZ', 'UA', 'UG', 'UM', 'US', 'UY', 'UZ', 'VA', 'VC', 'VE', 'VG', 'VI',
    'VN', 'VU', 'WF', 'WS', 'YE', 'YT', 'ZA', 'ZM', 'ZW', 'XK',
  };

  static const Map<String, int> _ibanLengths = <String, int>{
    'AL': 28,
    'AD': 24,
    'AT': 20,
    'AZ': 28,
    'BH': 22,
    'BY': 28,
    'BE': 16,
    'BA': 20,
    'BR': 29,
    'BG': 22,
    'BI': 27,
    'CR': 22,
    'HR': 21,
    'CY': 28,
    'CZ': 24,
    'DK': 18,
    'DJ': 27,
    'DO': 28,
    'EG': 29,
    'SV': 28,
    'EE': 20,
    'FK': 18,
    'FO': 18,
    'FI': 18,
    'FR': 27,
    'GE': 22,
    'DE': 22,
    'GI': 23,
    'GR': 27,
    'GL': 18,
    'GT': 28,
    'HN': 28,
    'HU': 28,
    'IS': 26,
    'IQ': 23,
    'IE': 22,
    'IL': 23,
    'IT': 27,
    'JO': 30,
    'KZ': 20,
    'XK': 20,
    'KW': 30,
    'LV': 21,
    'LB': 28,
    'LY': 25,
    'LI': 21,
    'LT': 20,
    'LU': 20,
    'MT': 31,
    'MR': 27,
    'MU': 30,
    'MD': 24,
    'MC': 27,
    'MN': 20,
    'ME': 22,
    'NL': 18,
    'NI': 28,
    'MK': 19,
    'NO': 15,
    'PK': 24,
    'PS': 29,
    'PL': 28,
    'PT': 25,
    'QA': 29,
    'RO': 24,
    'RU': 33,
    'LC': 32,
    'SM': 27,
    'ST': 25,
    'SA': 24,
    'RS': 22,
    'SC': 31,
    'SK': 24,
    'SI': 19,
    'SO': 23,
    'ES': 24,
    'VA': 22,
    'SD': 18,
    'OM': 23,
    'SE': 24,
    'CH': 21,
    'TL': 23,
    'TN': 24,
    'TR': 26,
    'UA': 29,
    'AE': 23,
    'GB': 22,
    'VG': 24,
    'YE': 30,
  };

  static String normalize(String value) {
    return value.replaceAll(RegExp(r'\s+'), '').toUpperCase();
  }

  /// Returns null for a valid identifier, otherwise a Dutch validation error.
  static String? validateIban(String? value) {
    final String normalized = normalize(value ?? '');
    if (normalized.isEmpty) {
      return 'Vul een IBAN in.';
    }
    return _validateIban(normalized);
  }

  /// A BIC is optional in many SEPA EPC QR payment versions, but if supplied
  /// it must follow the ISO 9362 structure.
  static String? validateBic(String? value) {
    final String normalized = normalize(value ?? '');
    if (normalized.isEmpty) {
      return null;
    }
    return _validateBic(normalized);
  }

  static String? _validateIban(String iban) {
    if (!RegExp(r'^[A-Z]{2}[0-9]{2}[A-Z0-9]+$').hasMatch(iban)) {
      return 'Gebruik een IBAN met landcode, 2 controlecijfers en letters/cijfers.';
    }

    if (iban.length > 34) {
      return 'Een IBAN mag maximaal 34 tekens bevatten.';
    }

    final String countryCode = iban.substring(0, 2);
    final int? expectedLength = _ibanLengths[countryCode];

    if (expectedLength == null) {
      return 'Deze landcode staat niet in de ondersteunde IBAN-registratie.';
    }

    if (iban.length != expectedLength) {
      return 'Een IBAN uit $countryCode moet $expectedLength tekens bevatten.';
    }

    // A Belgian BBAN is exactly 12 digits after the country code and checks.
    if (countryCode == 'BE') {
      if (!RegExp(r'^BE[0-9]{14}$').hasMatch(iban)) {
        return 'Een Belgisch IBAN bestaat uit BE gevolgd door 14 cijfers.';
      }

      // Belgian BBAN format: 3 bank digits + 7 account digits + 2 local
      // check digits. The final two digits equal the first ten digits mod 97
      // (97 when the remainder is zero).
      final int accountBase = int.parse(iban.substring(4, 14));
      final int storedBelgianCheck = int.parse(iban.substring(14, 16));
      final int expectedBelgianCheck = accountBase % 97 == 0
          ? 97
          : accountBase % 97;
      if (storedBelgianCheck != expectedBelgianCheck) {
        return 'De Belgische rekeningcontrole (laatste 2 cijfers) is ongeldig.';
      }
    }

    if (_ibanMod97(iban) != 1) {
      return 'Het IBAN-controlegetal is ongeldig. Controleer het nummer.';
    }

    return null;
  }

  static String? _validateBic(String bic) {
    // ISO 9362: 4-letter business party prefix, 2-letter country code,
    // 2-character location code, and an optional 3-character branch code.
    if (!RegExp(r'^[A-Z]{4}[A-Z]{2}[A-Z0-9]{2}(?:[A-Z0-9]{3})?$')
        .hasMatch(bic)) {
      return 'Een BIC moet 8 of 11 tekens bevatten (letters/cijfers volgens het BIC-formaat).';
    }

    final String countryCode = bic.substring(4, 6);
    if (!_isoCountryCodes.contains(countryCode)) {
      return 'De landcode in deze BIC is geen herkende ISO-landcode.';
    }

    return null;
  }

  static int _ibanMod97(String iban) {
    final String rearranged = iban.substring(4) + iban.substring(0, 4);
    int remainder = 0;

    for (final int codeUnit in rearranged.codeUnits) {
      if (codeUnit >= 48 && codeUnit <= 57) {
        final int digit = codeUnit - 48;
        remainder = (remainder * 10 + digit) % 97;
      } else {
        // ISO 13616 maps A..Z to 10..35 (two decimal digits).
        final int letterValue = codeUnit - 55;
        remainder = (remainder * 100 + letterValue) % 97;
      }
    }

    return remainder;
  }
}
