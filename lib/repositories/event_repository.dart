import 'package:shared_preferences/shared_preferences.dart';

import '../models/event.dart';
import 'local_list_repository.dart';

class EventRepository extends LocalListRepository<Event> {
  EventRepository({SharedPreferencesAsync? storage})
      : super(
          storageKey: 'epc_qr.events.v1',
          fromJson: Event.fromJson,
          toJson: (Event value) => value.toJson(),
          storage: storage,
        );

  Future<List<Event>> getForBegunstigde(String begunstigdeId) {
    return where((Event value) => value.begunstigdeId == begunstigdeId);
  }
}
