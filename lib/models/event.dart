class Event {
  const Event({
    required this.id,
    required this.begunstigdeIban,
    required this.naam,
    required this.mededeling,
    required this.createdAt,
  }) : legacyBegunstigdeId = null;

  const Event._legacy({
    required this.id,
    required this.legacyBegunstigdeId,
    required this.naam,
    required this.mededeling,
    required this.createdAt,
  }) : begunstigdeIban = null;

  final String id;

  /// Normalized IBAN of the beneficiary account this event belongs to.
  /// New events always use IBAN as their relationship key, never BIC.
  final String? begunstigdeIban;

  /// Temporary compatibility field for data saved by the first starter.
  /// It is migrated to [begunstigdeIban] during repository initialization
  /// whenever that old beneficiary has an IBAN.
  final String? legacyBegunstigdeId;

  final String naam;

  /// Belgian payment communication / betalingsreferentie.
  final String mededeling;

  final DateTime createdAt;

  factory Event.fromJson(Map<String, dynamic> json) {
    final String? storedIban = json['begunstigdeIban'] as String?;
    if (storedIban != null && storedIban.isNotEmpty) {
      return Event(
        id: json['id'] as String,
        begunstigdeIban: _normalizeIban(storedIban),
        naam: json['naam'] as String,
        mededeling: json['mededeling'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
    }

    return Event._legacy(
      id: json['id'] as String,
      legacyBegunstigdeId: json['begunstigdeId'] as String,
      naam: json['naam'] as String,
      mededeling: json['mededeling'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      if (begunstigdeIban != null) 'begunstigdeIban': begunstigdeIban,
      if (legacyBegunstigdeId != null) 'begunstigdeId': legacyBegunstigdeId,
      'naam': naam,
      'mededeling': mededeling,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  static String _normalizeIban(String value) {
    return value.replaceAll(RegExp(r'\s+'), '').toUpperCase();
  }
}
