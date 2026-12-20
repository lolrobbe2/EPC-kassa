import 'package:shared_preferences/shared_preferences.dart';

import '../models/begunstigde.dart';
import '../models/event.dart';
import 'begunstigde_repository.dart';
import 'event_repository.dart';
import 'price_card_repository.dart';
import 'transaction_repository.dart';

class AppRepositories {
  AppRepositories({
    required this.begunstigden,
    required this.events,
    required this.priceCards,
    required this.transactions,
  });

  final BegunstigdeRepository begunstigden;
  final EventRepository events;
  final PriceCardRepository priceCards;
  final TransactionRepository transactions;

  static Future<AppRepositories> create() async {
    final SharedPreferencesAsync storage = SharedPreferencesAsync();

    final AppRepositories repositories = AppRepositories(
      begunstigden: BegunstigdeRepository(storage: storage),
      events: EventRepository(storage: storage),
      priceCards: PriceCardRepository(storage: storage),
      transactions: TransactionRepository(storage: storage),
    );

    // Load beneficiaries before events because older event data referred to
    // beneficiary IDs. Those relationships are upgraded to IBAN references.
    await repositories.begunstigden.load();
    await repositories.events.load();

    final Map<String, String> beneficiaryIdToIban = <String, String>{};
    final List<Begunstigde> beneficiaries =
        await repositories.begunstigden.getAll();
    for (final Begunstigde beneficiary in beneficiaries) {
      final String? iban = beneficiary.iban;
      if (iban != null) {
        beneficiaryIdToIban[beneficiary.id] = iban;
      }
    }
    await repositories.events
        .migrateLegacyBeneficiaryReferences(beneficiaryIdToIban);

    await Future.wait<void>(<Future<void>>[
      repositories.priceCards.load(),
      repositories.transactions.load(),
    ]);

    return repositories;
  }

  /// Deletes an event and all dependent price cards and transactions.
  Future<void> deleteEvent(String eventId) async {
    await transactions.removeWhere(
      (entry) => entry.eventId == eventId,
    );
    await priceCards.removeWhere(
      (card) => card.eventId == eventId,
    );
    await events.removeWhere(
      (event) => event.id == eventId,
    );
  }

  /// Deletes a price card and its transaction rows.
  Future<void> deletePriceCard(String priceCardId) async {
    await transactions.removeWhere(
      (entry) => entry.priceCardId == priceCardId,
    );
    await priceCards.removeWhere(
      (card) => card.id == priceCardId,
    );
  }

  /// Deletes a beneficiary and all data belonging to its IBAN.
  /// Also handles legacy event rows that still point to the beneficiary ID.
  Future<void> deleteBegunstigde(Begunstigde begunstigde) async {
    final String? beneficiaryIban = begunstigde.iban;
    final String? normalizedIban = beneficiaryIban == null
        ? null
        : BegunstigdeRepository.normalizeIban(beneficiaryIban);

    final List<Event> allEvents = await events.getAll();
    final Set<String> relatedEventIds = <String>{};

    for (final Event event in allEvents) {
      final bool matchesIban = normalizedIban != null &&
          event.begunstigdeIban != null &&
          BegunstigdeRepository.normalizeIban(event.begunstigdeIban!) ==
              normalizedIban;
      final bool matchesLegacyId =
          event.legacyBegunstigdeId == begunstigde.id;

      if (matchesIban || matchesLegacyId) {
        relatedEventIds.add(event.id);
      }
    }

    if (relatedEventIds.isNotEmpty) {
      await transactions.removeWhere(
        (entry) => relatedEventIds.contains(entry.eventId),
      );
      await priceCards.removeWhere(
        (card) => relatedEventIds.contains(card.eventId),
      );
      await events.removeWhere(
        (event) => relatedEventIds.contains(event.id),
      );
    }

    await begunstigden.removeWhere(
      (item) => item.id == begunstigde.id,
    );
  }
}
