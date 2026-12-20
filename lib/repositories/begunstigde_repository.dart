import 'package:shared_preferences/shared_preferences.dart';

import '../models/begunstigde.dart';
import 'local_list_repository.dart';

class BegunstigdeRepository extends LocalListRepository<Begunstigde> {
  BegunstigdeRepository({SharedPreferencesAsync? storage})
      : super(
          storageKey: 'epc_qr.begunstigden.v1',
          fromJson: Begunstigde.fromJson,
          toJson: (Begunstigde value) => value.toJson(),
          storage: storage,
        );

  Future<Begunstigde?> getByIban(String iban) {
    final String normalized = normalizeIban(iban);
    return firstWhereOrNull(
      (Begunstigde value) =>
          value.iban != null && normalizeIban(value.iban!) == normalized,
    );
  }

  static String normalizeIban(String value) {
    return value.replaceAll(RegExp(r'\s+'), '').toUpperCase();
  }
}
