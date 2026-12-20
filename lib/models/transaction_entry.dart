class TransactionEntry {
  const TransactionEntry({
    required this.id,
    required this.eventId,
    required this.priceCardId,
    required this.quantity,
    required this.createdAt,
  });

  final String id;
  final String eventId;
  final String priceCardId;
  final int quantity;
  final DateTime createdAt;

  factory TransactionEntry.fromJson(Map<String, dynamic> json) {
    return TransactionEntry(
      id: json['id'] as String,
      eventId: json['eventId'] as String,
      priceCardId: json['priceCardId'] as String,
      quantity: json['quantity'] as int,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'eventId': eventId,
      'priceCardId': priceCardId,
      'quantity': quantity,
      'createdAt': createdAt.toIso8601String(),
    };
  }
}
