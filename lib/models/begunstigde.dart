class Begunstigde {
  const Begunstigde({
    required this.id,
    required this.naam,
    required this.rootIdentifier,
  });

  final String id;
  final String naam;
  final String rootIdentifier;

  factory Begunstigde.fromJson(Map<String, dynamic> json) {
    return Begunstigde(
      id: json['id'] as String,
      naam: json['naam'] as String,
      rootIdentifier: json['rootIdentifier'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'naam': naam,
      'rootIdentifier': rootIdentifier,
    };
  }
}
