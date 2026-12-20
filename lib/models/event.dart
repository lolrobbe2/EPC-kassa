class Event {
  const Event({
    required this.id,
    required this.begunstigdeId,
    required this.naam,
    required this.mededeling,
    required this.createdAt,
  });

  final String id;
  final String begunstigdeId;
  final String naam;

  /// Belgian payment communication / betalingsreferentie.
  /// Store the exact value that should appear on the QR payment request.
  final String mededeling;

  final DateTime createdAt;

  factory Event.fromJson(Map<String, dynamic> json) {
    return Event(
      id: json['id'] as String,
      begunstigdeId: json['begunstigdeId'] as String,
      naam: json['naam'] as String,
      mededeling: json['mededeling'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'begunstigdeId': begunstigdeId,
      'naam': naam,
      'mededeling': mededeling,
      'createdAt': createdAt.toIso8601String(),
    };
  }
}
