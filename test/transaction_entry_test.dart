import 'package:flutter_test/flutter_test.dart';

import 'package:epc_qr_code/models/transaction_entry.dart';

void main() {
  group('TransactionEntry', () {
    test('serializes price snapshots and transaction grouping without a timestamp', () {
      final TransactionEntry entry = TransactionEntry(
        id: 'transaction-1-card-1',
        transactionId: 'checkout-1',
        eventId: 'event-1',
        priceCardId: 'card-1',
        quantity: 2,
        priceCardName: 'Standaardticket',
        unitPriceCents: 1250,
      );

      final Map<String, dynamic> json = entry.toJson();
      final TransactionEntry restored = TransactionEntry.fromJson(json);

      expect(restored.priceCardName, 'Standaardticket');
      expect(restored.unitPriceCents, 1250);
      expect(restored.transactionId, 'checkout-1');
      expect(restored.quantity, 2);
      expect(json.containsKey('createdAt'), isFalse);
    });

    test('ignores a timestamp in legacy saved records', () {
      final TransactionEntry restored = TransactionEntry.fromJson(
        <String, dynamic>{
          'id': 'legacy-line-1',
          'eventId': 'event-1',
          'priceCardId': 'card-1',
          'quantity': 3,
          'createdAt': '2026-12-20T12:30:00.000Z',
        },
      );

      expect(restored.transactionId, 'legacy-line-1');
      expect(restored.priceCardName, isNull);
      expect(restored.unitPriceCents, isNull);
      expect(restored.toJson().containsKey('createdAt'), isFalse);
    });
  });
}
