import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Generic JSON-list repository backed by one local-storage key.
///
/// Each repository owns its key and JSON conversion functions. Every write
/// operation persists the complete list, so the in-memory and stored values
/// stay aligned after the returned Future completes.
abstract class LocalListRepository<T> {
  LocalListRepository({
    required this.storageKey,
    required T Function(Map<String, dynamic> json) fromJson,
    required Map<String, dynamic> Function(T value) toJson,
    SharedPreferencesAsync? storage,
  })  : _fromJson = fromJson,
        _toJson = toJson,
        _storage = storage ?? SharedPreferencesAsync();

  final String storageKey;
  final T Function(Map<String, dynamic> json) _fromJson;
  final Map<String, dynamic> Function(T value) _toJson;
  final SharedPreferencesAsync _storage;

  final List<T> _items = <T>[];
  bool _isLoaded = false;
  Future<void>? _loadFuture;
  Future<void> _storageWriteQueue = Future<void>.value();

  /// Loads this repository once. Call during app startup.
  Future<void> load() {
    if (_isLoaded) {
      return Future<void>.value();
    }

    _loadFuture ??= _loadFromStorage();
    return _loadFuture!;
  }

  Future<void> _loadFromStorage() async {
    try {
      final String? rawJson = await _storage.getString(storageKey);
      _items.clear();

      if (rawJson != null && rawJson.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(rawJson) as List<dynamic>;
        for (final dynamic item in decoded) {
          _items.add(_fromJson(item as Map<String, dynamic>));
        }
      }

      _isLoaded = true;
    } catch (_) {
      // Do not silently overwrite malformed data. Let startup surface the
      // error, so the user can decide how to recover their stored information.
      rethrow;
    } finally {
      _loadFuture = null;
    }
  }

  Future<void> _ensureLoaded() async {
    if (!_isLoaded) {
      await load();
    }
  }

  Future<List<T>> getAll() async {
    await _ensureLoaded();
    return List<T>.unmodifiable(_items);
  }

  Future<T?> firstWhereOrNull(bool Function(T value) test) async {
    await _ensureLoaded();
    for (final T item in _items) {
      if (test(item)) {
        return item;
      }
    }
    return null;
  }

  Future<List<T>> where(bool Function(T value) test) async {
    await _ensureLoaded();
    return List<T>.unmodifiable(_items.where(test));
  }

  Future<void> add(T value) async {
    await _ensureLoaded();
    _items.add(value);
    await _persist();
  }

  Future<void> addAll(Iterable<T> values) async {
    await _ensureLoaded();
    _items.addAll(values);
    await _persist();
  }

  Future<void> replaceAll(Iterable<T> values) async {
    await _ensureLoaded();
    _items
      ..clear()
      ..addAll(values);
    await _persist();
  }

  Future<int> removeWhere(bool Function(T value) test) async {
    await _ensureLoaded();
    final int oldLength = _items.length;
    _items.removeWhere(test);
    final int removedCount = oldLength - _items.length;

    if (removedCount > 0) {
      await _persist();
    }

    return removedCount;
  }

  /// Clears this repository and removes its storage key.
  Future<void> flush() async {
    await _ensureLoaded();
    _items.clear();
    await _queueStorageWrite(() => _storage.remove(storageKey));
  }

  Future<void> _persist() {
    final String encoded = jsonEncode(
      _items.map<Map<String, dynamic>>(_toJson).toList(),
    );
    return _queueStorageWrite(() => _storage.setString(storageKey, encoded));
  }

  /// Serializes writes so rapid consecutive operations cannot overwrite newer
  /// repository contents with an older snapshot.
  Future<void> _queueStorageWrite(Future<void> Function() operation) {
    final Future<void> nextWrite = _storageWriteQueue.then((_) => operation());
    _storageWriteQueue = nextWrite.catchError((Object error) {
      // Keep the queue usable after a failed write; the caller still receives
      // the original error through [nextWrite].
    });
    return nextWrite;
  }
}
