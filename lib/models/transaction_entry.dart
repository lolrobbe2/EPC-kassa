class TransactionEntry {
  const TransactionEntry({
    required this.id,
    required this.eventId,
    required this.priceCardId,
    required this.quantity,
    String? transactionId,
    this.priceCardName,
    this.unitPriceCents,
  }) : transactionId = transactionId ?? id;

  final String id;
  final String eventId;

  /// Groups the price-card lines that were sold together in one checkout.
  /// Legacy records without this value are treated as individual transactions.
  final String transactionId;
  final String priceCardId;
  final int quantity;

  /// Snapshot fields keep historical transactions accurate if a price card is
  /// renamed or its price changes later. Null means a legacy record.
  final String? priceCardName;
  final int? unitPriceCents;

  factory TransactionEntry.fromJson(Map<String, dynamic> json) {
    final String id = json['id'] as String;
    return TransactionEntry(
      id: id,
      transactionId: json['transactionId'] as String? ?? id,
      eventId: json['eventId'] as String,
      priceCardId: json['priceCardId'] as String,
      quantity: json['quantity'] as int,
      // Older saved records may contain createdAt. It is intentionally ignored.
      priceCardName: json['priceCardName'] as String?,
      unitPriceCents: json['unitPriceCents'] as int?,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'transactionId': transactionId,
      'eventId': eventId,
      'priceCardId': priceCardId,
      'quantity': quantity,
      'priceCardName': priceCardName,
      'unitPriceCents': unitPriceCents,
    };
  }
}
