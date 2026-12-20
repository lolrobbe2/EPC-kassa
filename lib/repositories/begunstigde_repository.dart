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

  Future<Begunstigde?> getByRootIdentifier(String rootIdentifier) {
    return firstWhereOrNull(
      (Begunstigde value) => value.rootIdentifier == rootIdentifier,
    );
  }
}
