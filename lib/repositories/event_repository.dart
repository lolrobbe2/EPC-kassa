import 'package:shared_preferences/shared_preferences.dart';

import '../models/begunstigde.dart';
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

  /// Returns events for the beneficiary account identified by [iban].
  Future<List<Event>> getForBegunstigdeIban(String iban) {
    final String normalized = _normalizeIban(iban);
    return where(
      (Event value) =>
          value.begunstigdeIban != null &&
          _normalizeIban(value.begunstigdeIban!) == normalized,
    );
  }

  /// Looks up events by the current IBAN and, for old saved records, by the
  /// original beneficiary ID until a usable IBAN is available for migration.
  Future<List<Event>> getForBegunstigde(Begunstigde begunstigde) {
    final String? iban = begunstigde.iban;
    final String? normalizedIban = iban == null ? null : _normalizeIban(iban);
    return where((Event value) {
      final bool matchesIban = normalizedIban != null &&
          value.begunstigdeIban != null &&
          _normalizeIban(value.begunstigdeIban!) == normalizedIban;
      return matchesIban || value.legacyBegunstigdeId == begunstigde.id;
    });
  }

  /// Upgrades event records created by the original starter, which stored a
  /// beneficiary ID. New event records store the normalized IBAN directly.
  Future<void> migrateLegacyBeneficiaryReferences(
    Map<String, String> beneficiaryIdToIban,
  ) async {
    final List<Event> events = await getAll();
    bool didMigrate = false;

    final List<Event> migrated = events.map((Event event) {
      if (event.begunstigdeIban != null ||
          event.legacyBegunstigdeId == null) {
        return event;
      }

      final String? iban =
          beneficiaryIdToIban[event.legacyBegunstigdeId!];
      if (iban == null) {
        return event;
      }

      didMigrate = true;
      return Event(
        id: event.id,
        begunstigdeIban: _normalizeIban(iban),
        naam: event.naam,
        mededeling: event.mededeling,
        createdAt: event.createdAt,
      );
    }).toList();

    if (didMigrate) {
      await replaceAll(migrated);
    }
  }

  String _normalizeIban(String value) {
    return value.replaceAll(RegExp(r'\s+'), '').toUpperCase();
  }
}
