import 'package:shared_preferences/shared_preferences.dart';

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

    await Future.wait<void>(<Future<void>>[
      repositories.begunstigden.load(),
      repositories.events.load(),
      repositories.priceCards.load(),
      repositories.transactions.load(),
    ]);

    return repositories;
  }
}
