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
    required this.transactionCount,
    required this.totalQuantity,
    required this.totalPriceCents,
    required this.byPriceCard,
  });

  /// Number of saved transaction records (not the sum of their quantities).
  final int transactionLineCount;

  /// Number of individual checkouts, grouping all selected price-card lines.
  final int transactionCount;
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
    final Map<String, PriceCard> cardsById = <String, PriceCard>{
      for (final PriceCard card in priceCards)
        if (card.eventId == eventId) card.id: card,
    };

    // A standalone custom checkout is stored with a reserved priceCardId,
    // not in the permanent price-card repository. Reconstruct one summary
    // row for all such transactions. Legacy custom:<id> rows remain readable.
    for (final TransactionEntry entry in entries) {
      final bool isCurrentCustom = entry.priceCardId == '__custom__';
      final bool isLegacyCustom = entry.priceCardId.startsWith('custom:');
      if ((isCurrentCustom || isLegacyCustom) &&
          !cardsById.containsKey(entry.priceCardId) &&
          entry.unitPriceCents != null) {
        cardsById[entry.priceCardId] = PriceCard(
          id: entry.priceCardId,
          eventId: eventId,
          naam: isCurrentCustom ? 'Custom' : (entry.priceCardName ?? 'Custom'),
          unitPriceCents: entry.unitPriceCents!,
          description: 'Eenmalige custom transactie',
        );
      }
    }

    final Map<String, int> quantities = <String, int>{};
    final Map<String, int> subtotals = <String, int>{};

    for (final TransactionEntry entry in entries) {
      quantities.update(
        entry.priceCardId,
        (int current) => current + entry.quantity,
        ifAbsent: () => entry.quantity,
      );
      final int unitPriceCents = entry.unitPriceCents ??
          cardsById[entry.priceCardId]?.unitPriceCents ??
          0;
      subtotals.update(
        entry.priceCardId,
        (int current) => current + (unitPriceCents * entry.quantity),
        ifAbsent: () => unitPriceCents * entry.quantity,
      );
    }

    final List<PriceCardTransactionSummary> summaries =
        <PriceCardTransactionSummary>[];
    int totalQuantity = 0;
    int totalPriceCents = 0;

    for (final PriceCard card in cardsById.values) {
      final int quantity = quantities[card.id] ?? 0;
      final int subtotalCents = subtotals[card.id] ?? 0;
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

    final Set<String> transactionIds = entries
        .map((TransactionEntry entry) => entry.transactionId)
        .toSet();

    return EventTransactionOverview(
      transactionLineCount: entries.length,
      transactionCount: transactionIds.length,
      totalQuantity: totalQuantity,
      totalPriceCents: totalPriceCents,
      byPriceCard: List<PriceCardTransactionSummary>.unmodifiable(summaries),
    );
  }
}
