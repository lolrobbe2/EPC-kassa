class Begunstigde {
  const Begunstigde({
    required this.id,
    required this.naam,
    required this.iban,
    this.bic,
  });

  final String id;
  final String naam;

  /// IBAN uniquely identifies the beneficiary's payment account.
  /// It is required for EPC SEPA QR payments and is the event lookup key.
  final String? iban;

  /// Optional bank identifier. A BIC identifies the beneficiary's PSP/bank,
  /// not the beneficiary's individual account, so it must not be used as the
  /// beneficiary or event matching key.
  final String? bic;

  factory Begunstigde.fromJson(Map<String, dynamic> json) {
    // Migrate data from the earlier starter format, where a single
    // rootIdentifier was typed as either an IBAN or a BIC.
    final String? storedIban = json['iban'] as String?;
    final String? storedBic = json['bic'] as String?;
    final String? legacyIdentifier = json['rootIdentifier'] as String?;
    final String legacyType =
        (json['identifierType'] as String? ?? 'iban').toLowerCase();

    return Begunstigde(
      id: json['id'] as String,
      naam: json['naam'] as String,
      iban: storedIban ??
          (legacyType == 'bic' ? null : legacyIdentifier),
      bic: storedBic ??
          (legacyType == 'bic' ? legacyIdentifier : null),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'naam': naam,
      'iban': iban,
      'bic': bic,
    };
  }
}
