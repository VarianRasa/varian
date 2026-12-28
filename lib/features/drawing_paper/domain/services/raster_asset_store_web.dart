import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'raster_asset_store_contract.dart';

const _databaseName = 'varian-raster-assets';
const _storeName = 'rasters';
const _databaseVersion = 1;
const _localStoragePrefix = 'ccs_raster_asset_';

RasterAssetStore createRasterAssetStore() => _WebIndexedDbRasterAssetStore();

class _WebIndexedDbRasterAssetStore implements RasterAssetStore {
  final Map<String, Uint8List> _memoryFallback = {};

  String _fallbackKey(String reference) =>
      '$_localStoragePrefix${base64UrlEncode(utf8.encode(reference))}';

  @override
  Future<void> write(String reference, Uint8List bytes) async {
    final copy = Uint8List.fromList(bytes);
    try {
      await _writeIndexedDb(reference, copy);
      _memoryFallback.remove(reference);
      return;
    } catch (_) {
      // Fall back to browser localStorage / in-memory store when IndexedDB is
      // unavailable or restricted (e.g. private browsing).
    }
    _memoryFallback[reference] = copy;
    try {
      web.window.localStorage.setItem(
        _fallbackKey(reference),
        base64Encode(copy),
      );
    } catch (_) {
      // Ignore localStorage quota/security errors; in-memory fallback remains live.
    }
  }

  @override
  Future<Uint8List?> read(String reference) async {
    try {
      final bytes = await _readIndexedDb(reference);
      if (bytes != null) return bytes;
    } catch (_) {
      // Fall through to fallback stores.
    }
    final inMemory = _memoryFallback[reference];
    if (inMemory != null) return Uint8List.fromList(inMemory);
    try {
      final encoded = web.window.localStorage.getItem(_fallbackKey(reference));
      if (encoded != null && encoded.isNotEmpty) {
        return Uint8List.fromList(base64Decode(encoded));
      }
    } catch (_) {
      // Ignore localStorage read errors.
    }
    return null;
  }

  @override
  Future<bool> contains(String reference) async {
    try {
      final bytes = await _readIndexedDb(reference);
      if (bytes != null) return true;
    } catch (_) {
      // Fall through to fallback stores.
    }
    if (_memoryFallback.containsKey(reference)) return true;
    try {
      return web.window.localStorage.getItem(_fallbackKey(reference)) != null;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> delete(String reference) async {
    _memoryFallback.remove(reference);
    try {
      await _deleteIndexedDb(reference);
    } catch (_) {
      // Ignore IndexedDB delete errors.
    }
    try {
      web.window.localStorage.removeItem(_fallbackKey(reference));
    } catch (_) {
      // Ignore localStorage delete errors.
    }
  }

  Future<void> _writeIndexedDb(String reference, Uint8List bytes) async {
    final db = await _openDatabase();
    try {
      final transaction = db.transaction(_storeName.toJS, 'readwrite');
      transaction
          .objectStore(_storeName)
          .put(bytes.buffer.toJS, reference.toJS);
      await _waitForTransaction(transaction);
    } finally {
      db.close();
    }
  }

  Future<Uint8List?> _readIndexedDb(String reference) async {
    final db = await _openDatabase();
    try {
      final request = db
          .transaction(_storeName.toJS, 'readonly')
          .objectStore(_storeName)
          .get(reference.toJS);
      final result = await _waitForRequest(request);
      if (result == null || result.isUndefined || result.isNull) return null;
      if (result.isA<JSArrayBuffer>()) {
        return Uint8List.fromList(
          (result as JSArrayBuffer).toDart.asUint8List(),
        );
      }
      if (result.isA<JSUint8Array>()) {
        return Uint8List.fromList((result as JSUint8Array).toDart);
      }
      return null;
    } finally {
      db.close();
    }
  }

  Future<void> _deleteIndexedDb(String reference) async {
    final db = await _openDatabase();
    try {
      final transaction = db.transaction(_storeName.toJS, 'readwrite');
      transaction.objectStore(_storeName).delete(reference.toJS);
      await _waitForTransaction(transaction);
    } finally {
      db.close();
    }
  }

  Future<web.IDBDatabase> _openDatabase() async {
    final request = web.window.indexedDB.open(_databaseName, _databaseVersion);
    request.onupgradeneeded = ((web.Event _) {
      final database = request.result as web.IDBDatabase;
      if (!database.objectStoreNames.contains(_storeName)) {
        database.createObjectStore(_storeName);
      }
    }).toJS;
    return await _waitForRequest(request) as web.IDBDatabase;
  }

  Future<JSAny?> _waitForRequest(web.IDBRequest request) {
    final completer = Completer<JSAny?>();
    request.onsuccess = ((web.Event _) {
      completer.complete(request.result);
    }).toJS;
    request.onerror = ((web.Event _) {
      completer.completeError(
        StateError('IndexedDB raster asset request failed.'),
      );
    }).toJS;
    return completer.future;
  }

  Future<void> _waitForTransaction(web.IDBTransaction transaction) {
    final completer = Completer<void>();
    transaction.oncomplete = ((web.Event _) {
      completer.complete();
    }).toJS;
    transaction.onerror = ((web.Event _) {
      completer.completeError(
        StateError('IndexedDB raster asset transaction failed.'),
      );
    }).toJS;
    transaction.onabort = ((web.Event _) {
      completer.completeError(
        StateError('IndexedDB raster asset transaction aborted.'),
      );
    }).toJS;
    return completer.future;
  }
}
