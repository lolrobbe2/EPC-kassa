import 'package:shared_preferences/shared_preferences.dart';

import '../models/price_card.dart';
import 'local_list_repository.dart';

class PriceCardRepository extends LocalListRepository<PriceCard> {
  PriceCardRepository({SharedPreferencesAsync? storage})
      : super(
          storageKey: 'epc_qr.price_cards.v1',
          fromJson: PriceCard.fromJson,
          toJson: (PriceCard value) => value.toJson(),
          storage: storage,
        );

  Future<List<PriceCard>> getForEvent(String eventId) {
    return where((PriceCard value) => value.eventId == eventId);
  }
}
