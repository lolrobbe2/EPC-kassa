import 'package:shared_preferences/shared_preferences.dart';

import '../models/price_card.dart';
import '../models/transaction_entry.dart';
import 'local_list_repository.dart';

class PriceCardTransactionSummary {
  const PriceCardTransactionSummary({
    required this.priceCard,
    required this.quantity,
    required this.subtotalCents,
  });

  final PriceCard priceCard;
  final int quantity;
  final int subtotalCents;
}

class EventTransactionOverview {
  const EventTransactionOverview({
    required this.transactionLineCount,
    required this.totalQuantity,
    required this.totalPriceCents,
    required this.byPriceCard,
  });

  /// Number of saved transaction records (not the sum of their quantities).
  final int transactionLineCount;
  final int totalQuantity;
  final int totalPriceCents;
  final List<PriceCardTransactionSummary> byPriceCard;
}

class TransactionRepository extends LocalListRepository<TransactionEntry> {
  TransactionRepository({SharedPreferencesAsync? storage})
      : super(
          storageKey: 'epc_qr.transactions.v1',
          fromJson: TransactionEntry.fromJson,
          toJson: (TransactionEntry value) => value.toJson(),
          storage: storage,
        );

  Future<List<TransactionEntry>> getForEvent(String eventId) {
    return where((TransactionEntry value) => value.eventId == eventId);
  }

  /// Removes all transaction records for one event without touching its
  /// price cards or any other event's transactions.
  Future<int> resetForEvent(String eventId) {
    return removeWhere(
      (TransactionEntry value) => value.eventId == eventId,
    );
  }

  Future<EventTransactionOverview> overviewForEvent({
    required String eventId,
    required Iterable<PriceCard> priceCards,
  }) async {
    final List<TransactionEntry> entries = await getForEvent(eventId);
    final Map<String, int> quantities = <String, int>{};

    for (final TransactionEntry entry in entries) {
      quantities.update(
        entry.priceCardId,
        (int current) => current + entry.quantity,
        ifAbsent: () => entry.quantity,
      );
    }

    final List<PriceCardTransactionSummary> summaries = <PriceCardTransactionSummary>[];
    int totalQuantity = 0;
    int totalPriceCents = 0;

    for (final PriceCard card in priceCards) {
      if (card.eventId != eventId) {
        continue;
      }

      final int quantity = quantities[card.id] ?? 0;
      final int subtotalCents = quantity * card.unitPriceCents;
      totalQuantity += quantity;
      totalPriceCents += subtotalCents;

      summaries.add(
        PriceCardTransactionSummary(
          priceCard: card,
          quantity: quantity,
          subtotalCents: subtotalCents,
        ),
      );
    }

    return EventTransactionOverview(
      transactionLineCount: entries.length,
      totalQuantity: totalQuantity,
      totalPriceCents: totalPriceCents,
      byPriceCard: List<PriceCardTransactionSummary>.unmodifiable(summaries),
    );
  }
}
