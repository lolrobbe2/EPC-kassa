class PriceCard {
  const PriceCard({
    required this.id,
    required this.eventId,
    required this.naam,
    required this.unitPriceCents,
    this.description = '',
  });

  final String id;
  final String eventId;
  final String naam;
  final int unitPriceCents;
  final String description;

  factory PriceCard.fromJson(Map<String, dynamic> json) {
    return PriceCard(
      id: json['id'] as String,
      eventId: json['eventId'] as String,
      naam: json['naam'] as String,
      unitPriceCents: json['unitPriceCents'] as int,
      description: (json['description'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'eventId': eventId,
      'naam': naam,
      'unitPriceCents': unitPriceCents,
      'description': description,
    };
  }
}
